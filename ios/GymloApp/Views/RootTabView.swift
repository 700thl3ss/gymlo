import SwiftUI

struct RootTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(RestTimerManager.self) private var restTimer
    @Environment(CardioTimerManager.self) private var cardioTimer
    @Environment(\.palette) private var palette

    var body: some View {
        @Bindable var appState = appState

        VStack(spacing: 0) {
            topHeaderBar

            if let active = appState.activeWorkout, appState.activeTab != .workout {
                activeWorkoutBanner(active)
            }

            if let errorMessage = appState.bannerError, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            ZStack(alignment: .bottomTrailing) {
                mainContentArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if restTimer.isVisible {
                    RestTimerView()
                        .padding(.trailing, 14)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            bottomTabBar
        }
        .background(palette.background.ignoresSafeArea())
        .sheet(isPresented: $appState.showSettingsModal) {
            SettingsSheet()
        }
        .sheet(isPresented: $appState.showAuthModal) {
            AuthSheet()
        }
        .sheet(isPresented: $appState.showImportModal, onDismiss: {
            appState.pendingImportShareCode = ""
        }) {
            ImportRoutineSheet(initialCode: appState.pendingImportShareCode)
        }
        .sheet(item: $appState.completionSummary) { summary in
            WorkoutCompletionSheet(summary: summary)
        }
    }

    // MARK: - Top Header Bar

    private var topHeaderBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    appState.activeTab = .workout
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(palette.accent)
                                .frame(width: 38, height: 38)

                            GymloLogoView(size: 20, color: palette.accentForeground)
                        }

                        Text("GYMLO")
                            .font(.system(size: 19, weight: .black))
                            .tracking(1.6)
                            .foregroundStyle(palette.foreground)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Gymlo Home")

                Spacer(minLength: 8)

                Button {
                    appState.showSettingsModal = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.foreground)
                        .frame(width: 36, height: 36)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")

                Button {
                    appState.showAuthModal = true
                } label: {
                    HStack(spacing: 7) {
                        if let user = appState.currentUser {
                            Text(user.initial)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(palette.accentForeground)
                                .frame(width: 24, height: 24)
                                .background(palette.accent)
                                .clipShape(Circle())

                            Text(user.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.foreground)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: 104, alignment: .leading)
                        } else {
                            Image(systemName: "person.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.accent)

                            Text("Sign In")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.foreground)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(palette.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(appState.currentUser != nil ? "Account" : "Sign In")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)
        }
        .background(palette.card.ignoresSafeArea(edges: .top))
    }

    // MARK: - Persistent Active Workout Banner

    private func activeWorkoutBanner(_ workout: WorkoutSessionItem) -> some View {
        Button {
            appState.activeTab = .workout
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(palette.accentForeground)
                    .frame(width: 7, height: 7)

                Text("SESSION IN PROGRESS: \(workout.name)")
                    .font(.system(size: 11.5, weight: .bold))
                    .tracking(0.4)
                    .foregroundStyle(palette.accentForeground)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                Text("Resume →")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.accentForeground.opacity(0.18))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(palette.accent)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Dismissible Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.destructive)

            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                appState.bannerError = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.mutedForeground)
                    .frame(width: 24, height: 24)
                    .background(palette.secondary)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss error")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.destructive.opacity(0.14))
        .overlay(
            Rectangle()
                .fill(palette.destructive.opacity(0.5))
                .frame(height: 1),
            alignment: .bottom
        )
    }

    // MARK: - Main Content Area

    @ViewBuilder
    private var mainContentArea: some View {
        if appState.isLoadingInitial
            && appState.activeWorkout == nil
            && appState.workouts.isEmpty
            && appState.routines.isEmpty
            && appState.exercises.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                    .tint(palette.accent)
                    .controlSize(.regular)

                Text("Loading Gymlo...")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(palette.mutedForeground)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.background)
        } else {
            switch appState.activeTab {
            case .workout:
                if let active = appState.activeWorkout {
                    ActiveWorkoutView(workout: active)
                        .id(active.id)
                } else {
                    WorkoutDashboardView()
                }
            case .routines:
                RoutineManagerView()
            case .exercises:
                ExerciseLibraryView()
            case .history:
                HistoryAndStatsView()
            }
        }
    }

    // MARK: - Bottom 4-Tab Bar

    private var bottomTabBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            HStack(spacing: 0) {
                ForEach(GymloTab.allCases) { tab in
                    let isSelected = appState.activeTab == tab
                    let showActiveWorkoutDot = (tab == .workout && appState.activeWorkout != nil)

                    Button {
                        appState.activeTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Rectangle()
                                .fill(isSelected ? palette.accent : Color.clear)
                                .frame(width: 34, height: 2.5)
                                .clipShape(Capsule())

                            ZStack(alignment: .topTrailing) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 18, weight: isSelected ? .bold : .medium))
                                    .foregroundStyle(isSelected ? palette.accent : palette.mutedForeground)
                                    .frame(width: 28, height: 22)

                                if showActiveWorkoutDot {
                                    Circle()
                                        .fill(palette.accent)
                                        .frame(width: 7, height: 7)
                                        .overlay(
                                            Circle()
                                                .stroke(palette.card, lineWidth: 1.5)
                                        )
                                        .offset(x: 3, y: -1)
                                }
                            }

                            Text(tab.label)
                                .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? palette.accent : palette.mutedForeground)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.fullTitle)
                }
            }
        }
        .background(palette.card.ignoresSafeArea(edges: .bottom))
    }
}
