import SwiftUI
import UIKit

struct ActiveWorkoutView: View {
    let workout: WorkoutSessionItem

    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(RestTimerManager.self) private var restTimer
    @Environment(\.palette) private var palette

    @State private var workoutName: String
    @State private var workoutNotes: String
    @State private var sets: [WorkoutSetItem]
    @State private var loadedWorkoutId: String? = nil
    @State private var isHydrating: Bool = false

    @State private var elapsedSeconds: Int = 0
    @State private var isFinishing: Bool = false
    @State private var isMutating: Bool = false
    @State private var actionError: String? = nil

    // Exercise picker (add / swap)
    @State private var exercisePickerMode: ExercisePickerMode? = nil

    // Inline 2-tap confirmations
    @State private var confirmDiscardWorkout: Bool = false
    @State private var confirmRemoveExerciseId: String? = nil
    @State private var confirmDeleteSetId: String? = nil

    // Cancellable async tasks
    @State private var debounceSaveTask: Task<Void, Never>? = nil
    @State private var exerciseNoteTasks: [String: Task<Void, Never>] = [:]
    @State private var discardResetTask: Task<Void, Never>? = nil
    @State private var removeExerciseResetTask: Task<Void, Never>? = nil
    @State private var deleteSetResetTask: Task<Void, Never>? = nil

    init(workout: WorkoutSessionItem) {
        self.workout = workout
        _workoutName = State(initialValue: workout.name.isEmpty ? "Workout" : workout.name)
        _workoutNotes = State(initialValue: workout.notes ?? "")
        _sets = State(initialValue: workout.sets)
    }

    private enum ExercisePickerMode: Identifiable {
        case add
        case swap(String)

        var id: String {
            switch self {
            case .add: return "add"
            case .swap(let exId): return "swap-\(exId)"
            }
        }
    }

    private struct ActiveWorkoutDraft: Codable {
        let name: String
        let notes: String
        let sets: [WorkoutSetItem]
    }

    private struct ExerciseGroup: Identifiable {
        let id: String
        let exercise: ExerciseItem
        let sets: [WorkoutSetItem]
    }

    private var unit: WeightUnit {
        settingsStore.settings.weightUnit
    }

    private var orderedExerciseGroups: [ExerciseGroup] {
        var grouped: [String: [WorkoutSetItem]] = [:]
        for set in sets {
            grouped[set.exerciseId, default: []].append(set)
        }

        var orderedIds: [String] = []
        if let routineExercises = workout.routine?.exercises, !routineExercises.isEmpty {
            let sortedRoutine = routineExercises.sorted { $0.orderIndex < $1.orderIndex }
            for re in sortedRoutine {
                let exId = re.exerciseId.isEmpty ? (re.exercise?.id ?? "") : re.exerciseId
                if !exId.isEmpty, grouped[exId] != nil, !orderedIds.contains(exId) {
                    orderedIds.append(exId)
                }
            }
        }

        for set in sets {
            if !set.exerciseId.isEmpty, grouped[set.exerciseId] != nil, !orderedIds.contains(set.exerciseId) {
                orderedIds.append(set.exerciseId)
            }
        }

        return orderedIds.compactMap { exId in
            guard let groupSets = grouped[exId] else { return nil }
            let resolvedExercise = groupSets.first(where: { $0.exercise != nil })?.exercise
                ?? workout.routine?.exercises?.first(where: { $0.exerciseId == exId })?.exercise
                ?? appState.exercises.first(where: { $0.id == exId })
                ?? ExerciseItem(
                    id: exId,
                    name: "Exercise",
                    slug: exId,
                    category: "Other",
                    primaryMuscle: "Other",
                    secondaryMuscles: nil,
                    equipment: nil,
                    instructions: nil,
                    isCustom: nil
                )
            let sortedSets = groupSets.sorted { $0.setNumber < $1.setNumber }
            return ExerciseGroup(id: exId, exercise: resolvedExercise, sets: sortedSets)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            stickySessionHeader

            ScrollView {
                VStack(spacing: 14) {
                    ForEach(orderedExerciseGroups) { group in
                        exerciseCard(for: group)
                    }

                    // Add Exercise to Session
                    Button {
                        exercisePickerMode = .add
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .bold))
                            Text("Add Exercise to Session")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(palette.mutedForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(palette.border, style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
                        )
                    }
                    .buttonStyle(.plain)

                    // Embedded Cardio Section
                    CardioSectionView(workoutSessionId: workout.id)

                    // Generous bottom clearance for floating RestTimer and tab bar
                    Spacer()
                        .frame(height: 140)
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(palette.background)
        }
        .background(palette.background.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    dismissKeyboard()
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.accent)
            }
        }
        .sheet(item: $exercisePickerMode) { mode in
            let swappingFrom: String? = {
                if case .swap(let fromId) = mode { return fromId }
                return nil
            }()
            ExercisePickerSheet(
                title: swappingFrom != nil ? "Swap Exercise" : "Select Exercise",
                excludingIds: swappingFrom.map { Set([$0]) } ?? []
            ) { selected in
                Task {
                    await handleSelectExercise(selected, swappingFrom: swappingFrom)
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            syncFromWorkout(workout)
        }
        .onChange(of: workout) { _, updated in
            syncFromWorkout(updated)
        }
        .onChange(of: workoutName) { _, _ in
            guard !isHydrating else { return }
            scheduleAutoSave()
        }
        .onChange(of: workoutNotes) { _, _ in
            guard !isHydrating else { return }
            scheduleAutoSave()
        }
        .task(id: workout.startedAt) {
            let startDate = GymloHelpers.parseISODate(workout.startedAt) ?? Date()
            while !Task.isCancelled {
                elapsedSeconds = max(0, Int(Date().timeIntervalSince(startDate)))
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onDisappear {
            cancelPendingAutoSave()
            discardResetTask?.cancel()
            removeExerciseResetTask?.cancel()
            deleteSetResetTask?.cancel()
        }
    }

    // MARK: - Sticky Top Session Bar

    private var stickySessionHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 7, height: 7)
                    Text("Live Session")
                        .font(.system(size: 10, weight: .bold))
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .foregroundStyle(palette.foreground)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(palette.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )

                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accent)
                    Text(GymloHelpers.formatTime(elapsedSeconds))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(palette.mutedForeground)
                }

