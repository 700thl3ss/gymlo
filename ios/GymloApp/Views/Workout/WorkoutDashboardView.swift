import SwiftUI

struct WorkoutDashboardView: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.palette) private var palette

    @State private var isStartingEmpty: Bool = false
    @State private var startingRoutineId: String? = nil

    private var unitLabel: String {
        settingsStore.settings.weightUnit.rawValue
    }

    private var isStartingAny: Bool {
        isStartingEmpty || startingRoutineId != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Hero Card
                VStack(alignment: .leading, spacing: 14) {
                    // Badge
                    HStack(spacing: 7) {
                        GymloLogoView(size: 16, color: palette.accent)
                        Text("Ready to Lift")
                            .font(.caption.weight(.bold))
                            .textCase(.uppercase)
                            .tracking(0.6)
                            .foregroundStyle(palette.foreground)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )

                    Text("Log your workout. Beat your numbers.")
                        .font(.title2.weight(.black))
                        .foregroundStyle(palette.foreground)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("Track working sets in \(unitLabel), monitor per-side plate breakdowns, and lock in new personal records.")
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 10) {
                        Button {
                            guard !isStartingAny else { return }
                            isStartingEmpty = true
                            Task {
                                await appState.startWorkout()
                                isStartingEmpty = false
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isStartingEmpty {
                                    ProgressView()
                                        .tint(palette.accentForeground)
                                        .scaleEffect(0.85)
                                } else {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                Text(isStartingEmpty ? "Starting..." : "Quick Empty Workout")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(palette.accentForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(palette.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isStartingAny)

                        Button {
                            appState.activeTab = .routines
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.stack.3d.up")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                Text("Explore Routines")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.foreground)
                            }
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
                    }
                    .padding(.top, 2)
                }
                .gymloCard(cornerRadius: 16, padding: 18)

                // Quick Start from Routine
                if !appState.routines.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Quick Start from Routine")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(palette.foreground)

                            Spacer()

                            Button {
                                appState.activeTab = .routines
                            } label: {
                                Text("View All ›")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.accent)
                            }
                            .buttonStyle(.plain)
                        }

                        VStack(spacing: 10) {
                            ForEach(Array(appState.routines.prefix(3))) { routine in
                                routineQuickStartCard(routine)
                            }
                        }
                    }
                }

                // Embedded Cardio Section
                CardioSectionView(workoutSessionId: nil)

                // Bottom clearance for floating RestTimer and bottom tab bar
                Spacer()
                    .frame(height: 120)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .background(palette.background.ignoresSafeArea())
        .refreshable {
            await appState.refreshAllData()
        }
    }

    @ViewBuilder
    private func routineQuickStartCard(_ routine: RoutineItem) -> some View {
        let exerciseCount = routine.exercises?.count ?? 0
        let isStartingThis = startingRoutineId == routine.id

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(routine.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.foreground)
                        .lineLimit(2)

                    Text("\(exerciseCount) \(exerciseCount == 1 ? "exercise" : "exercises")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.mutedForeground)
                }

                Spacer(minLength: 8)

                Button {
                    guard !isStartingAny else { return }
                    startingRoutineId = routine.id
                    Task {
                        await appState.startWorkout(routineId: routine.id)
                        startingRoutineId = nil
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isStartingThis {
                            ProgressView()
                                .tint(palette.accentForeground)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 11, weight: .bold))
                        }
                        Text(isStartingThis ? "Starting..." : "Start Routine")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isStartingAny)
            }

            if let exercises = routine.exercises, !exercises.isEmpty {
                let previewNames = exercises
                    .sorted { $0.orderIndex < $1.orderIndex }
                    .compactMap { $0.exercise?.name }
                    .prefix(4)
                if !previewNames.isEmpty {
                    Text(previewNames.joined(separator: " • "))
                        .font(.caption)
                        .foregroundStyle(palette.mutedForeground)
                        .lineLimit(2)
                }
            }
        }
        .gymloCard(cornerRadius: 14, padding: 14)
    }
}
