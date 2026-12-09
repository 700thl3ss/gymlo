import SwiftUI
import UIKit
import UserNotifications

struct RestTimerView: View {
    @Environment(RestTimerManager.self) private var restTimer
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(\.palette) private var palette

    private var isAlertsAuthorized: Bool {
        restTimer.notificationStatus == .authorized
            || restTimer.notificationStatus == .provisional
            || restTimer.notificationStatus == .ephemeral
    }

    private var isWarningCountdown: Bool {
        !restTimer.isCompleted && restTimer.secondsRemaining <= 10 && restTimer.secondsRemaining > 0
    }

    private var readoutColor: Color {
        if restTimer.isCompleted {
            return palette.emerald
        }
        if isWarningCountdown {
            return palette.amber
        }
        return palette.foreground
    }

    private var statusText: String {
        if restTimer.isCompleted {
            return "Rest Over! Ready for Next Set!"
        }
        return restTimer.isRunning ? "Ticking down..." : "Paused"
    }

    private var statusColor: Color {
        restTimer.isCompleted ? palette.emerald : palette.mutedForeground
    }

    private var progressFillColor: Color {
        if restTimer.isCompleted {
            return palette.emerald
        }
        if isWarningCountdown {
            return palette.amber
        }
        return palette.accent
    }

    var body: some View {
        if restTimer.isVisible {
            Group {
                if restTimer.isMinimized {
                    minimizedPill
                } else {
                    expandedCard
                }
            }
            .task {
                await restTimer.refreshNotificationPermission()
            }
        }
    }

    // MARK: - Minimized Pill

    private var minimizedPill: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                restTimer.isMinimized = false
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.accent)

                Text(GymloHelpers.formatTime(restTimer.secondsRemaining))
                    .font(.system(size: 15, weight: .black, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(readoutColor)

                if restTimer.isCompleted {
                    Circle()
                        .fill(palette.emerald)
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(palette.card)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(palette.accent, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Expand rest timer, \(GymloHelpers.formatTime(restTimer.secondsRemaining)) remaining")
    }

    // MARK: - Expanded Floating Card

    private var expandedCard: some View {
        let preset1 = settingsStore.settings.restPreset1
        let preset2 = settingsStore.settings.restPreset2

        return VStack(spacing: 14) {
            // Header
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text("Rest Timer")
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(palette.foreground)
                }

                Spacer()

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        restTimer.isMinimized = true
                    }
                } label: {
                    Image(systemName: "minus")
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
                .accessibilityLabel("Minimize Rest Timer")

                Button {
                    restTimer.close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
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
                .accessibilityLabel("Close Rest Timer")
            }

            // Readout
            VStack(spacing: 4) {
                Text(GymloHelpers.formatTime(restTimer.secondsRemaining))
                    .font(.system(size: 46, weight: .black, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(readoutColor)
                    .contentTransition(.numericText())

                Text(statusText)
                    .font(.system(size: 12, weight: restTimer.isCompleted ? .bold : .semibold))
                    .foregroundStyle(statusColor)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 2)

            // Progress Bar
            GeometryReader { geo in
                let fraction = restTimer.isCompleted ? 1.0 : restTimer.progress
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(palette.secondary)
                        .frame(height: 6)

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(progressFillColor)
                        .frame(width: max(0, geo.size.width * CGFloat(fraction)), height: 6)
                        .animation(.linear(duration: 0.25), value: fraction)
                }
            }
            .frame(height: 6)

            // Primary Controls
            HStack(spacing: 8) {
                Button {
                    restTimer.togglePause()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: restTimer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(restTimer.isRunning ? "Pause" : "Resume")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    restTimer.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.foreground)
                        .frame(width: 44, height: 38)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset Rest Timer")

                Button {
                    restTimer.addSeconds(30)
                } label: {
                    Text("+30s")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.foreground)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }

            // 2-Column Quick Presets
            HStack(spacing: 8) {
                presetButton(
                    title: "Preset 1: \(GymloHelpers.formatPresetDuration(preset1))",
                    seconds: preset1
                )
                presetButton(
                    title: "Preset 2: \(GymloHelpers.formatPresetDuration(preset2))",
                    seconds: preset2
                )
            }

            // Bottom Alerts Status
            HStack {
                if isAlertsAuthorized {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Alerts on")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(palette.emerald)
                } else {
                    Button {
                        Task {
                            let granted = await restTimer.requestNotificationPermission()
                            if !granted, restTimer.notificationStatus == .denied,
                               let url = URL(string: UIApplication.openSettingsURLString) {
                                _ = await UIApplication.shared.open(url)
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bell.badge")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Enable alerts")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(palette.accent, lineWidth: 1.5)
        )
    }

    private func presetButton(title: String, seconds: Int) -> some View {
        let isSelected = restTimer.activePresetDuration == seconds
        return Button {
            restTimer.selectPreset(seconds)
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(isSelected ? palette.accent : palette.mutedForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 8)
                .background(palette.background)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isSelected ? palette.accent : palette.border, lineWidth: isSelected ? 1.5 : 1)
                )
        }
        .buttonStyle(.plain)
    }
}
