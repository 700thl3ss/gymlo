import SwiftUI

struct CardioSectionView: View {
    var workoutSessionId: String? = nil

    @Environment(AppState.self) private var appState
    @Environment(CardioTimerManager.self) private var cardioTimer
    @Environment(\.palette) private var palette

    @State private var showHistory: Bool = false
    @State private var localError: String? = nil
    @State private var confirmDeleteId: String? = nil
    @State private var deleteResetTask: Task<Void, Never>? = nil
    @State private var deletingId: String? = nil

    private let activityColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            if let err = localError ?? cardioTimer.errorMessage, !err.isEmpty {
                errorBanner(err)
            }

            activitySelector
            timerAndInputsSection

            if showHistory && !appState.cardioSessions.isEmpty {
                historySection
            }
        }
        .gymloCard(cornerRadius: 16, padding: 16)
        .onDisappear {
            deleteResetTask?.cancel()
        }
    }

    // MARK: - Subviews

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "flame.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(palette.accent)
                .frame(width: 36, height: 36)
                .background(palette.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text("Cardio Session")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(palette.foreground)
                Text("Track walk, run, jog, cycle, or swim with live timer or manual entry.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.mutedForeground)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            if !appState.cardioSessions.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showHistory.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(showHistory ? "Hide History" : "History (\(appState.cardioSessions.count))")
                            .font(.system(size: 12, weight: .bold))
                        Image(systemName: showHistory ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(palette.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(palette.destructive)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(palette.destructive.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(palette.destructive.opacity(0.35), lineWidth: 1)
            )
    }

    private var activitySelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ACTIVITY TYPE")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(palette.mutedForeground)

            LazyVGrid(columns: activityColumns, spacing: 6) {
                ForEach(CardioActivity.allCases) { act in
                    let isSelected = cardioTimer.activity == act
                    Button {
                        cardioTimer.activity = act
                    } label: {
                        VStack(spacing: 4) {
                            Text(act.emoji)
                                .font(.system(size: 18))
                            Text(act.label)
                                .font(.system(size: 11, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isSelected ? palette.accent : palette.background)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isSelected ? palette.accent : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var timerAndInputsSection: some View {
        @Bindable var timer = cardioTimer

        return VStack(alignment: .leading, spacing: 14) {
            // Stopwatch Readout & Buttons
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CARDIO TIMER")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.mutedForeground)

                    Text(GymloHelpers.formatTime(timer.elapsedSeconds))
                        .font(.system(size: 34, weight: .black, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.foreground)
                        .contentTransition(.numericText())
                }

                HStack(spacing: 8) {
                    // Start / Pause / Resume
                    Button {
                        handleToggleStartPause()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text(
                                timer.isRunning
                                    ? "Pause Timer"
                                    : (timer.elapsedSeconds > 0 ? "Resume Timer" : "Start Timer")
                            )
                            .font(.system(size: 12, weight: .bold))
                            .lineLimit(1)
                        }
                        .foregroundStyle(timer.isRunning ? Color.white : palette.accentForeground)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(timer.isRunning ? palette.amber : palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if timer.elapsedSeconds > 0 || timer.activeSessionId != nil {
                        Button {
                            handleFinishLive()
                        } label: {
                            HStack(spacing: 5) {
                                if timer.isSaving {
                                    ProgressView()
                                        .tint(.white)
                                        .scaleEffect(0.75)
                                } else {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .black))
                                }
                                Text("Finish & Save")
                                    .font(.system(size: 12, weight: .bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(palette.emerald)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .opacity(timer.isSaving ? 0.6 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .disabled(timer.isSaving)

                        Button {
                            Task {
                                localError = nil
                                await cardioTimer.resetLive()
                            }
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(palette.mutedForeground)
                                .frame(width: 38, height: 38)
                                .background(palette.card)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reset Cardio Timer")
                    }
                }
            }

            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            // Distance & Time Row
            HStack(alignment: .top, spacing: 10) {
                // Distance
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("DISTANCE")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(palette.mutedForeground)
                        Spacer()
                        Button {
                            timer.distanceUnit = timer.distanceUnit == "miles" ? "km" : "miles"
                        } label: {
                            Text("(\(timer.distanceUnit))")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.accent)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 6) {
                        TextField("0.00", text: $timer.distanceText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.foreground)

                        Text(timer.distanceUnit.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.mutedForeground)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(palette.card)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                }

                // Time
                VStack(alignment: .leading, spacing: 6) {
                    Text(timer.elapsedSeconds > 0 ? "TIME (FROM TIMER)" : "TIME (MINUTES)")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(palette.mutedForeground)
                        .lineLimit(1)

                    if timer.elapsedSeconds > 0 {
                        let roundedMins = Int((Double(timer.elapsedSeconds) / 60.0).rounded())
                        Text("\(roundedMins) min (\(GymloHelpers.formatTime(timer.elapsedSeconds)))")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background(palette.card)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    } else {
                        TextField("e.g. 20", text: $timer.manualMinutesText)
                            .keyboardType(.numberPad)
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.foreground)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .background(palette.card)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                    }
                }
            }

            // 4-Button Intensity Selector
            VStack(alignment: .leading, spacing: 6) {
                Text("INTENSITY")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(palette.mutedForeground)

                HStack(spacing: 6) {
                    ForEach(CardioIntensity.allCases) { level in
                        let isSelected = timer.intensity == level
                        Button {
                            timer.intensity = level
                        } label: {
                            Text(level.rawValue)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(isSelected ? palette.accentForeground : palette.mutedForeground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(isSelected ? palette.accent : palette.card)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(isSelected ? palette.accent : palette.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Notes Field
            TextField("Notes (e.g. incline 4%, treadmill, outdoor park)...", text: $timer.notes)
                .font(.system(size: 13))
                .foregroundStyle(palette.foreground)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.card)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )

            // Manual Log Button (when timer is idle at 0 and no live session active)
            if !timer.isRunning && timer.elapsedSeconds == 0 && timer.activeSessionId == nil {
                HStack {
                    Spacer()
                    Button {
                        handleLogManual()
                    } label: {
                        HStack(spacing: 6) {
                            if timer.isSaving {
                                ProgressView()
                                    .tint(palette.foreground)
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 12, weight: .black))
                            }
                            Text("Log Completed Cardio")
                                .font(.system(size: 12, weight: .bold))
                        }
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
                    .disabled(timer.isSaving)
                }
            }
        }
        .padding(14)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)

            Text("RECENT CARDIO SESSIONS")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(palette.mutedForeground)
                .padding(.top, 2)

            VStack(spacing: 8) {
                ForEach(appState.cardioSessions) { session in
                    historyRow(session)
                }
            }
        }
    }

    // MARK: - History Row

    private func historyRow(_ session: CardioSessionItem) -> some View {
        let isConfirming = confirmDeleteId == session.id
        let isDeleting = deletingId == session.id

        return HStack(alignment: .center, spacing: 10) {
            Text(session.resolvedActivity.emoji)
                .font(.system(size: 20))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.resolvedActivity.label)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.foreground)

                    Text(session.intensity.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }

                Text(metricsSummary(for: session))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.mutedForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                if let notes = session.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                    Text("\"\(notes)\"")
                        .font(.system(size: 11))
                        .italic()
                        .foregroundStyle(palette.mutedForeground)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            Button {
                handleDeleteTap(session.id)
            } label: {
                if isDeleting {
                    ProgressView()
                        .tint(palette.destructive)
                        .scaleEffect(0.75)
                        .frame(width: 30, height: 28)
                } else if isConfirming {
                    Text("Confirm?")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.destructive)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(palette.destructive.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(palette.destructive.opacity(0.4), lineWidth: 1)
                        )
                } else {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.mutedForeground)
                        .frame(width: 30, height: 28)
                }
            }
            .buttonStyle(.plain)
            .disabled(isDeleting)
            .accessibilityLabel(isConfirming ? "Confirm delete cardio session" : "Delete cardio session")
        }
        .padding(11)
        .background(palette.background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private func metricsSummary(for session: CardioSessionItem) -> String {
        var parts: [String] = []
        if session.distance > 0 {
            parts.append("\(GymloHelpers.formatWeight(session.distance)) \(session.distanceUnit)")
        }
        if session.durationMinutes > 0 {
            if session.durationSeconds > 0 {
                parts.append("\(session.durationMinutes) min (\(GymloHelpers.formatTime(session.durationSeconds)))")
            } else {
                parts.append("\(session.durationMinutes) min")
            }
        } else if session.durationSeconds > 0 {
            parts.append(GymloHelpers.formatTime(session.durationSeconds))
        }
        parts.append(session.displayDate.formatted(date: .numeric, time: .omitted))
        return parts.joined(separator: " • ")
    }

    // MARK: - Actions

    private func handleToggleStartPause() {
        localError = nil
        guard appState.isAuthenticated else {
            appState.showAuthModal = true
            return
        }
        Task {
            let authorized = await cardioTimer.toggleStartPause(workoutSessionId: workoutSessionId)
            if !authorized {
                appState.showAuthModal = true
            }
        }
    }

    private func handleFinishLive() {
        localError = nil
        guard appState.isAuthenticated else {
            appState.showAuthModal = true
            return
        }
        Task {
            if await cardioTimer.finishLive() != nil {
                await appState.refreshHistoryAndCardio()
            }
        }
    }

    private func handleLogManual() {
        localError = nil
        guard appState.isAuthenticated else {
            appState.showAuthModal = true
            return
        }
        Task {
            let result = await cardioTimer.logManual(workoutSessionId: workoutSessionId)
            switch result {
            case .success:
                await appState.refreshHistoryAndCardio()
            case .failure(let error):
                if case .unauthorized = error {
                    appState.showAuthModal = true
                } else {
                    localError = error.localizedDescription
                }
            }
        }
    }

    private func handleDeleteTap(_ id: String) {
        if confirmDeleteId != id {
            confirmDeleteId = id
            deleteResetTask?.cancel()
            deleteResetTask = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled && confirmDeleteId == id {
                    confirmDeleteId = nil
                }
            }
            return
        }

        deleteResetTask?.cancel()
        confirmDeleteId = nil
        deletingId = id
        Task {
            defer { deletingId = nil }
            do {
                try await APIClient.shared.deleteCardio(id: id)
                await appState.refreshHistoryAndCardio()
            } catch {
                localError = error.localizedDescription
            }
        }
    }
}