                Spacer()

                if isMutating {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(palette.accent)
                }
            }

            TextField("Workout Name...", text: $workoutName)
                .font(.title3.weight(.black))
                .foregroundStyle(palette.foreground)
                .submitLabel(.done)

            // Action Buttons
            HStack(spacing: 8) {
                Button {
                    restTimer.start(seconds: settingsStore.settings.restPreset1)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "timer")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.accent)
                        Text("Rest Timer")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.foreground)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(palette.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    Task { await handleDiscardTap() }
                } label: {
                    Text(confirmDiscardWorkout ? "Tap to Discard" : "Discard")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(confirmDiscardWorkout ? palette.destructive : palette.mutedForeground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(confirmDiscardWorkout ? palette.destructive.opacity(0.14) : palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(confirmDiscardWorkout ? palette.destructive.opacity(0.45) : palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(isFinishing)

                Spacer(minLength: 4)

                Button {
                    Task { await finishWorkout() }
                } label: {
                    HStack(spacing: 5) {
                        if isFinishing {
                            ProgressView()
                                .tint(palette.accentForeground)
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .black))
                        }
                        Text(isFinishing ? "Saving..." : "Finish")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isFinishing)
            }

            if let error = actionError, !error.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.destructive)
                    Text(error)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.destructive)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(palette.destructive.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(palette.destructive.opacity(0.35), lineWidth: 1)
                )
            }

            // General Workout Notes
            TextField("Add general workout notes...", text: $workoutNotes)
                .font(.caption)
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(palette.input)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
                .submitLabel(.done)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(palette.card)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)
        }
    }

    // MARK: - Exercise Card

    @ViewBuilder
    private func exerciseCard(for group: ExerciseGroup) -> some View {
        let exercise = group.exercise
        let groupSets = group.sets
        let prevHistory = appState.previousPerformances[exercise.id] ?? []
        let target = beatTarget(for: exercise.id)
        let isBarbell = GymloHelpers.isBarbellExercise(exercise)
        let isPlateLoaded = GymloHelpers.isPlateLoadedExercise(exercise)
        let isConfirmingRemove = confirmRemoveExerciseId == exercise.id

        VStack(alignment: .leading, spacing: 12) {
            // Header
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Text(exercise.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.foreground)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button {
                            exercisePickerMode = .swap(exercise.id)
                        } label: {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.mutedForeground)
                                .frame(width: 32, height: 32)
                                .background(palette.secondary)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Swap exercise")

                        Button {
                            Task { await handleRemoveExerciseTap(exercise.id) }
                        } label: {
                            if isConfirmingRemove {
                                Text("Remove?")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(palette.destructive)
                                    .padding(.horizontal, 8)
                                    .frame(height: 32)
                                    .background(palette.destructive.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(palette.destructive.opacity(0.45), lineWidth: 1)
                                    )
                            } else {
                                Image(systemName: "trash")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.mutedForeground)
                                    .frame(width: 32, height: 32)
                                    .background(palette.secondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(palette.border, lineWidth: 1)
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove exercise")
                    }
                }

                // Muscle / Category / Equipment Chips + Routine-scoped PR Badge
                WorkoutChipFlowLayout(spacing: 6) {
                    Text(exercise.primaryMuscle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )

                    if !exercise.category.isEmpty {
                        Text(exercise.category)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }

                    if let equipment = exercise.equipment, !equipment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(equipment)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(palette.mutedForeground)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(palette.background)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }

                    if target.maxWeight > 0 || target.maxReps > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text(prBadgeText(for: target))
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.amber.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(palette.amber.opacity(0.35), lineWidth: 1)
                        )
                    }
                }

                // Inline Exercise Settings / Notes
                ExerciseNotesField(
                    externalNote: groupSets.first?.notes ?? "",
                    onNoteChange: { newValue, immediate in
                        updateExerciseNote(exerciseId: exercise.id, noteValue: newValue, immediate: immediate)
                    }
                )
            }

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            // Column Headers
            HStack(spacing: 8) {
                Text("SET")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(palette.mutedForeground)
                    .frame(width: 40, alignment: .center)

                VStack(spacing: 1) {
                    Text(unit.upperLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.mutedForeground)
                    if let firstPrev = prevHistory.first, firstPrev.weight > 0 {
                        Text("Prev: \(GymloHelpers.formatWeight(firstPrev.weight))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(palette.accent)
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 1) {
                    Text("REPS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.mutedForeground)
                    if let firstPrev = prevHistory.first, firstPrev.reps > 0 {
                        Text("Prev: \(firstPrev.reps)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(palette.accent)
                    }
                }
                .frame(maxWidth: .infinity)

                Text("DONE")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(palette.mutedForeground)
                    .frame(width: 72, alignment: .center)
            }
            .padding(.horizontal, 6)

            // Set Rows
            VStack(spacing: 8) {
                ForEach(Array(groupSets.enumerated()), id: \.element.id) { index, setItem in
                    let prevSet = index < prevHistory.count ? prevHistory[index] : nil
                    WorkoutSetRowView(
                        set: setItem,
                        prevSet: prevSet,
                        beatTarget: target,
                        isPlateLoaded: isPlateLoaded,
                        isBarbell: isBarbell,
                        unit: unit,
                        isConfirmingDelete: confirmDeleteSetId == setItem.id,
                        onCycleSetType: {
                            cycleSetType(setId: setItem.id)
                        },
                        onWeightChanged: { newWeight in
                            updateSetWeight(setId: setItem.id, newWeight: newWeight)
                        },
                        onRepsChanged: { newReps in
                            updateSetReps(setId: setItem.id, newReps: newReps)
                        },
                        onToggleComplete: {
                            Task { await toggleSetCompleted(setId: setItem.id) }
                        },
                        onDeleteTap: {
                            Task { await handleRemoveSetTap(setId: setItem.id) }
                        }
                    )
                }
            }

            // + Add Set
            Button {
                Task { await addSet(for: exercise.id) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                    Text("Add Set")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(palette.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .gymloCard(cornerRadius: 16, padding: 14)
    }

    // MARK: - PR Target Helpers

    private func beatTarget(for exerciseId: String) -> RecordToBeat {
        var maxW = appState.recordsToBeat[exerciseId]?.maxWeight ?? 0
        var maxR = appState.recordsToBeat[exerciseId]?.maxReps ?? 0
        if maxW == 0, let prevHistory = appState.previousPerformances[exerciseId], !prevHistory.isEmpty {
            for prev in prevHistory {
                if prev.weight > maxW {
                    maxW = prev.weight
                    maxR = prev.reps
                } else if prev.weight == maxW && prev.reps > maxR {
                    maxR = prev.reps
                }
            }
        }
        return RecordToBeat(maxWeight: maxW, maxReps: maxR)
    }

    private func prBadgeText(for target: RecordToBeat) -> String {
        var parts: [String] = []
        if target.maxWeight > 0 {
            parts.append("\(GymloHelpers.formatWeight(target.maxWeight)) \(unit.rawValue)")
        }
        if target.maxReps > 0 {
            parts.append("\(target.maxReps) reps")
        }
        return "PR: " + parts.joined(separator: " · ")
    }

    // MARK: - Draft Persistence & Auto-Save

    private func draftKey(for workoutId: String) -> String {
        "gymlo_active_draft_\(workoutId)"
    }

    private func persistDraft() {
        let draft = ActiveWorkoutDraft(name: workoutName, notes: workoutNotes, sets: sets)
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: draftKey(for: workout.id))
        }
    }

    private func clearDraft(for workoutId: String) {
        UserDefaults.standard.removeObject(forKey: draftKey(for: workoutId))
    }

    private func syncFromWorkout(_ incoming: WorkoutSessionItem) {
        isHydrating = true
        defer { isHydrating = false }

        if loadedWorkoutId != incoming.id {
            loadedWorkoutId = incoming.id

            if let data = UserDefaults.standard.data(forKey: draftKey(for: incoming.id)),
               let draft = try? JSONDecoder().decode(ActiveWorkoutDraft.self, from: data) {
                let draftById = Dictionary(draft.sets.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
                let mergedSets = incoming.sets.map { dbSet -> WorkoutSetItem in
                    guard let saved = draftById[dbSet.id] else { return dbSet }
                    var merged = dbSet
                    merged.weight = saved.weight
                    merged.reps = saved.reps
                    merged.setType = saved.setType
                    merged.isCompleted = saved.isCompleted
                    merged.completedAt = saved.completedAt
                    merged.notes = saved.notes
                    return merged
                }
                sets = mergedSets
                workoutName = draft.name.isEmpty ? (incoming.name.isEmpty ? "Workout" : incoming.name) : draft.name
                workoutNotes = draft.notes
            } else {
                sets = incoming.sets
                workoutName = incoming.name.isEmpty ? "Workout" : incoming.name
                workoutNotes = incoming.notes ?? ""
            }
        } else {
            // Same workout re-fetched after structural mutation: preserve in-flight local edits for existing set IDs
            let localById = Dictionary(sets.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
            sets = incoming.sets.map { dbSet -> WorkoutSetItem in
                guard let local = localById[dbSet.id] else { return dbSet }
                var merged = dbSet
                merged.weight = local.weight
                merged.reps = local.reps
                merged.setType = local.setType
                merged.isCompleted = local.isCompleted
                merged.completedAt = local.completedAt
                merged.notes = local.notes
                return merged
            }
            persistDraft()
        }
    }

    private func cancelPendingAutoSave() {
        debounceSaveTask?.cancel()
        debounceSaveTask = nil
        for (_, task) in exerciseNoteTasks {
            task.cancel()
        }
        exerciseNoteTasks.removeAll()
    }

    private func scheduleAutoSave() {
        persistDraft()
        debounceSaveTask?.cancel()

        let workoutId = workout.id
        let snapshotName = workoutName
        let snapshotNotes = workoutNotes
        let snapshotSets = sets

        debounceSaveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }

            var payload = PatchWorkoutPayload()
            payload.name = snapshotName
            payload.notes = snapshotNotes
            payload.sets = snapshotSets.map { PatchWorkoutSetInput(from: $0) }

            _ = try? await APIClient.shared.patchWorkout(id: workoutId, payload: payload)
        }
    }

    // MARK: - Set Mutations

    private func updateSetWeight(setId: String, newWeight: Double) {
        guard let idx = sets.firstIndex(where: { $0.id == setId }) else { return }
        let target = sets[idx]
        let oldWeight = target.weight
        let sanitized = max(0, (newWeight * 100).rounded() / 100)
        let shouldCascade = target.setNumber == 1 && !target.isCompleted

        var updated = sets
        updated[idx].weight = sanitized

        // Smart Set 1 weight cascade to subsequent uncompleted sets still matching Set 1's old weight
        if shouldCascade {
            for i in updated.indices where i != idx {
                if updated[i].exerciseId == target.exerciseId
                    && updated[i].setNumber > 1
                    && !updated[i].isCompleted
                    && updated[i].weight == oldWeight {
                    updated[i].weight = sanitized
                }
            }
        }

        sets = updated
        scheduleAutoSave()
    }

    private func updateSetReps(setId: String, newReps: Int) {
        guard let idx = sets.firstIndex(where: { $0.id == setId }) else { return }
        var updated = sets
        updated[idx].reps = max(0, newReps)
        sets = updated
        scheduleAutoSave()
    }

    private func cycleSetType(setId: String) {
        guard let idx = sets.firstIndex(where: { $0.id == setId }) else { return }
        var updated = sets
        updated[idx].setType = updated[idx].resolvedSetType.next.rawValue
        sets = updated
        scheduleAutoSave()
    }

    private func updateExerciseNote(exerciseId: String, noteValue: String, immediate: Bool = false) {
        var updated = sets
        for i in updated.indices where updated[i].exerciseId == exerciseId {
            updated[i].notes = noteValue
        }
        sets = updated
        persistDraft()

        exerciseNoteTasks[exerciseId]?.cancel()
        let workoutId = workout.id
        exerciseNoteTasks[exerciseId] = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled else { return }
            }

            var payload = PatchWorkoutPayload()
            payload.updateExerciseNotes = UpdateExerciseNotesInput(
                exerciseId: exerciseId,
                notes: noteValue
            )
            _ = try? await APIClient.shared.patchWorkout(id: workoutId, payload: payload)
        }
    }

    private func toggleSetCompleted(setId: String) async {
        guard let idx = sets.firstIndex(where: { $0.id == setId }) else { return }
        cancelPendingAutoSave()

        let nextCompleted = !sets[idx].isCompleted
        let isoNow = ISO8601DateFormatter().string(from: Date())

        var updated = sets
        updated[idx].isCompleted = nextCompleted
        updated[idx].completedAt = nextCompleted ? isoNow : nil
        let targetSet = updated[idx]
        sets = updated
        persistDraft()

        if nextCompleted {
            let haptic = UIImpactFeedbackGenerator(style: .medium)
            haptic.prepare()
            haptic.impactOccurred()
            restTimer.start(seconds: settingsStore.settings.restPreset1)
        }

        var payload = PatchWorkoutPayload()
        payload.sets = [PatchWorkoutSetInput(from: targetSet)]
        _ = try? await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
    }

    // MARK: - Structural Mutations

    private func addSet(for exerciseId: String) async {
        cancelPendingAutoSave()
        isMutating = true
        actionError = nil
        defer { isMutating = false }

        var payload = PatchWorkoutPayload()
        payload.sets = sets.map { PatchWorkoutSetInput(from: $0) }
        payload.addSetForExerciseId = exerciseId

        do {
            _ = try await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
            await appState.refreshActiveWorkout()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func handleRemoveSetTap(setId: String) async {
        if confirmDeleteSetId != setId {
            confirmDeleteSetId = setId
            deleteSetResetTask?.cancel()
            deleteSetResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { return }
                if confirmDeleteSetId == setId {
                    confirmDeleteSetId = nil
                }
            }
            return
        }

        confirmDeleteSetId = nil
        deleteSetResetTask?.cancel()
        cancelPendingAutoSave()

        // Remove locally immediately so auto-save cannot resurrect it
        sets.removeAll { $0.id == setId }
        persistDraft()

        isMutating = true
        actionError = nil
        defer { isMutating = false }

        var payload = PatchWorkoutPayload()
        payload.removeSetId = setId

        do {
            _ = try await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
            await appState.refreshActiveWorkout()
        } catch {
            actionError = error.localizedDescription
            await appState.refreshActiveWorkout()
        }
    }

    private func handleSelectExercise(_ exercise: ExerciseItem, swappingFrom: String?) async {
        cancelPendingAutoSave()
        isMutating = true
        actionError = nil
        defer { isMutating = false }

        var payload = PatchWorkoutPayload()
        payload.sets = sets.map { PatchWorkoutSetInput(from: $0) }
        if let fromId = swappingFrom {
            payload.swapExercise = SwapExerciseInput(fromExerciseId: fromId, toExerciseId: exercise.id)
        } else {
            payload.addExerciseId = exercise.id
        }

        do {
            _ = try await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
            await appState.refreshActiveWorkout()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func handleRemoveExerciseTap(_ exerciseId: String) async {
        if confirmRemoveExerciseId != exerciseId {
            confirmRemoveExerciseId = exerciseId
            removeExerciseResetTask?.cancel()
            removeExerciseResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { return }
                if confirmRemoveExerciseId == exerciseId {
                    confirmRemoveExerciseId = nil
                }
            }
            return
        }

        confirmRemoveExerciseId = nil
        removeExerciseResetTask?.cancel()
        cancelPendingAutoSave()

        sets.removeAll { $0.exerciseId == exerciseId }
        persistDraft()

        isMutating = true
        actionError = nil
        defer { isMutating = false }

        var payload = PatchWorkoutPayload()
        payload.removeExerciseId = exerciseId

        do {
            _ = try await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
            await appState.refreshActiveWorkout()
        } catch {
            actionError = error.localizedDescription
            await appState.refreshActiveWorkout()
        }
    }

    private func handleDiscardTap() async {
        if !confirmDiscardWorkout {
            confirmDiscardWorkout = true
            discardResetTask?.cancel()
            discardResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                guard !Task.isCancelled else { return }
                confirmDiscardWorkout = false
            }
            return
        }

        confirmDiscardWorkout = false
        discardResetTask?.cancel()
        cancelPendingAutoSave()

        isFinishing = true
        actionError = nil
        defer { isFinishing = false }

        do {
            try await APIClient.shared.deleteWorkout(id: workout.id)
            clearDraft(for: workout.id)
            await appState.handleWorkoutFinished(summary: nil)
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func finishWorkout() async {
        dismissKeyboard()
        cancelPendingAutoSave()
        isFinishing = true
        actionError = nil
        defer { isFinishing = false }

        var payload = PatchWorkoutPayload()
        payload.name = workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Workout" : workoutName
        payload.notes = workoutNotes
        payload.sets = sets.map { PatchWorkoutSetInput(from: $0) }
        payload.finishWorkout = true

        do {
            let response = try await APIClient.shared.patchWorkout(id: workout.id, payload: payload)
            clearDraft(for: workout.id)

            let haptic = UINotificationFeedbackGenerator()
            haptic.prepare()
            haptic.notificationOccurred(.success)

            let summary = WorkoutCompletionSummary(
                workout: response.workout,
                newPRs: response.newPRs ?? []
            )
            await appState.handleWorkoutFinished(summary: summary)
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Inline Exercise Notes Field

private struct ExerciseNotesField: View {
    let externalNote: String
    let onNoteChange: (String, Bool) -> Void

    @Environment(\.palette) private var palette
    @State private var text: String
    @State private var isSyncingExternal: Bool = false

    init(externalNote: String, onNoteChange: @escaping (String, Bool) -> Void) {
        self.externalNote = externalNote
        self.onNoteChange = onNoteChange
        _text = State(initialValue: externalNote)
    }

    var body: some View {
        TextField("Settings / notes (e.g. pin #6, seat 3)...", text: $text)
            .font(.caption)
            .foregroundStyle(palette.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(palette.input)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .submitLabel(.done)
            .onSubmit {
                onNoteChange(text, true)
            }
            .onChange(of: text) { _, newValue in
                guard !isSyncingExternal else { return }
                onNoteChange(newValue, false)
            }
            .onChange(of: externalNote) { _, newExternal in
                if newExternal != text {
                    isSyncingExternal = true
                    text = newExternal
                    isSyncingExternal = false
                }
            }
    }
}

// MARK: - Individual Set Row

private struct WorkoutSetRowView: View {
    let set: WorkoutSetItem
    let prevSet: PreviousSetSummary?
    let beatTarget: RecordToBeat
    let isPlateLoaded: Bool
    let isBarbell: Bool
    let unit: WeightUnit
    let isConfirmingDelete: Bool
    let onCycleSetType: () -> Void
    let onWeightChanged: (Double) -> Void
    let onRepsChanged: (Int) -> Void
    let onToggleComplete: () -> Void
    let onDeleteTap: () -> Void

    @Environment(\.palette) private var palette

    @State private var weightText: String
    @State private var repsText: String

    init(
        set: WorkoutSetItem,
        prevSet: PreviousSetSummary?,
        beatTarget: RecordToBeat,
        isPlateLoaded: Bool,
        isBarbell: Bool,
        unit: WeightUnit,
        isConfirmingDelete: Bool,
        onCycleSetType: @escaping () -> Void,
        onWeightChanged: @escaping (Double) -> Void,
        onRepsChanged: @escaping (Int) -> Void,
        onToggleComplete: @escaping () -> Void,
        onDeleteTap: @escaping () -> Void
    ) {
        self.set = set
        self.prevSet = prevSet
        self.beatTarget = beatTarget
        self.isPlateLoaded = isPlateLoaded
        self.isBarbell = isBarbell
        self.unit = unit
        self.isConfirmingDelete = isConfirmingDelete
        self.onCycleSetType = onCycleSetType
        self.onWeightChanged = onWeightChanged
        self.onRepsChanged = onRepsChanged
        self.onToggleComplete = onToggleComplete
        self.onDeleteTap = onDeleteTap
        _weightText = State(initialValue: set.weight > 0 ? GymloHelpers.formatWeight(set.weight) : "")
        _repsText = State(initialValue: set.reps > 0 ? "\(set.reps)" : "")
    }

    private var isWarmup: Bool {
        set.resolvedSetType == .warmup
    }

    private var beatsWeight: Bool {
        !isWarmup && beatTarget.maxWeight > 0 && set.weight > beatTarget.maxWeight
    }

    private var beatsReps: Bool {
        !isWarmup
            && beatTarget.maxWeight > 0
            && beatTarget.maxReps > 0
            && set.weight >= beatTarget.maxWeight
            && set.reps > beatTarget.maxReps
    }

    private var weightPlaceholder: String {
        if let prev = prevSet, prev.weight > 0 {
            return GymloHelpers.formatWeight(prev.weight)
        }
        return unit.rawValue
    }

    private var repsPlaceholder: String {
        if let prev = prevSet, prev.reps > 0 {
            return "\(prev.reps)"
        }
        return "0"
    }

    private var plateDisplayWeight: Double {
        if set.weight > 0 { return set.weight }
        return prevSet?.weight ?? 0
    }

    private var setTypeColor: Color {
        switch set.resolvedSetType {
        case .normal: return palette.mutedForeground
        case .warmup: return palette.sky
        case .dropset: return palette.purple
        case .failure: return palette.destructive
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                // Set Number & Set Type Cycler
                Button {
                    onCycleSetType()
                } label: {
                    VStack(spacing: 2) {
                        Text("\(set.setNumber)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(palette.foreground)

                        if let badge = set.resolvedSetType.badgeText {
                            Text(badge)
                                .font(.system(size: 9, weight: .black))
                                .foregroundStyle(setTypeColor)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(setTypeColor.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(setTypeColor.opacity(0.4), lineWidth: 1)
                                )
                        }
                    }
                    .frame(width: 40, minHeight: 38)
                    .background(palette.card)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Set \(set.setNumber), tap to change set type")

                // Weight Input
                ZStack(alignment: .topTrailing) {
                    TextField(weightPlaceholder, text: $weightText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 6)
                        .frame(height: 38)
                        .background(palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(beatsWeight ? palette.amber : palette.border, lineWidth: beatsWeight ? 1.5 : 1)
                        )
                        .onChange(of: weightText) { _, newText in
                            let filtered = sanitizeDecimalInput(newText)
                            if filtered != newText {
                                weightText = filtered
                                return
                            }
                            let parsed = Double(filtered) ?? 0
                            if abs(parsed - set.weight) > 0.0001 {
                                onWeightChanged(parsed)
                            }
                        }

                    if beatsWeight {
                        Circle()
                            .fill(palette.amber)
                            .frame(width: 9, height: 9)
                            .overlay(
                                Circle()
                                    .stroke(palette.card, lineWidth: 1.5)
                            )
                            .offset(x: 3, y: -3)
                    }
                }
                .frame(maxWidth: .infinity)

                // Reps Input
                ZStack(alignment: .topTrailing) {
                    TextField(repsPlaceholder, text: $repsText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 6)
                        .frame(height: 38)
                        .background(palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(beatsReps ? palette.amber : palette.border, lineWidth: beatsReps ? 1.5 : 1)
                        )
                        .onChange(of: repsText) { _, newText in
                            let filtered = newText.filter { $0.isNumber }
                            if filtered != newText {
                                repsText = filtered
                                return
                            }
                            let parsed = Int(filtered) ?? 0
                            if parsed != set.reps {
                                onRepsChanged(parsed)
                            }
                        }

                    if beatsReps {
                        Circle()
                            .fill(palette.amber)
                            .frame(width: 9, height: 9)
                            .overlay(
                                Circle()
                                    .stroke(palette.card, lineWidth: 1.5)
                            )
                            .offset(x: 3, y: -3)
                    }
                }
                .frame(maxWidth: .infinity)

                // Complete & 2-Tap Delete
                HStack(spacing: 6) {
                    Button {
                        onToggleComplete()
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .black))
                            .foregroundStyle(set.isCompleted ? palette.accentForeground : palette.mutedForeground)
                            .frame(width: 36, height: 36)
                            .background(set.isCompleted ? palette.accent : palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(set.isCompleted ? palette.accent : palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(set.isCompleted ? "Mark set incomplete" : "Complete set")

                    Button {
                        onDeleteTap()
                    } label: {
                        if isConfirmingDelete {
                            Text("Del?")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.destructive)
                                .padding(.horizontal, 5)
                                .frame(height: 30)
                                .background(palette.destructive.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(palette.destructive.opacity(0.45), lineWidth: 1)
                                )
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(palette.mutedForeground)
                                .frame(width: 28, height: 30)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete set")
                }
                .frame(width: 72, alignment: .center)
            }

            // Plate Breakdown & Quick-Adders for Plate-Loaded Exercises
            if isPlateLoaded {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 4) {
                        Text("Plates/Side:")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.mutedForeground)
                        Text(
                            GymloHelpers.formatPlateBreakdown(
                                totalWeight: plateDisplayWeight,
                                isBarbell: isBarbell,
                                unit: unit
                            )
                        )
                        .font(.caption2.weight(.bold).monospaced())
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(GymloConstants.plateQuickAddersLbs, id: \.self) { increment in
                                Button {
                                    let next = ((set.weight + increment) * 100).rounded() / 100
                                    onWeightChanged(next)
                                } label: {
                                    Text("+\(GymloHelpers.formatWeight(increment))")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(palette.foreground)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(palette.secondary)
                                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(palette.border, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                weightText = ""
                                onWeightChanged(0)
                            } label: {
                                Text("Clear")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(palette.mutedForeground)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(palette.card)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 4)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(palette.border.opacity(0.6))
                        .frame(height: 1)
                }
            }
        }
        .padding(10)
        .background(set.isCompleted ? palette.secondary : palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(set.isCompleted ? palette.accent : palette.border, lineWidth: set.isCompleted ? 1.5 : 1)
        )
        .onChange(of: set.weight) { _, newValue in
            let currentParsed = Double(weightText) ?? 0
            if abs(currentParsed - newValue) > 0.0001 {
                weightText = newValue > 0 ? GymloHelpers.formatWeight(newValue) : ""
            }
        }
        .onChange(of: set.reps) { _, newValue in
            let currentParsed = Int(repsText) ?? 0
            if currentParsed != newValue {
                repsText = newValue > 0 ? "\(newValue)" : ""
            }
        }
    }

    private func sanitizeDecimalInput(_ input: String) -> String {
        var hasDecimal = false
        var result = ""
        for ch in input {
            if ch.isNumber {
                result.append(ch)
            } else if ch == "." && !hasDecimal {
                hasDecimal = true
                result.append(ch)
            }
        }
        return result
    }
}

// MARK: - Chip Flow Layout (iOS 16+)

private struct WorkoutChipFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let childProposal = ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil)
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(childProposal)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
        }

        return CGSize(width: min(maxWidth, totalWidth), height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
        }
    }
}

// MARK: - Workout Completion Sheet

struct WorkoutCompletionSheet: View {
    let summary: WorkoutCompletionSummary

    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    private var unit: WeightUnit {
        settingsStore.settings.weightUnit
    }

    private var displayDurationSeconds: Int {
        if summary.workout.durationSeconds > 0 {
            return summary.workout.durationSeconds
        }
        if let start = GymloHelpers.parseISODate(summary.workout.startedAt) {
            let end = GymloHelpers.parseISODate(summary.workout.completedAt) ?? Date()
            return max(0, Int(end.timeIntervalSince(start)))
        }
        return 0
    }

    var body: some View {
        ZStack {
            palette.background
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(palette.accent)
                            .frame(width: 64, height: 64)
                        GymloLogoView(size: 36, color: palette.accentForeground)
                    }
                    .padding(.top, 12)

                    VStack(spacing: 6) {
                        Text("Workout Complete!")
                            .font(.title2.weight(.black))
                            .foregroundStyle(palette.foreground)

                        Text("Solid session. Stats and personal records have been saved.")
                            .font(.caption)
                            .foregroundStyle(palette.mutedForeground)
                            .multilineTextAlignment(.center)
                    }

                    // 3-Column Summary
                    HStack(spacing: 10) {
                        summaryStatTile(
                            label: "DURATION",
                            value: GymloHelpers.formatTime(displayDurationSeconds),
                            valueColor: palette.foreground
                        )

                        summaryStatTile(
                            label: "VOLUME",
                            value: "\(Int(summary.workout.computedVolume.rounded())) \(unit.rawValue)",
                            valueColor: palette.accent
                        )

                        summaryStatTile(
                            label: "SETS",
                            value: "\(summary.workout.computedCompletedSetsCount)",
                            valueColor: palette.foreground
                        )
                    }

                    // Optional New Personal Records Card
                    if !summary.newPRs.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "trophy.fill")
                                    .font(.system(size: 13, weight: .bold))
                                Text("NEW PERSONAL RECORDS!")
                                    .font(.caption.weight(.black))
                                    .tracking(0.5)
                            }
                            .foregroundStyle(palette.amber)

                            VStack(spacing: 8) {
                                ForEach(summary.newPRs) { pr in
                                    HStack(spacing: 8) {
                                        Text(pr.exercise?.name ?? "Exercise")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(palette.foreground)
                                            .lineLimit(1)

                                        Spacer(minLength: 8)

                                        Text(prValueText(pr))
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(palette.amber)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.amber.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.amber.opacity(0.4), lineWidth: 1)
                        )
                    }

                    Button {
                        appState.activeTab = .history
                        appState.completionSummary = nil
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.accentForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(palette.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .gymloCard(cornerRadius: 18, padding: 20)
                .padding(.horizontal, 18)
                .padding(.vertical, 28)
            }

            ConfettiView()
                .allowsHitTesting(false)
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private func summaryStatTile(label: String, value: String, valueColor: Color) -> some View {
        VStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(palette.mutedForeground)

            Text(value)
                .font(.subheadline.weight(.black).monospacedDigit())
                .foregroundStyle(valueColor)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private func prValueText(_ pr: PersonalRecordItem) -> String {
        let base = "\(GymloHelpers.formatWeight(pr.value)) \(unit.rawValue)"
        if let reps = pr.workoutSet?.reps, reps > 0 {
            return "\(base) · \(reps) reps"
        }
        return base
    }
}
