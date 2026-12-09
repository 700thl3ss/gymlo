import SwiftUI

private struct DraftRoutineExercise: Identifiable, Equatable {
    let id: UUID
    let exerciseId: String
    let name: String
    let primaryMuscle: String
    let category: String
    var targetSets: Int
    var targetReps: String
    var notes: String
    var isNoteExpanded: Bool
}

struct RoutineEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let editingRoutine: RoutineItem?

    @State private var name: String
    @State private var descriptionText: String
    @State private var draftExercises: [DraftRoutineExercise] = []
    @State private var didHydrateDrafts: Bool = false

    @State private var showExercisePicker: Bool = false
    @State private var showCreateCustomSheet: Bool = false
    @State private var isSaving: Bool = false
    @State private var errorMessage: String?

    init(editingRoutine: RoutineItem? = nil) {
        self.editingRoutine = editingRoutine
        _name = State(initialValue: editingRoutine?.name ?? "")
        _descriptionText = State(initialValue: editingRoutine?.description ?? "")
    }

    private var isEditing: Bool {
        editingRoutine != nil
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var selectedExerciseIds: Set<String> {
        Set(draftExercises.map { $0.exerciseId })
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                List {
                    if let errorMessage {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.subheadline)
                                .foregroundStyle(palette.destructive)
                            Text(errorMessage)
                                .font(.subheadline)
                                .foregroundStyle(palette.destructive)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .background(palette.destructive.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.destructive.opacity(0.45), lineWidth: 1)
                        )
                        .moveDisabled(true)
                        .deleteDisabled(true)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }

                    // Routine metadata fields
                    routineDetailsCard
                        .moveDisabled(true)
                        .deleteDisabled(true)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    // Selected exercises section header
                    selectedExercisesHeader
                        .moveDisabled(true)
                        .deleteDisabled(true)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    if draftExercises.isEmpty {
                        emptySelectedCard
                            .moveDisabled(true)
                            .deleteDisabled(true)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else {
                        ForEach(draftExercises) { item in
                            let rowIndex = draftExercises.firstIndex(where: { $0.id == item.id }) ?? 0
                            selectedExerciseRow(item: item, index: rowIndex)
                                .deleteDisabled(true)
                                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 8))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                        .onMove(perform: moveExercises)
                    }

                    // Add exercises actions footer
                    addExercisesFooter
                        .moveDisabled(true)
                        .deleteDisabled(true)
                        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 24, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.background)
                .environment(\.editMode, .constant(.active))

                // Bottom Save Bar
                VStack(spacing: 0) {
                    Divider()
                        .overlay(palette.border)

                    Button {
                        Task { await saveRoutine() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSaving {
                                ProgressView()
                                    .tint(palette.accentForeground)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                            }
                            Text(isSaving ? "Saving..." : (isEditing ? "Save Changes" : "Save Routine"))
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            trimmedName.isEmpty || isSaving
                                ? palette.accent.opacity(0.45)
                                : palette.accent
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(trimmedName.isEmpty || isSaving)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(palette.card)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(isEditing ? "Edit Routine" : "New Routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(palette.mutedForeground)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Create") {
                        Task { await saveRoutine() }
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(trimmedName.isEmpty || isSaving ? palette.mutedForeground : palette.accent)
                    .disabled(trimmedName.isEmpty || isSaving)
                }
            }
            .onAppear {
                hydrateDraftsIfNeeded()
            }
            .sheet(isPresented: $showExercisePicker) {
                RoutineExercisePickerSheet(
                    selectedIds: selectedExerciseIds,
                    onAddExercise: { exercise in
                        appendExercise(exercise)
                    }
                )
            }
            .sheet(isPresented: $showCreateCustomSheet) {
                CreateExerciseSheet { created in
                    appendExercise(created)
                }
            }
        }
    }

    private var routineDetailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 3) {
                    Text("Routine Name")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedForeground)
                    Text("*")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.destructive)
                }

                TextField("e.g. Push Day, Upper Hypertrophy", text: $name)
                    .textInputAutocapitalization(.words)
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(palette.input)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Description")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedForeground)

                TextField("Optional notes or focus for this routine...", text: $descriptionText, axis: .vertical)
                    .lineLimit(2...5)
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(palette.input)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
            }
        }
        .gymloCard(cornerRadius: 14, padding: 14)
    }

    private var selectedExercisesHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Selected Exercises (\(draftExercises.count))")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.foreground)

                if draftExercises.count > 1 {
                    Text("Drag the grip handle to reorder")
                        .font(.caption2)
                        .foregroundStyle(palette.mutedForeground)
                }
            }

            Spacer()

            Button {
                showExercisePicker = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.caption2.weight(.bold))
                    Text("Add Exercises")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(palette.accentForeground)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.borderless)
        }
    }

    private var emptySelectedCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "dumbbell")
                .font(.title3)
                .foregroundStyle(palette.mutedForeground)
            Text("No exercises selected yet")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.foreground)
            Text("Tap Add Exercises below to build this routine.")
                .font(.caption)
                .foregroundStyle(palette.mutedForeground)
        }
        .frame(maxWidth: .infinity)
        .gymloCard(cornerRadius: 12, padding: 20)
    }

    private func selectedExerciseRow(item: DraftRoutineExercise, index: Int) -> some View {
        let hasNote = !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(index + 1).")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: 20, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.foreground)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\(item.primaryMuscle) • \(item.category)")
                        .font(.caption2)
                        .foregroundStyle(palette.mutedForeground)
                }

                Spacer(minLength: 4)

                Button {
                    removeExercise(id: item.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.destructive)
                        .frame(width: 30, height: 30)
                        .background(palette.destructive.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(palette.destructive.opacity(0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove \(item.name)")
            }

            HStack(spacing: 10) {
                // Compact targetSets stepper pill (1...50, default 2) — NO target reps
                HStack(spacing: 6) {
                    HStack(spacing: 0) {
                        Button {
                            adjustSets(for: item.id, delta: -1)
                        } label: {
                            Image(systemName: "minus")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(
                                    item.targetSets > 1 ? palette.foreground : palette.mutedForeground.opacity(0.45)
                                )
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .disabled(item.targetSets <= 1)

                        Text("\(item.targetSets)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(palette.foreground)
                            .frame(minWidth: 24)
                            .multilineTextAlignment(.center)

                        Button {
                            adjustSets(for: item.id, delta: 1)
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(
                                    item.targetSets < 50 ? palette.foreground : palette.mutedForeground.opacity(0.45)
                                )
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .disabled(item.targetSets >= 50)
                    }
                    .background(palette.input)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )

                    Text("sets")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedForeground)
                }

                Spacer(minLength: 4)

                // Inline "+ note" / "Note" toggle
                Button {
                    toggleNoteExpanded(for: item.id)
                } label: {
                    HStack(spacing: 4) {
                        if item.isNoteExpanded || hasNote {
                            Image(systemName: "note.text")
                                .font(.caption2.weight(.semibold))
                            Text("Note")
                                .font(.caption.weight(.semibold))
                        } else {
                            Text("+ note")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .foregroundStyle(
                        item.isNoteExpanded || hasNote ? palette.accent : palette.mutedForeground
                    )
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        item.isNoteExpanded || hasNote ? palette.accent.opacity(0.14) : palette.secondary
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(
                                item.isNoteExpanded || hasNote ? palette.accent.opacity(0.45) : palette.border,
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.borderless)
            }

            if item.isNoteExpanded {
                TextField("Machine / seat setting note (e.g. Seat #4, pin 3)...", text: noteBinding(for: item.id))
                    .font(.caption)
                    .foregroundStyle(palette.foreground)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(palette.input)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
            }
        }
        .gymloCard(cornerRadius: 12, padding: 12)
    }

    private var addExercisesFooter: some View {
        HStack(spacing: 10) {
            Button {
                showExercisePicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption.weight(.semibold))
                    Text("Add Exercises")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(palette.foreground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(palette.card)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.borderless)

            Button {
                showCreateCustomSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                    Text("Custom")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(palette.accent.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.accent.opacity(0.45), lineWidth: 1)
                )
            }
            .buttonStyle(.borderless)
        }
    }

    private func hydrateDraftsIfNeeded() {
        guard !didHydrateDrafts else { return }
        didHydrateDrafts = true

        guard let editingRoutine else { return }
        let sorted = (editingRoutine.exercises ?? []).sorted { $0.orderIndex < $1.orderIndex }
        draftExercises = sorted.map { re in
            let resolved = re.exercise ?? appState.exercises.first(where: { $0.id == re.exerciseId })
            let existingNote = re.notes ?? ""
            return DraftRoutineExercise(
                id: UUID(),
                exerciseId: re.exerciseId,
                name: resolved?.name ?? "Exercise",
                primaryMuscle: resolved?.primaryMuscle ?? "General",
                category: resolved?.category ?? "Standard",
                targetSets: max(1, min(50, re.targetSets)),
                targetReps: re.targetReps.isEmpty ? "8-12" : re.targetReps,
                notes: existingNote,
                isNoteExpanded: !existingNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
        }
    }

    private func appendExercise(_ exercise: ExerciseItem) {
        let draft = DraftRoutineExercise(
            id: UUID(),
            exerciseId: exercise.id,
            name: exercise.name,
            primaryMuscle: exercise.primaryMuscle,
            category: exercise.category,
            targetSets: 2,
            targetReps: "8-12",
            notes: "",
            isNoteExpanded: false
        )
        draftExercises.append(draft)
    }

    private func removeExercise(id: UUID) {
        draftExercises.removeAll { $0.id == id }
    }

    private func adjustSets(for id: UUID, delta: Int) {
        guard let idx = draftExercises.firstIndex(where: { $0.id == id }) else { return }
        draftExercises[idx].targetSets = max(1, min(50, draftExercises[idx].targetSets + delta))
    }

    private func toggleNoteExpanded(for id: UUID) {
        guard let idx = draftExercises.firstIndex(where: { $0.id == id }) else { return }
        draftExercises[idx].isNoteExpanded.toggle()
    }

    private func noteBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: {
                draftExercises.first(where: { $0.id == id })?.notes ?? ""
            },
            set: { newValue in
                if let idx = draftExercises.firstIndex(where: { $0.id == id }) {
                    draftExercises[idx].notes = newValue
                }
            }
        )
    }

    private func moveExercises(from source: IndexSet, to destination: Int) {
        draftExercises.move(fromOffsets: source, toOffset: destination)
    }

    private func saveRoutine() async {
        let finalName = trimmedName
        guard !finalName.isEmpty else {
            errorMessage = "Please enter a routine name."
            return
        }

        isSaving = true
        errorMessage = nil

        let trimmedDesc = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let exerciseInputs: [RoutineExerciseInput] = draftExercises.map { item in
            let trimmedNote = item.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            return RoutineExerciseInput(
                exerciseId: item.exerciseId,
                targetSets: item.targetSets,
                targetReps: item.targetReps.isEmpty ? "8-12" : item.targetReps,
                notes: trimmedNote.isEmpty ? nil : trimmedNote
            )
        }

        do {
            if let editingRoutine {
                let payload = UpdateRoutinePayload(
                    name: finalName,
                    description: trimmedDesc,
                    exercises: exerciseInputs
                )
                _ = try await APIClient.shared.updateRoutine(id: editingRoutine.id, payload: payload)
            } else {
                let payload = CreateRoutinePayload(
                    name: finalName,
                    description: trimmedDesc.isEmpty ? nil : trimmedDesc,
                    exercises: exerciseInputs
                )
                _ = try await APIClient.shared.createRoutine(payload)
            }

            await appState.refreshRoutines()
            isSaving = false
            dismiss()
        } catch let err as APIError {
            isSaving = false
            if case .unauthorized = err {
                dismiss()
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    appState.showAuthModal = true
                }
            } else {
                errorMessage = err.localizedDescription
            }
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }
}

private struct RoutineExercisePickerSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let selectedIds: Set<String>
    let onAddExercise: (ExerciseItem) -> Void

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "All"
    @State private var locallyAddedIds: Set<String> = []
    @State private var showCreateCustom: Bool = false

    private var allAddedIds: Set<String> {
        selectedIds.union(locallyAddedIds)
    }

    private var filteredExercises: [ExerciseItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return appState.exercises.filter { ex in
            if selectedCategory != "All" && ex.category.caseInsensitiveCompare(selectedCategory) != .orderedSame {
                return false
            }
            if !query.isEmpty {
                let haystack = "\(ex.name) \(ex.primaryMuscle) \(ex.category) \(ex.equipment ?? "")".lowercased()
                if !haystack.contains(query) {
                    return false
                }
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Search + "+ Custom" row
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(palette.mutedForeground)

                        TextField("Search exercises...", text: $searchText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .font(.subheadline)
                            .foregroundStyle(palette.foreground)

                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.mutedForeground)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(palette.input)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )

                    Button {
                        showCreateCustom = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.caption2.weight(.bold))
                            Text("Custom")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .background(palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                // Category filter pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(GymloConstants.exerciseCategories, id: \.self) { category in
                            let isSelected = selectedCategory == category
                            Button {
                                selectedCategory = category
                            } label: {
                                Text(category)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? palette.accentForeground : palette.foreground)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(isSelected ? palette.accent : palette.card)
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(isSelected ? palette.accent : palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 1)
                }

                // Exercise list
                ScrollView {
                    if filteredExercises.isEmpty {
                        VStack(spacing: 10) {
                            Text("No matching exercises")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.foreground)
                            Button {
                                showCreateCustom = true
                            } label: {
                                Text("+ Create Custom Exercise")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.accentForeground)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(palette.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .gymloCard(cornerRadius: 12, padding: 20)
                        .padding(.horizontal, 16)
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(filteredExercises) { exercise in
                                let isAdded = allAddedIds.contains(exercise.id)
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(exercise.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(palette.foreground)
                                                .multilineTextAlignment(.leading)

                                            if exercise.isCustom == true {
                                                Text("CUSTOM")
                                                    .font(.caption2.weight(.bold))
                                                    .foregroundStyle(palette.accent)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1)
                                                    .background(palette.accent.opacity(0.15))
                                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                            }
                                        }

                                        Text("\(exercise.primaryMuscle) • \(exercise.category)")
                                            .font(.caption)
                                            .foregroundStyle(palette.mutedForeground)
                                    }

                                    Spacer(minLength: 8)

                                    Button {
                                        guard !isAdded else { return }
                                        locallyAddedIds.insert(exercise.id)
                                        onAddExercise(exercise)
                                    } label: {
                                        Text(isAdded ? "Added" : "+ Add")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(isAdded ? palette.mutedForeground : palette.accentForeground)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(isAdded ? palette.secondary : palette.accent)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(isAdded ? palette.border : palette.accent, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isAdded)
                                }
                                .gymloCard(cornerRadius: 12, padding: 12)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                    }
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Add Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)
                }
            }
            .sheet(isPresented: $showCreateCustom) {
                CreateExerciseSheet(initialName: searchText.trimmingCharacters(in: .whitespacesAndNewlines)) { created in
                    locallyAddedIds.insert(created.id)
                    onAddExercise(created)
                }
            }
        }
    }
}
