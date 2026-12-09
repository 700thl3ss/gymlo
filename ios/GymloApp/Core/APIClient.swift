import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case unauthorized(String)
    case alreadyActiveWorkout(id: String?, message: String)
    case serverError(String)
    case decodingError(String)
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid server URL."
        case .unauthorized(let msg):
            return msg
        case .alreadyActiveWorkout(_, let msg):
            return msg
        case .serverError(let msg):
            return msg
        case .decodingError(let msg):
            return "Failed to parse server response: \(msg)"
        case .networkError(let msg):
            return msg
        }
    }
}

@MainActor
final class APIClient {
    static let shared = APIClient()

    private static let cookieStorageKey = "gymlo_session_cookie_value"
    private let baseURL: URL
    private let session: URLSession

    private init() {
        self.baseURL = URL(string: GymloConstants.appBaseURL)!
        let config = URLSessionConfiguration.default
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: config)
    }

    var savedSessionCookie: String? {
        get { UserDefaults.standard.string(forKey: Self.cookieStorageKey) }
        set {
            if let value = newValue, !value.isEmpty {
                UserDefaults.standard.set(value, forKey: Self.cookieStorageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.cookieStorageKey)
            }
        }
    }

    func clearSessionCookie() {
        savedSessionCookie = nil
        if let cookies = HTTPCookieStorage.shared.cookies(for: baseURL) {
            for cookie in cookies where cookie.name == "gymlo_session" {
                HTTPCookieStorage.shared.deleteCookie(cookie)
            }
        }
    }

    private func captureSessionCookie(from response: HTTPURLResponse, url: URL) {
        var headers: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            if let k = key as? String, let v = value as? String {
                headers[k] = v
            }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
        for cookie in cookies where cookie.name == "gymlo_session" {
            if cookie.value.isEmpty || (cookie.expiresDate != nil && cookie.expiresDate! <= Date()) {
                clearSessionCookie()
            } else {
                savedSessionCookie = cookie.value
                HTTPCookieStorage.shared.setCookie(cookie)
            }
        }
    }

    private func send<T: Decodable>(
        path: String,
        method: String = "GET",
        queryItems: [URLQueryItem]? = nil,
        body: Encodable? = nil
    ) async throws -> T {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.path = path.hasPrefix("/") ? path : "/\(path)"
        if let queryItems, !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        if let token = savedSessionCookie, !token.isEmpty {
            request.setValue("gymlo_session=\(token)", forHTTPHeaderField: "Cookie")
        }

        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(AnyEncodable(body))
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.networkError("Unexpected server response.")
        }

        captureSessionCookie(from: http, url: url)

        if !(200...299).contains(http.statusCode) {
            let errBody = try? JSONDecoder().decode(APIErrorBody.self, from: data)
            let message = errBody?.error ?? "Request failed (HTTP \(http.statusCode))."
            if http.statusCode == 401 {
                throw APIError.unauthorized(message)
            }
            if http.statusCode == 400, let activeId = errBody?.activeWorkoutId {
                throw APIError.alreadyActiveWorkout(id: activeId, message: message)
            }
            throw APIError.serverError(message)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }

    // MARK: - Auth

    func fetchMe() async throws -> AuthMeResponse {
        try await send(path: "/api/auth/me")
    }

    func login(email: String, password: String) async throws -> UserSummary {
        struct LoginBody: Encodable { let email: String; let password: String }
        let res: AuthActionResponse = try await send(
            path: "/api/auth/login",
            method: "POST",
            body: LoginBody(email: email, password: password)
        )
        guard let user = res.user else {
            throw APIError.serverError(res.error ?? "Failed to log in.")
        }
        return user
    }

    func register(email: String, password: String, name: String?) async throws -> UserSummary {
        struct RegisterBody: Encodable { let email: String; let password: String; let name: String? }
        let res: AuthActionResponse = try await send(
            path: "/api/auth/register",
            method: "POST",
            body: RegisterBody(email: email, password: password, name: name)
        )
        guard let user = res.user else {
            throw APIError.serverError(res.error ?? "Failed to create account.")
        }
        return user
    }

    func logout() async {
        let _: SimpleSuccessResponse? = try? await send(path: "/api/auth/logout", method: "POST")
        clearSessionCookie()
    }

    // MARK: - Exercises

    func fetchExercises(search: String? = nil, muscle: String? = nil, category: String? = nil) async throws -> [ExerciseItem] {
        var items: [URLQueryItem] = []
        if let search, !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items.append(URLQueryItem(name: "search", value: search))
        }
        if let muscle, !muscle.isEmpty, muscle != "All" {
            items.append(URLQueryItem(name: "muscle", value: muscle))
        }
        if let category, !category.isEmpty, category != "All" {
            items.append(URLQueryItem(name: "category", value: category))
        }
        let res: ExercisesListResponse = try await send(path: "/api/exercises", queryItems: items)
        return res.exercises
    }

    func createExercise(_ payload: CreateExercisePayload) async throws -> ExerciseItem {
        let res: ExerciseCreateResponse = try await send(path: "/api/exercises", method: "POST", body: payload)
        return res.exercise
    }

    // MARK: - Routines

    func fetchRoutines() async throws -> [RoutineItem] {
        let res: RoutinesListResponse = try await send(path: "/api/routines")
        return res.routines
    }

    func createRoutine(_ payload: CreateRoutinePayload) async throws -> RoutineItem {
        let res: RoutineSingleResponse = try await send(path: "/api/routines", method: "POST", body: payload)
        return res.routine
    }

    func updateRoutine(id: String, payload: UpdateRoutinePayload) async throws -> RoutineItem {
        let res: RoutineSingleResponse = try await send(path: "/api/routines/\(id)", method: "PATCH", body: payload)
        return res.routine
    }

    func reorderRoutines(orderedIds: [String]) async throws {
        struct ReorderBody: Encodable { let orderedIds: [String] }
        let _: SimpleSuccessResponse = try await send(
            path: "/api/routines",
            method: "PATCH",
            body: ReorderBody(orderedIds: orderedIds)
        )
    }

    func deleteRoutine(id: String) async throws {
        let _: SimpleSuccessResponse = try await send(path: "/api/routines/\(id)", method: "DELETE")
    }

    func previewSharedRoutine(shareCode: String) async throws -> SharedRoutinePreview {
        let res: SharedRoutinePreviewResponse = try await send(path: "/api/routines/share/\(shareCode)")
        return res.routine
    }

    func importSharedRoutine(shareCode: String) async throws -> RoutineItem {
        let res: RoutineSingleResponse = try await send(path: "/api/routines/share/\(shareCode)", method: "POST")
        return res.routine
    }

    // MARK: - Workouts

    func fetchActiveWorkout() async throws -> ActiveWorkoutResponse {
        try await send(path: "/api/workouts/active")
    }

    func startWorkout(routineId: String? = nil, name: String? = nil) async throws -> WorkoutSessionItem {
        struct StartBody: Encodable { let routineId: String?; let name: String? }
        let res: StartWorkoutResponse = try await send(
            path: "/api/workouts/start",
            method: "POST",
            body: StartBody(routineId: routineId, name: name)
        )
        return res.workout
    }

    func fetchWorkouts(limit: Int = 120) async throws -> [WorkoutSessionItem] {
        let res: WorkoutsListResponse = try await send(
            path: "/api/workouts",
            queryItems: [URLQueryItem(name: "limit", value: "\(limit)")]
        )
        return res.workouts
    }

    func patchWorkout(id: String, payload: PatchWorkoutPayload) async throws -> PatchWorkoutResponse {
        try await send(path: "/api/workouts/\(id)", method: "PATCH", body: payload)
    }

    func deleteWorkout(id: String) async throws {
        let _: SimpleSuccessResponse = try await send(path: "/api/workouts/\(id)", method: "DELETE")
    }

    // MARK: - Records

    func fetchRecords() async throws -> RecordsResponse {
        try await send(path: "/api/records")
    }

    // MARK: - Cardio

    func fetchCardioSessions() async throws -> [CardioSessionItem] {
        let res: CardioListResponse = try await send(path: "/api/cardio")
        return res.cardioSessions ?? []
    }

    func fetchActiveCardio() async throws -> CardioSessionItem? {
        let res: CardioListResponse = try await send(
            path: "/api/cardio",
            queryItems: [URLQueryItem(name: "active", value: "true")]
        )
        return res.cardio
    }

    func createCardio(_ payload: CreateCardioPayload) async throws -> CardioSessionItem {
        let res: CardioSingleResponse = try await send(path: "/api/cardio", method: "POST", body: payload)
        return res.cardio
    }

    func updateCardio(id: String, payload: UpdateCardioPayload) async throws -> CardioSessionItem {
        let res: CardioSingleResponse = try await send(path: "/api/cardio/\(id)", method: "PATCH", body: payload)
        return res.cardio
    }

    func deleteCardio(id: String) async throws {
        let _: SimpleSuccessResponse = try await send(path: "/api/cardio/\(id)", method: "DELETE")
    }
}

private struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void

    init(_ wrapped: Encodable) {
        self._encode = { encoder in
            try wrapped.encode(to: encoder)
        }
    }

    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}
