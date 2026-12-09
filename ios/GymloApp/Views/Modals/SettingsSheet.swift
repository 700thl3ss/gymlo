import SwiftUI
import UIKit
import UserNotifications

struct SettingsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(RestTimerManager.self) private var restTimer
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    @State private var preset1Seconds: Int = 90
    @State private var preset2Seconds: Int = 180
    @State private var preset1Text: String = "90"
    @State private var preset2Text: String = "180"

    var body: some View {
        NavigationStack {
            ZStack {
                palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        accountCard
                        appearanceSection
                        restPresetsSection
                        unitsSection
                        alertsSection
                        saveButton
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Settings & Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accent)
                }
            }
        }
        .onAppear {
            preset1Seconds = settingsStore.settings.restPreset1
            preset2Seconds = settingsStore.settings.restPreset2
            preset1Text = "\(preset1Seconds)"
            preset2Text = "\(preset2Seconds)"
        }
        .task {
            await restTimer.refreshNotificationPermission()
        }
    }

    // MARK: - Account Profile Card

    private var accountCard: some View {
        let user = appState.currentUser
        let initial = user?.initial ?? "G"
        let displayName = user?.name ?? "Guest Athlete"
        let displayEmail = user?.email ?? "No account linked yet"

        return HStack(spacing: 12) {
            Text(initial)
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(palette.accentForeground)
                .frame(width: 44, height: 44)
                .background(palette.accent)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(displayName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(palette.foreground)
                    .lineLimit(1)

                Text(displayEmail)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.mutedForeground)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                Task { @MainActor in
                    dismiss()
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    appState.showAuthModal = true
                }
            } label: {
                Text(user != nil ? "Manage" : "Sign In / Register")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .gymloCard(cornerRadius: 14, padding: 14)
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Appearance", icon: "paintbrush.fill")

            VStack(spacing: 8) {
                ForEach(AppTheme.allCases) { theme in
                    let isSelected = settingsStore.settings.theme == theme
                    Button {
                        settingsStore.update(theme: theme)
                    } label: {
                        HStack(spacing: 12) {
                            themeSwatch(for: theme)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(theme.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(palette.foreground)
                                Text(theme.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.mutedForeground)
                                    .lineLimit(2)
                            }

                            Spacer(minLength: 6)

                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(isSelected ? palette.accent : palette.border)
                        }
                        .padding(12)
                        .background(palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? palette.accent : palette.border, lineWidth: isSelected ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func themeSwatch(for theme: AppTheme) -> some View {
        let preview: (bg: Color, card: Color, accent: Color)
        switch theme {
        case .marlo:
            preview = (ThemePalette.marlo.background, ThemePalette.marlo.card, ThemePalette.marlo.accent)
        case .dark:
            preview = (ThemePalette.dark.background, ThemePalette.dark.card, ThemePalette.dark.accent)
        case .light:
            preview = (ThemePalette.light.background, ThemePalette.light.card, ThemePalette.light.accent)
        case .system:
            preview = (ThemePalette.dark.background, ThemePalette.light.background, ThemePalette.dark.accent)
        }

        return HStack(spacing: 0) {
            preview.bg
            preview.card
            preview.accent
        }
        .frame(width: 42, height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    // MARK: - Rest Timer Presets

    private var restPresetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Rest Timer Presets", icon: "timer")

            VStack(spacing: 12) {
                presetRow(
                    title: "Preset 1",
                    seconds: $preset1Seconds,
                    text: $preset1Text
                )

                Rectangle()
                    .fill(palette.border)
                    .frame(height: 1)

                presetRow(
                    title: "Preset 2",
                    seconds: $preset2Seconds,
                    text: $preset2Text
                )
            }
            .gymloCard(cornerRadius: 14, padding: 14)
        }
    }

    private func presetRow(title: String, seconds: Binding<Int>, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.foreground)

                Spacer()

                Text(GymloHelpers.formatPresetDuration(seconds.wrappedValue))
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
            }

            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    TextField("90", text: text)
                        .keyboardType(.numberPad)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.foreground)
                        .frame(width: 64)
                        .onChange(of: text.wrappedValue) { _, newValue in
                            let filtered = newValue.filter { $0.isNumber }
                            if filtered != newValue {
                                text.wrappedValue = filtered
                            }
                            if let parsed = Int(filtered) {
                                seconds.wrappedValue = max(10, min(600, parsed))
                            }
                        }

                    Text("sec")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.mutedForeground)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(palette.background)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )

                Spacer()

                Stepper(
                    "",
                    value: Binding(
                        get: { seconds.wrappedValue },
                        set: { next in
                            let clamped = max(10, min(600, next))
                            seconds.wrappedValue = clamped
                            text.wrappedValue = "\(clamped)"
                        }
                    ),
                    in: 10...600,
                    step: 5
                )
                .labelsHidden()
            }
        }
    }

    // MARK: - Measurement Units

    private var unitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Measurement Units", icon: "scalemass.fill")

            HStack(spacing: 10) {
                ForEach(WeightUnit.allCases) { unit in
                    let isSelected = settingsStore.settings.weightUnit == unit
                    Button {
                        settingsStore.update(weightUnit: unit)
                    } label: {
                        HStack(spacing: 6) {
                            Text(unit.displayName)
                                .font(.system(size: 13, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Spacer(minLength: 2)
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .black))
                            }
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.foreground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(isSelected ? palette.accent : palette.card)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? palette.accent : palette.border, lineWidth: isSelected ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Rest Timer Alerts

    private var alertsSection: some View {
        let status = restTimer.notificationStatus
        let isEnabled = status == .authorized || status == .provisional || status == .ephemeral

        return VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Rest Timer Alerts", icon: "bell.badge.fill")

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: isEnabled ? "checkmark.circle.fill" : "bell.slash.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(isEnabled ? palette.emerald : palette.amber)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(notificationStatusTitle(status))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.foreground)
                        Text(notificationStatusSubtitle(status))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.mutedForeground)
                    }

                    Spacer(minLength: 6)

                    if status == .notDetermined {
                        Button {
                            Task {
                                _ = await restTimer.requestNotificationPermission()
                            }
                        } label: {
                            Text("Enable")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(palette.accentForeground)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(palette.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Text("iOS Settings")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(palette.foreground)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(palette.secondary)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(palette.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // LiveContainer tip
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.accent)
                        .padding(.top, 1)

                    Text("In LiveContainer: long-press Gymlo → Settings → enable Fix Local Notification.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.mutedForeground)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.secondary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            }
            .gymloCard(cornerRadius: 14, padding: 14)
        }
    }

    private func notificationStatusTitle(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "Notifications Allowed"
        case .provisional: return "Provisional Alerts On"
        case .ephemeral: return "Temporary Alerts On"
        case .denied: return "Notifications Denied"
        case .notDetermined: return "Notifications Not Enabled"
        @unknown default: return "Notifications Unknown"
        }
    }

    private func notificationStatusSubtitle(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return "You'll get notified when your rest timer finishes."
        case .denied:
            return "Re-enable alerts in iOS Settings to hear rest reminders."
        case .notDetermined:
            return "Allow notifications so rest timers alert you in the background."
        @unknown default:
            return "Manage notification preferences in iOS Settings."
        }
    }

    // MARK: - Save Button

    private var saveButton: some View {
        Button {
            let clamped1 = max(10, min(600, Int(preset1Text) ?? preset1Seconds))
            let clamped2 = max(10, min(600, Int(preset2Text) ?? preset2Seconds))
            settingsStore.update(restPreset1: clamped1, restPreset2: clamped2)
            dismiss()
        } label: {
            Text("Save Settings")
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(palette.accentForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(palette.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(palette.accent)
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(palette.mutedForeground)
        }
    }
}
