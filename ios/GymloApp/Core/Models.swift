import Foundation

enum WeightUnit: String, Codable, CaseIterable, Identifiable {
    case lbs
    case kg

    var id: String { rawValue }
    var upperLabel: String { rawValue.uppercased() }
    var displayName: String {
        switch self {
        case .lbs: return "LBS (Pounds)"
        case .kg: return "KG (Kilograms)"
        }
    }
}

enum SetType: String, Codable, CaseIterable {
    case warmup = "WARMUP"
    case normal = "NORMAL"
    case dropset = "DROPSET"
    case failure = "FAILURE"

    var next: SetType {
        switch self {
        case .normal: return .warmup
        case .warmup: return .dropset
        case .dropset: return .failure
        case .failure: return .normal
        }
    }

    var badgeText: String? {
        switch self {
        case .normal: return nil
        case .warmup: return "W"
        case .dropset: return "D"
        case .failure: return "F"
        }
    }
}

enum CardioActivity: String, Codable, CaseIterable, Identifiable {
    case walk
    case jog
    case run
    case cycle
    case swim

    var id: String { rawValue }

    var label: String {
        switch self {
        case .walk: return "Walk"
        case .jog: return "Jog"
        case .run: return "Run"
        case .cycle: return "Cycle"
        case .swim: return "Swim"
        }
    }

    var emoji: String {
        switch self {
        case .walk: return "🚶"
        case .jog: return "🏃"
        case .run: return "⚡"
        case .cycle: return "🚴"
        case .swim: return "🏊"
        }
    }
}

enum CardioIntensity: String, Codable, CaseIterable, Identifiable {
    case low = "Low"
    case moderate = "Moderate"
    case high = "High"
    case hiit = "HIIT"

    var id: String { rawValue }
}

struct UserSummary: Codable, Identifiable, Equatable {
    let id: String
    let email: String?
    let name: String

    var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(1)).uppercased().isEmpty ? "G" : String(trimmed.prefix(1)).uppercased()
    }
}

struct ExerciseItem: Codable, Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let slug: String
    let category: String
    let primaryMuscle: String
    let secondaryMuscles: String?
    let equipment: String?
    let instructions: String?
    let isCustom: Bool?
}

struct RoutineExerciseItem: Codable, Identifiable, Equatable {
    let id: String
    let routineId: String
    let exerciseId: String
    let orderIndex: Int
    let targetSets: Int
    let targetReps: String
    let notes: String?
    let exercise: ExerciseItem?

    enum CodingKeys: String, CodingKey {
        case id, routineId, exerciseId, orderIndex, targetSets, targetReps, notes, exercise
    }

    init(
        id: String = UUID().uuidString,
        routineId: String = "",
        exerciseId: String,
        orderIndex: Int = 0,
        targetSets: Int = 2,
        targetReps: String = "8-12",
        notes: String? = nil,
        exercise: ExerciseItem? = nil
    ) {
        self.id = id
        self.routineId = routineId
        self.exerciseId = exerciseId
        self.orderIndex = orderIndex
        self.targetSets = targetSets
        self.targetReps = targetReps
        self.notes = notes
        self.exercise = exercise
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exerciseId = try c.decode(String.self, forKey: .exerciseId)
        orderIndex = (try? c.decode(Int.self, forKey: .orderIndex)) ?? 0
        id = (try? c.decode(String.self, forKey: .id)) ?? "\(exerciseId)-\(orderIndex)"
        routineId = (try? c.decode(String.self, forKey: .routineId)) ?? ""
        targetSets = (try? c.decode(Int.self, forKey: .targetSets)) ?? 2
        targetReps = (try? c.decode(String.self, forKey: .targetReps)) ?? "8-12"
        notes = try? c.decodeIfPresent(String.self, forKey: .notes)
        exercise = try? c.decodeIfPresent(ExerciseItem.self, forKey: .exercise)
    }
}

struct RoutineItem: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let description: String?
    let shareCode: String?
    let orderIndex: Int
    let exercises: [RoutineExerciseItem]?
}

struct SharedRoutineExercisePreview: Codable, Identifiable, Equatable {
    let exerciseId: String
    let name: String
    let category: String
    let primaryMuscle: String
    let targetSets: Int
    let targetReps: String
    let notes: String?

    var id: String { exerciseId }
}

struct SharedRoutinePreview: Codable, Identifiable, Equatable {
    let id: String
    let shareCode: String?
    let name: String
    let description: String?
    let creatorName: String
    let exercises: [SharedRoutineExercisePreview]
}

struct WorkoutSetItem: Codable, Identifiable, Equatable {
    let id: String
    let workoutSessionId: String?
    let exerciseId: String
    var setNumber: Int
    var setType: String
    var weight: Double
    var reps: Int
    var rpe: Double?
    var isCompleted: Bool
    var completedAt: String?
    var notes: String?
    let exercise: ExerciseItem?

