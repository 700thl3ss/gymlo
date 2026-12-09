import SwiftUI

struct HistoryAndStatsView: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.palette) private var palette

    private enum HistoryDisplayMode: String, CaseIterable {
        case calendar = "Calendar"
        case list = "List"
    }

    @State private var displayMode: HistoryDisplayMode = .calendar
    @State private var isCustomizingPRs: Bool = false

    private let kpiColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    private let prColumns = [
        GridItem(.adaptive(minimum: 290), spacing: 10),
    ]

    private var unit: String {
        settingsStore.settings.weightUnit.rawValue
    }

    private var sortedRecords: [ExerciseRecordGroup] {
        appState.records.sorted {
            $0.exerciseName.localizedCaseInsensitiveCompare($1.exerciseName) == .orderedAscending
        }
    }

    private var visibleRecordCount: Int {
        appState.records.filter { !settingsStore.hiddenPRExercises.contains($0.exerciseName) }.count
    }

    private var displayedRecords: [ExerciseRecordGroup] {
        if isCustomizingPRs {
            return sortedRecords
        }
        return sortedRecords.filter { !settingsStore.hiddenPRExercises.contains($0.exerciseName) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !appState.isAuthenticated {
                    loggedOutBanner
                }

                kpiGridSection

                if !appState.records.isEmpty {
                    personalRecordsSection
                }

                workoutHistorySection
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 100)
        }
        .background(palette.background)
        .refreshable {
            await appState.refreshHistoryAndCardio()
        }
    }

    // MARK: - Logged Out Banner

    private var loggedOutBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(palette.accent)

            VStack(alignment: .leading, spacing: 2) {
                Text("Log in to view your workouts & PR calendar")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.foreground)
            }

            Spacer(minLength: 8)

            Button {
                appState.showAuthModal = true
            } label: {
                Text("Log In / Sign Up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .gymloCard(cornerRadius: 14, padding: 14, borderColor: palette.accent.opacity(0.6))
    }

    // MARK: - 4 KPI Cards (2x2)

    private var kpiGridSection: some View {
        LazyVGrid(columns: kpiColumns, spacing: 10) {
            kpiCard(
                title: "Workouts",
                icon: "figure.strengthtraining.traditional",
                iconColor: palette.accent,
                value: "\(appState.stats.totalWorkouts)",
                unitSuffix: nil,
                subtitle: "Logged sessions"
            )

            kpiCard(
                title: "Lifetime Vol",
                icon: "chart.line.uptrend.xyaxis",
                iconColor: palette.emerald,
                value: GymloHelpers.formatCompactVolume(appState.stats.totalLifetimeVolume),
                unitSuffix: unit,
                subtitle: "Total weight moved"
            )

            kpiCard(
                title: "Sets Finished",
                icon: "dumbbell.fill",
                iconColor: palette.sky,
                value: "\(appState.stats.totalCompletedSets)",
                unitSuffix: nil,
                subtitle: "Completed sets"
            )

            kpiCard(
                title: "Gym Time",
                icon: "clock.fill",
                iconColor: palette.purple,
                value: String(format: "%.1f", appState.stats.totalHours),
                unitSuffix: "hrs",
                subtitle: "Total active time"
            )
        }
    }

    private func kpiCard(
        title: String,
        icon: String,
        iconColor: Color,
        value: String,
        unitSuffix: String?,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconColor)

                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.mutedForeground)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(palette.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if let unitSuffix {
                    Text(unitSuffix)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.mutedForeground)
                }
            }

            Text(subtitle)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.mutedForeground)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .gymloCard(cornerRadius: 14, padding: 14)
    }

    // MARK: - Personal Records Showcase (Global MAX_WEIGHT)

    private var personalRecordsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.amber)

                    Text("Personal Records (PRs)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.foreground)

                    Text("(\(visibleRecordCount)/\(appState.records.count))")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)
                }

                Spacer(minLength: 6)

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isCustomizingPRs.toggle()
                    }
                } label: {
                    Text(isCustomizingPRs ? "Done Editing" : "Customize")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isCustomizingPRs ? palette.accentForeground : palette.foreground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(isCustomizingPRs ? palette.accent : palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isCustomizingPRs ? palette.accent : palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }

            if isCustomizingPRs {
                HStack(spacing: 10) {
                    Text("Tap the eye icon on any card to hide or show it in your PR showcase.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        settingsStore.showAllPRs()
                    } label: {
                        Text("Show All")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.foreground)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(palette.card)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.accent.opacity(0.5), lineWidth: 1)
                )
            }

            if displayedRecords.isEmpty {
                HStack(spacing: 10) {
                    Text("All PRs are currently hidden.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)

                    Spacer()

                    Button {
                        settingsStore.showAllPRs()
                    } label: {
                        Text("Show All")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(palette.accent)
                    }
                    .buttonStyle(.plain)
                }
                .gymloCard(cornerRadius: 12, padding: 14)
            } else {
                LazyVGrid(columns: prColumns, spacing: 10) {
                    ForEach(displayedRecords) { record in
                        prCardView(record)
                    }
                }
            }
        }
    }

    private func prCardView(_ rec: ExerciseRecordGroup) -> some View {
        let isHidden = settingsStore.hiddenPRExercises.contains(rec.exerciseName)
        let repsWord = rec.repsAtMaxWeight == 1 ? "rep" : "reps"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(rec.exerciseName)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(palette.foreground)
                        .lineLimit(2)

                    Text(rec.primaryMuscle)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(palette.secondary)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(palette.border, lineWidth: 0.75)
                        )
                }

                Spacer(minLength: 6)

                if isCustomizingPRs {
                    Button {
                        settingsStore.toggleHiddenPR(rec.exerciseName)
                    } label: {
                        Image(systemName: isHidden ? "eye.slash.fill" : "eye.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isHidden ? palette.mutedForeground : palette.accent)
                            .frame(width: 32, height: 32)
                            .background(palette.secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isHidden ? "Show \(rec.exerciseName) PR" : "Hide \(rec.exerciseName) PR")
                }
            }

            Divider()
                .overlay(palette.border)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PR (Highest Weight)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)

                    Text("\(GymloHelpers.formatWeight(rec.maxWeight)) \(unit) (\(rec.repsAtMaxWeight) \(repsWord))")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(palette.amber)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Est 1RM")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)

                    Text("\(GymloHelpers.formatWeight(rec.est1RM)) \(unit)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.foreground)
                        .lineLimit(1)
                }
            }
        }
        .gymloCard(cornerRadius: 14, padding: 14)
        .opacity(isCustomizingPRs && isHidden ? 0.4 : 1.0)
    }

    // MARK: - Workout History Log (Calendar | List)

    private var workoutHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text("Workout History Log")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.foreground)

                Spacer()

                HStack(spacing: 3) {
                    ForEach(HistoryDisplayMode.allCases, id: \.self) { mode in
                        let isSelected = displayMode == mode
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                displayMode = mode
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: mode == .calendar ? "calendar" : "list.bullet")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(mode.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedForeground)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(isSelected ? palette.accent : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(palette.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            }

            if displayMode == .calendar {
                WorkoutCalendarView()
            } else {
                workoutListSection
            }
        }
    }

    private var workoutListSection: some View {
        Group {
            if appState.workouts.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "dumbbell")
                        .font(.system(size: 24))
                        .foregroundStyle(palette.mutedForeground)
                    Text("No completed workouts yet")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                    Text("Finish a session to see it logged here.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.mutedForeground)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .gymloCard(cornerRadius: 14, padding: 16)
            } else {
                VStack(spacing: 10) {
                    ForEach(appState.workouts) { workout in
                        PastWorkoutCardView(workout: workout, showDateBadge: true)
                    }
                }
            }
        }
    }
}
