import SwiftUI

struct ExercisePickerSheet: View {
    let title: String
    var excludingIds: Set<String> = []
    let onSelect: (ExerciseItem) -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "All"
    @State private var selectedMuscle: String = "All"
    @State private var isLoading: Bool = false

    private var isSwapMode: Bool {
        title.localizedCaseInsensitiveContains("Swap")
    }

    private var filteredExercises: [ExerciseItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return appState.exercises.filter { ex in
            if excludingIds.contains(ex.id) {
                return false
            }
            if selectedCategory != "All" && ex.category != selectedCategory {
                return false
            }
            if selectedMuscle != "All" && ex.primaryMuscle != selectedMuscle {
                return false
            }
            if !query.isEmpty {
                let matchesName = ex.name.lowercased().contains(query)
                let matchesMuscle = ex.primaryMuscle.lowercased().contains(query)
                let matchesEquip = (ex.equipment ?? "").lowercased().contains(query)
                if !(matchesName || matchesMuscle || matchesEquip) {
                    return false
                }
            }
            return true
        }
    }

    private var hasActiveFilters: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedCategory != "All"
            || selectedMuscle != "All"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: isSwapMode ? "arrow.left.arrow.right" : "dumbbell.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.accent)

                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.foreground)

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.mutedForeground)
                        .frame(width: 30, height: 30)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(palette.card)

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            // Search & Filter Pills
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)

                    TextField("Search Smith machine, cable, dumbbells...", text: $searchText)
                        .font(.subheadline)
                        .foregroundStyle(palette.foreground)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 15))
                                .foregroundStyle(palette.mutedForeground)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.input)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )

                // Equipment / Category Pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(GymloConstants.exerciseCategories, id: \.self) { category in
                            let isSelected = selectedCategory == category
                            Button {
                                selectedCategory = category
                            } label: {
                                Text(category)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedForeground)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? palette.accent : palette.secondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(isSelected ? palette.accent : palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Muscle Group Pills (Forearms strictly between Triceps and Core)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(GymloConstants.muscleGroups, id: \.self) { muscle in
                            let isSelected = selectedMuscle == muscle
                            Button {
                                selectedMuscle = muscle
                            } label: {
                                Text(muscle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedForeground)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? palette.accent : palette.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(isSelected ? palette.accent : palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(14)
            .background(palette.card)

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            // Exercise List
            ScrollView {
                if isLoading && appState.exercises.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView()
                            .tint(palette.accent)
                        Text("Loading exercises...")
                            .font(.subheadline)
                            .foregroundStyle(palette.mutedForeground)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else if filteredExercises.isEmpty {
                    VStack(spacing: 10) {
                        Text("No exercises matching your filter.")
                            .font(.subheadline)
                            .foregroundStyle(palette.mutedForeground)

                        if hasActiveFilters {
                            Button {
                                searchText = ""
                                selectedCategory = "All"
                                selectedMuscle = "All"
                            } label: {
                                Text("Reset Filters")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.foreground)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(palette.secondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(palette.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredExercises) { exercise in
                            Button {
                                onSelect(exercise)
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(exercise.name)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(palette.foreground)
                                            .multilineTextAlignment(.leading)

                                        Text(subtitleText(for: exercise))
                                            .font(.caption)
                                            .foregroundStyle(palette.mutedForeground)
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 8)

                                    Image(systemName: isSwapMode ? "arrow.left.arrow.right" : "plus")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(palette.accent)
                                        .frame(width: 30, height: 30)
                                        .background(palette.secondary)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(palette.border, lineWidth: 1)
                                        )
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Rectangle()
                                .fill(palette.border)
                                .frame(height: 1)
                                .padding(.leading, 16)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .background(palette.background)
        }
        .background(palette.background.ignoresSafeArea())
        .task {
            if appState.exercises.isEmpty {
                isLoading = true
                await appState.refreshExercises()
                isLoading = false
            }
        }
    }

    private func subtitleText(for exercise: ExerciseItem) -> String {
        var parts = [exercise.primaryMuscle, exercise.category]
        if let equipment = exercise.equipment, !equipment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(equipment)
        }
        return parts.joined(separator: " • ")
    }
}