    var resolvedSetType: SetType {
        SetType(rawValue: setType) ?? .normal
    }

    enum CodingKeys: String, CodingKey {
        case id, workoutSessionId, exerciseId, setNumber, setType, weight, reps, rpe, isCompleted, completedAt, notes, exercise
    }

    init(
        id: String,
        workoutSessionId: String? = nil,
        exerciseId: String,
        setNumber: Int,
        setType: String = "NORMAL",
        weight: Double = 0,
        reps: Int = 0,
        rpe: Double? = nil,
        isCompleted: Bool = false,
        completedAt: String? = nil,
        notes: String? = nil,
        exercise: ExerciseItem? = nil
    ) {
        self.id = id
        self.workoutSessionId = workoutSessionId
        self.exerciseId = exerciseId
        self.setNumber = setNumber
        self.setType = setType
        self.weight = weight
        self.reps = reps
        self.rpe = rpe
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.notes = notes
        self.exercise = exercise
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        workoutSessionId = try? c.decodeIfPresent(String.self, forKey: .workoutSessionId)
        exerciseId = try c.decode(String.self, forKey: .exerciseId)
        setNumber = (try? c.decode(Int.self, forKey: .setNumber)) ?? 1
        setType = (try? c.decode(String.self, forKey: .setType)) ?? "NORMAL"
        if let d = try? c.decode(Double.self, forKey: .weight) {
            weight = d
        } else if let s = try? c.decode(String.self, forKey: .weight), let d = Double(s) {
            weight = d
        } else {
            weight = 0
        }
        if let i = try? c.decode(Int.self, forKey: .reps) {
            reps = i
        } else if let d = try? c.decode(Double.self, forKey: .reps) {
            reps = Int(d)
        } else if let s = try? c.decode(String.self, forKey: .reps), let i = Int(s) {
            reps = i
        } else {
            reps = 0
        }
        rpe = try? c.decodeIfPresent(Double.self, forKey: .rpe)
        isCompleted = (try? c.decode(Bool.self, forKey: .isCompleted)) ?? false
        completedAt = try? c.decodeIfPresent(String.self, forKey: .completedAt)
        notes = try? c.decodeIfPresent(String.self, forKey: .notes)
        exercise = try? c.decodeIfPresent(ExerciseItem.self, forKey: .exercise)
    }
}

struct WorkoutSessionItem: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    let routineId: String?
    let routine: RoutineItem?
    let startedAt: String
    let completedAt: String?
    let durationSeconds: Int
    var notes: String?
    var sets: [WorkoutSetItem]
    let totalVolume: Double?
    let completedSetsCount: Int?
    let exerciseNames: [String]?

    var computedVolume: Double {
        if let totalVolume { return totalVolume }
        return sets.filter { $0.isCompleted }.reduce(0) { $0 + ($1.weight * Double($1.reps)) }
    }

    var computedCompletedSetsCount: Int {
        if let completedSetsCount { return completedSetsCount }
        return sets.filter { $0.isCompleted }.count
    }

    var displayDate: Date {
        GymloHelpers.parseISODate(completedAt)
            ?? GymloHelpers.parseISODate(startedAt)
            ?? Date()
    }
}

struct PreviousSetSummary: Codable, Equatable {
    let exerciseId: String?
    let workoutSessionId: String?
    let setNumber: Int
    let weight: Double
    let reps: Int
    let setType: String?
    let rpe: Double?
    let notes: String?
}

struct RecordToBeat: Codable, Equatable {
    let maxWeight: Double
    let maxReps: Int
}

struct PersonalRecordItem: Codable, Identifiable, Equatable {
    let id: String
    let exerciseId: String
    let recordType: String
    let value: Double
    let workoutSetId: String?
    let achievedAt: String?
    let exercise: ExerciseItem?
    let workoutSet: WorkoutSetItem?
}

struct ExerciseRecordGroup: Codable, Identifiable, Equatable {
    let exerciseName: String
    let primaryMuscle: String
    let maxWeight: Double
    let repsAtMaxWeight: Int
    let est1RM: Double

    var id: String { exerciseName }
}

struct LifetimeStats: Codable, Equatable {
    let totalWorkouts: Int
    let totalLifetimeVolume: Double
    let totalCompletedSets: Int
    let totalHours: Double

    static let empty = LifetimeStats(
        totalWorkouts: 0,
        totalLifetimeVolume: 0,
        totalCompletedSets: 0,
        totalHours: 0
    )
}

struct CardioSessionItem: Codable, Identifiable, Equatable {
    let id: String
    let workoutSessionId: String?
    let activityType: String
    let durationMinutes: Int
    let durationSeconds: Int
    let distance: Double
    let distanceUnit: String
    let intensity: String
    let notes: String?
    let startedAt: String
    let completedAt: String?

    var resolvedActivity: CardioActivity {
        CardioActivity(rawValue: activityType.lowercased()) ?? .run
    }

