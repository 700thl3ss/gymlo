import SwiftUI

struct ExerciseLibraryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.palette) private var palette

    @State private var searchText: String = ""
    @State private var selectedCategory: String = "All"
    @State private var selectedMuscle: String = "All"
    @State private var showCreateSheet: Bool = false
    @State private var selectedExercise: ExerciseItem?

    private var filteredExercises: [ExerciseItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return appState.exercises.filter { ex in
            if selectedCategory != "All" && ex.category.caseInsensitiveCompare(selectedCategory) != .orderedSame {
                return false
            }
            if selectedMuscle != "All" && ex.primaryMuscle.caseInsensitiveCompare(selectedMuscle) != .orderedSame {
                return false
            }
            if !query.isEmpty {
                let haystack = [
                    ex.name,
                    ex.primaryMuscle,
                    ex.category,
                    ex.equipment ?? "",
                    ex.secondaryMuscles ?? "",
                ]
                .joined(separator: " ")
                .lowercased()
                if !haystack.contains(query) {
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                searchBar
                filterPillsSection

                // Results summary bar
                HStack {
                    Text("\(filteredExercises.count) \(filteredExercises.count == 1 ? "exercise" : "exercises")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedForeground)
                    Spacer()
                    if hasActiveFilters {
                        Button("Reset Filters") {
                            searchText = ""
                            selectedCategory = "All"
                            selectedMuscle = "All"
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    }
                }
                .padding(.horizontal, 2)

                if filteredExercises.isEmpty {
                    emptyStateCard
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredExercises) { exercise in
                            exerciseCard(exercise)
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(palette.background.ignoresSafeArea())
        .refreshable {
            await appState.refreshExercises()
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateExerciseSheet(initialName: searchText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .sheet(item: $selectedExercise) { exercise in
            ExerciseDetailSheet(exercise: exercise)
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "book.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.accent)
                    Text("Exercise Library")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.foreground)
                }

                Spacer(minLength: 8)

                Button {
                    if appState.isAuthenticated {
                        showCreateSheet = true
                    } else {
                        appState.showAuthModal = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("New Exercise")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Text("Explore 80+ standard movements including Smith Machine and specialized gym machines.")
                .font(.subheadline)
                .foregroundStyle(palette.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(palette.mutedForeground)

            TextField("Search exercises by name, Smith machine, equipment...", text: $searchText)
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
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(palette.input)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private var filterPillsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Categories
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GymloConstants.exerciseCategories, id: \.self) { category in
                        filterPill(
                            title: category,
                            isSelected: selectedCategory == category
                        ) {
                            selectedCategory = category
                        }
                    }
                }
                .padding(.vertical, 1)
            }

            // Muscle groups (Forearms strictly between Triceps and Core)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GymloConstants.muscleGroups, id: \.self) { muscle in
                        filterPill(
                            title: muscle,
                            isSelected: selectedMuscle == muscle
                        ) {
                            selectedMuscle = muscle
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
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

    private func exerciseCard(_ exercise: ExerciseItem) -> some View {
        let equipmentLabel: String = {
            if let eq = exercise.equipment?.trimmingCharacters(in: .whitespacesAndNewlines), !eq.isEmpty {
                return eq
            }
            return "None"
        }()

        return Button {
            selectedExercise = exercise
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(exercise.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.foreground)
                            .multilineTextAlignment(.leading)

                        if exercise.isCustom == true {
                            Text("CUSTOM")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(palette.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(palette.accent.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(palette.accent.opacity(0.45), lineWidth: 1)
                                )
                        }
                    }

                    Text("\(exercise.primaryMuscle) • \(exercise.category) • \(equipmentLabel)")
                        .font(.caption)
                        .foregroundStyle(palette.mutedForeground)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedForeground)
            }
            .contentShape(Rectangle())
            .gymloCard(cornerRadius: 12, padding: 14)
        }
        .buttonStyle(.plain)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(palette.mutedForeground)

            Text("No matching exercises")
                .font(.headline)
                .foregroundStyle(palette.foreground)

            Text("Try adjusting your search or filters, or create a custom exercise.")
                .font(.subheadline)
                .foregroundStyle(palette.mutedForeground)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                if hasActiveFilters {
                    Button {
                        searchText = ""
                        selectedCategory = "All"
                        selectedMuscle = "All"
                    } label: {
                        Text("Clear Filters")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.foreground)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    if appState.isAuthenticated {
                        showCreateSheet = true
                    } else {
                        appState.showAuthModal = true
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                        Text("New Exercise")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .gymloCard(cornerRadius: 14, padding: 24)
    }
}

private struct ExerciseDetailSheet: View {
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let exercise: ExerciseItem

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    private var resolvedEquipment: String {
        if let eq = exercise.equipment?.trimmingCharacters(in: .whitespacesAndNewlines), !eq.isEmpty {
            return eq
        }
        return "None"
    }

    private var resolvedInstructions: String? {
        guard let raw = exercise.instructions?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("Exercise Info")
                                .font(.caption.weight(.semibold))
                                .textCase(.uppercase)
                                .foregroundStyle(palette.accent)

                            if exercise.isCustom == true {
                                Text("CUSTOM")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(palette.accent.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .stroke(palette.accent.opacity(0.45), lineWidth: 1)
                                    )
                            }
                        }

                        Text(exercise.name)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(palette.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    LazyVGrid(columns: columns, spacing: 10) {
                        infoTile(title: "Target Muscle", value: exercise.primaryMuscle, icon: "figure.strengthtraining.traditional")
                        infoTile(title: "Category", value: exercise.category, icon: "tag.fill")
                        infoTile(title: "Equipment", value: resolvedEquipment, icon: "dumbbell.fill")
                        if let secondary = exercise.secondaryMuscles?.trimmingCharacters(in: .whitespacesAndNewlines), !secondary.isEmpty {
                            infoTile(title: "Secondary", value: secondary, icon: "list.bullet")
                        }
                    }

                    if let instructions = resolvedInstructions {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "text.alignleft")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                Text("Technique & Instructions")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(palette.foreground)
                            }

                            Text(instructions)
                                .font(.subheadline)
                                .foregroundStyle(palette.mutedForeground)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .gymloCard(cornerRadius: 12, padding: 14)
                    }

                    Button {
                        dismiss()
                    } label: {
                        Text("Close")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.foreground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Exercise Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundStyle(palette.accent)
                }
            }
        }
    }

    private func infoTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(palette.accent)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.mutedForeground)
            }

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .gymloCard(cornerRadius: 12, padding: 12)
    }
}
