import Foundation
import Observation

enum GymloTab: String, CaseIterable, Identifiable {
    case workout
    case routines
    case exercises
    case history

    var id: String { rawValue }

    var label: String {
        switch self {
        case .workout: return "Workout"
        case .routines: return "Routines"
        case .exercises: return "Exercises"
        case .history: return "History"
        }
    }

    var fullTitle: String {
        switch self {
        case .workout: return "Workout"
        case .routines: return "Routines"
        case .exercises: return "Exercises"
        case .history: return "History & PRs"
        }
    }

    var iconName: String {
        switch self {
        case .workout: return "dumbbell.fill"
        case .routines: return "calendar"
        case .exercises: return "book.fill"
        case .history: return "trophy.fill"
        }
    }
}

struct WorkoutCompletionSummary: Identifiable {
    let id = UUID()
    let workout: WorkoutSessionItem
    let newPRs: [PersonalRecordItem]
}

@MainActor
@Observable
final class AppState {
    var activeTab: GymloTab = .workout
    var currentUser: UserSummary?
    var isFirstSetup: Bool = false
    var isLoadingInitial: Bool = true
    var bannerError: String?

    // Domain Data
    var activeWorkout: WorkoutSessionItem?
    var previousPerformances: [String: [PreviousSetSummary]] = [:]
    var recordsToBeat: [String: RecordToBeat] = [:]
    var routines: [RoutineItem] = []
    var exercises: [ExerciseItem] = []
    var workouts: [WorkoutSessionItem] = []
    var records: [ExerciseRecordGroup] = []
    var stats: LifetimeStats = .empty
    var cardioSessions: [CardioSessionItem] = []

    // Modals & Navigation Triggers
    var showSettingsModal: Bool = false
    var showAuthModal: Bool = false
    var showImportModal: Bool = false
    var pendingImportShareCode: String = ""
    var completionSummary: WorkoutCompletionSummary?

    var isAuthenticated: Bool { currentUser != nil }

    func bootstrap() async {
        isLoadingInitial = true
        defer { isLoadingInitial = false }

        do {
            let me = try await APIClient.shared.fetchMe()
            currentUser = me.user
            isFirstSetup = me.isFirstSetup
        } catch {
            bannerError = "Could not connect to Gymlo server. Check your internet connection."
        }

        await refreshAllData()
    }

    func refreshAllData() async {
        async let exTask: [ExerciseItem]? = try? await APIClient.shared.fetchExercises()
        async let activeTask: ActiveWorkoutResponse? = try? await APIClient.shared.fetchActiveWorkout()
        async let routinesTask: [RoutineItem]? = try? await APIClient.shared.fetchRoutines()
        async let workoutsTask: [WorkoutSessionItem]? = try? await APIClient.shared.fetchWorkouts()
        async let recordsTask: RecordsResponse? = try? await APIClient.shared.fetchRecords()
        async let cardioTask: [CardioSessionItem]? = try? await APIClient.shared.fetchCardioSessions()

        let (exRes, activeRes, routRes, workRes, recRes, cardRes) = await (
            exTask, activeTask, routinesTask, workoutsTask, recordsTask, cardioTask
        )

        if let exRes { exercises = exRes }
        if let activeRes {
            activeWorkout = activeRes.workout
            previousPerformances = activeRes.previousPerformances ?? [:]
            recordsToBeat = activeRes.recordsToBeat ?? [:]
        }
        if let routRes { routines = routRes }
        if let workRes { workouts = workRes }
        if let recRes {
            records = recRes.records
            stats = recRes.stats
        }
        if let cardRes { cardioSessions = cardRes }
    }

    func refreshActiveWorkout() async {
        if let activeRes = try? await APIClient.shared.fetchActiveWorkout() {
            activeWorkout = activeRes.workout
            previousPerformances = activeRes.previousPerformances ?? [:]
            recordsToBeat = activeRes.recordsToBeat ?? [:]
        }
    }

    func refreshRoutines() async {
        if let routRes = try? await APIClient.shared.fetchRoutines() {
            routines = routRes
        }
    }

    func refreshExercises() async {
        if let exRes = try? await APIClient.shared.fetchExercises() {
            exercises = exRes
        }
    }

    func refreshHistoryAndCardio() async {
        async let workoutsTask: [WorkoutSessionItem]? = try? await APIClient.shared.fetchWorkouts()
        async let recordsTask: RecordsResponse? = try? await APIClient.shared.fetchRecords()
        async let cardioTask: [CardioSessionItem]? = try? await APIClient.shared.fetchCardioSessions()

        let (w, r, c) = await (workoutsTask, recordsTask, cardioTask)
        if let w { workouts = w }
        if let r {
            records = r.records
            stats = r.stats
        }
        if let c { cardioSessions = c }
    }

    func handleAuthSuccess(user: UserSummary) async {
        currentUser = user
        isFirstSetup = false
        bannerError = nil
        await refreshAllData()
    }

    func logout() async {
        await APIClient.shared.logout()
        currentUser = nil
        activeWorkout = nil
        previousPerformances = [:]
        recordsToBeat = [:]
        routines = []
        workouts = []
        records = []
        stats = .empty
        cardioSessions = []
        await refreshExercises()
    }

    func startWorkout(routineId: String? = nil, name: String? = nil) async {
        guard isAuthenticated else {
            showAuthModal = true
            return
        }
        bannerError = nil
        do {
            _ = try await APIClient.shared.startWorkout(routineId: routineId, name: name)
            await refreshActiveWorkout()
            activeTab = .workout
        } catch let err as APIError {
            switch err {
            case .unauthorized:
                showAuthModal = true
            case .alreadyActiveWorkout(_, let msg):
                bannerError = msg
                await refreshActiveWorkout()
                activeTab = .workout
            default:
                bannerError = err.localizedDescription
            }
        } catch {
            bannerError = error.localizedDescription
        }
    }

    func handleWorkoutFinished(summary: WorkoutCompletionSummary?) async {
        activeWorkout = nil
        previousPerformances = [:]
        recordsToBeat = [:]
        if let summary {
            completionSummary = summary
        }
        await refreshHistoryAndCardio()
    }

    func handleDeepLink(_ url: URL) {
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            if let importCode = components.queryItems?.first(where: { $0.name == "importRoutine" || $0.name == "code" })?.value,
               !importCode.isEmpty {
                pendingImportShareCode = importCode
                showImportModal = true
                return
            }
            if url.scheme?.lowercased() == "gymlo" {
                let trimmedPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if url.host?.lowercased() == "import", !trimmedPath.isEmpty {
                    pendingImportShareCode = trimmedPath
                    showImportModal = true
                }
            }
        }
    }
}