    var displayDate: Date {
        GymloHelpers.parseISODate(completedAt)
            ?? GymloHelpers.parseISODate(startedAt)
            ?? Date()
    }
}

// MARK: - API Response Envelopes

struct APIErrorBody: Decodable {
    let success: Bool?
    let error: String?
    let activeWorkoutId: String?
}

struct AuthMeResponse: Decodable {
    let success: Bool
    let user: UserSummary?
    let isFirstSetup: Bool
}

struct AuthActionResponse: Decodable {
    let success: Bool
    let user: UserSummary?
    let isOwner: Bool?
    let error: String?
}

struct SimpleSuccessResponse: Decodable {
    let success: Bool
    let message: String?
    let error: String?
}

struct ExercisesListResponse: Decodable {
    let success: Bool
    let exercises: [ExerciseItem]
}

struct ExerciseCreateResponse: Decodable {
    let success: Bool
    let exercise: ExerciseItem
}

struct RoutinesListResponse: Decodable {
    let success: Bool
    let routines: [RoutineItem]
}

struct RoutineSingleResponse: Decodable {
    let success: Bool
    let routine: RoutineItem
}

struct SharedRoutinePreviewResponse: Decodable {
    let success: Bool
    let routine: SharedRoutinePreview
}

struct WorkoutsListResponse: Decodable {
    let success: Bool
    let workouts: [WorkoutSessionItem]
}

struct ActiveWorkoutResponse: Decodable {
    let success: Bool
    let workout: WorkoutSessionItem?
    let previousPerformances: [String: [PreviousSetSummary]]?
    let recordsToBeat: [String: RecordToBeat]?
}

struct StartWorkoutResponse: Decodable {
    let success: Bool
    let workout: WorkoutSessionItem
}

struct PatchWorkoutResponse: Decodable {
    let success: Bool
    let workout: WorkoutSessionItem
    let newPRs: [PersonalRecordItem]?
}

struct RecordsResponse: Decodable {
    let success: Bool
    let records: [ExerciseRecordGroup]
    let stats: LifetimeStats
}

struct CardioListResponse: Decodable {
    let success: Bool
    let cardioSessions: [CardioSessionItem]?
    let cardio: CardioSessionItem?
}

struct CardioSingleResponse: Decodable {
    let success: Bool
    let cardio: CardioSessionItem
}

// MARK: - API Request Payloads

struct RoutineExerciseInput: Encodable {
    let exerciseId: String
    let targetSets: Int
    let targetReps: String
    let notes: String?
}

struct CreateRoutinePayload: Encodable {
    let name: String
    let description: String?
    let exercises: [RoutineExerciseInput]
}

struct UpdateRoutinePayload: Encodable {
    var name: String? = nil
    var description: String? = nil
    var ensureShareCode: Bool? = nil
    var exercises: [RoutineExerciseInput]? = nil
}

struct CreateExercisePayload: Encodable {
    let name: String
    let primaryMuscle: String
    let category: String
    let equipment: String
    let instructions: String
}

struct PatchWorkoutSetInput: Encodable {
    let id: String
    let weight: Double
    let reps: Int
    let rpe: Double?
    let setType: String
    let isCompleted: Bool
    let completedAt: String?
    let notes: String?

    init(from set: WorkoutSetItem) {
        self.id = set.id
        self.weight = set.weight
        self.reps = set.reps
        self.rpe = set.rpe
        self.setType = set.setType
        self.isCompleted = set.isCompleted
        self.completedAt = set.completedAt
        self.notes = set.notes
    }
}

struct SwapExerciseInput: Encodable {
    let fromExerciseId: String
    let toExerciseId: String
}

struct UpdateExerciseNotesInput: Encodable {
    let exerciseId: String
    let notes: String?
}

struct PatchWorkoutPayload: Encodable {
    var addExerciseId: String? = nil
    var swapExercise: SwapExerciseInput? = nil
    var removeExerciseId: String? = nil
    var addSetForExerciseId: String? = nil
    var removeSetId: String? = nil
    var updateExerciseNotes: UpdateExerciseNotesInput? = nil
    var sets: [PatchWorkoutSetInput]? = nil
    var name: String? = nil
    var notes: String? = nil
    var finishWorkout: Bool? = nil
}

struct CreateCardioPayload: Encodable {
    let activityType: String
    let durationMinutes: Int
    let durationSeconds: Int
    let distance: Double
    let distanceUnit: String
    let intensity: String
    let notes: String?
    let workoutSessionId: String?
    let isLive: Bool
}

struct UpdateCardioPayload: Encodable {
    var activityType: String? = nil
    var distance: Double? = nil
    var distanceUnit: String? = nil
    var intensity: String? = nil
    var notes: String? = nil
    var durationMinutes: Int? = nil
    var durationSeconds: Int? = nil
    var finish: Bool? = nil
}
