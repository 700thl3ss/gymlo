import SwiftUI

struct CreateExerciseSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var initialName: String = ""
    var onCreated: ((ExerciseItem) -> Void)? = nil

    @State private var name: String
    @State private var primaryMuscle: String = "Chest"
    @State private var category: String = "Smith Machine"
    @State private var equipment: String = ""
    @State private var instructions: String = ""
    @State private var isSubmitting: Bool = false
    @State private var errorMessage: String?

    init(initialName: String = "", onCreated: ((ExerciseItem) -> Void)? = nil) {
        self.initialName = initialName
        self.onCreated = onCreated
        _name = State(initialValue: initialName)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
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
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        // Exercise Name *
                        fieldBlock(label: "Exercise Name", required: true) {
                            TextField("e.g. Smith Machine Incline Press", text: $name)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled(false)
                                .foregroundStyle(palette.foreground)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .background(palette.input)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                        }

                        // Primary Muscle *
                        fieldBlock(label: "Primary Muscle", required: true) {
                            Menu {
                                Picker("Primary Muscle", selection: $primaryMuscle) {
                                    ForEach(GymloConstants.selectableMuscleGroups, id: \.self) { muscle in
                                        Text(muscle).tag(muscle)
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(primaryMuscle)
                                        .foregroundStyle(palette.foreground)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.mutedForeground)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .background(palette.input)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                            }
                        }

                        // Category *
                        fieldBlock(label: "Category", required: true) {
                            Menu {
                                Picker("Category", selection: $category) {
                                    ForEach(GymloConstants.customExerciseCategories, id: \.self) { item in
                                        Text(item).tag(item)
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(category)
                                        .foregroundStyle(palette.foreground)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.mutedForeground)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .background(palette.input)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                            }
                        }

                        // Equipment (optional)
                        fieldBlock(label: "Equipment", required: false) {
                            TextField("Defaults to Standard if left blank", text: $equipment)
                                .textInputAutocapitalization(.words)
                                .foregroundStyle(palette.foreground)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 11)
                                .background(palette.input)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                        }

                        // Instructions / Notes
                        fieldBlock(label: "Instructions / Notes", required: false) {
                            TextField(
                                "Setup cues, seat height, grip width, or form tips...",
                                text: $instructions,
                                axis: .vertical
                            )
                            .lineLimit(3...6)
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
                    .gymloCard(cornerRadius: 14, padding: 16)

                    Button {
                        Task { await submit() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSubmitting {
                                ProgressView()
                                    .tint(palette.accentForeground)
                            } else {
                                Image(systemName: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                            }
                            Text(isSubmitting ? "Creating..." : "Create Exercise")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(palette.accentForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(trimmedName.isEmpty || isSubmitting ? palette.accent.opacity(0.45) : palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(trimmedName.isEmpty || isSubmitting)
                }
                .padding(16)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("New Custom Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(palette.mutedForeground)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await submit() }
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(trimmedName.isEmpty || isSubmitting ? palette.mutedForeground : palette.accent)
                    .disabled(trimmedName.isEmpty || isSubmitting)
                }
            }
        }
    }

    @ViewBuilder
    private func fieldBlock<Content: View>(
        label: String,
        required: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 3) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedForeground)
                if required {
                    Text("*")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.destructive)
                }
            }
            content()
        }
    }

    private func submit() async {
        let finalName = trimmedName
        guard !finalName.isEmpty else {
            errorMessage = "Please enter an exercise name."
            return
        }

        isSubmitting = true
        errorMessage = nil

        let trimmedEquipment = equipment.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedInstructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)

        let payload = CreateExercisePayload(
            name: finalName,
            primaryMuscle: primaryMuscle,
            category: category,
            equipment: trimmedEquipment.isEmpty ? "Standard" : trimmedEquipment,
            instructions: trimmedInstructions
        )

        do {
            let created = try await APIClient.shared.createExercise(payload)
            if !appState.exercises.contains(where: { $0.id == created.id }) {
                appState.exercises.append(created)
            }
            await appState.refreshExercises()
            isSubmitting = false
            onCreated?(created)
            dismiss()
        } catch let err as APIError {
            isSubmitting = false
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
            isSubmitting = false
            errorMessage = error.localizedDescription
        }
    }
}
