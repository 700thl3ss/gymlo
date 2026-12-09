import Foundation
import Observation

struct AppSettings: Codable, Equatable {
    var theme: AppTheme
    var restPreset1: Int
    var restPreset2: Int
    var weightUnit: WeightUnit

    static let `default` = AppSettings(
        theme: .marlo,
        restPreset1: 90,
        restPreset2: 180,
        weightUnit: .lbs
    )
}

@MainActor
@Observable
final class SettingsStore {
    private static let settingsKey = "gymlo_settings_v1"
    private static let hiddenPRsKey = "gymlo_hidden_prs_v1"

    var settings: AppSettings {
        didSet { persistSettings() }
    }

    var hiddenPRExercises: Set<String> {
        didSet { persistHiddenPRs() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = AppSettings(
                theme: decoded.theme,
                restPreset1: max(10, min(600, decoded.restPreset1)),
                restPreset2: max(10, min(600, decoded.restPreset2)),
                weightUnit: decoded.weightUnit
            )
        } else {
            self.settings = .default
        }

        if let hidden = UserDefaults.standard.stringArray(forKey: Self.hiddenPRsKey) {
            self.hiddenPRExercises = Set(hidden)
        } else {
            self.hiddenPRExercises = []
        }
    }

    func update(theme: AppTheme? = nil, restPreset1: Int? = nil, restPreset2: Int? = nil, weightUnit: WeightUnit? = nil) {
        var next = settings
        if let theme { next.theme = theme }
        if let restPreset1 { next.restPreset1 = max(10, min(600, restPreset1)) }
        if let restPreset2 { next.restPreset2 = max(10, min(600, restPreset2)) }
        if let weightUnit { next.weightUnit = weightUnit }
        settings = next
    }

    func toggleHiddenPR(_ exerciseName: String) {
        if hiddenPRExercises.contains(exerciseName) {
            hiddenPRExercises.remove(exerciseName)
        } else {
            hiddenPRExercises.insert(exerciseName)
        }
    }

    func showAllPRs() {
        hiddenPRExercises.removeAll()
    }

    private func persistSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    private func persistHiddenPRs() {
        UserDefaults.standard.set(Array(hiddenPRExercises), forKey: Self.hiddenPRsKey)
    }
}
