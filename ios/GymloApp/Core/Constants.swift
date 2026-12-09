import Foundation

enum GymloConstants {
    static let appBaseURL = "https://gymlo-three.vercel.app"

    // Forearms is strictly ordered between Triceps and Core.
    static let muscleGroups: [String] = [
        "All",
        "Chest",
        "Back",
        "Shoulders",
        "Quads",
        "Hamstrings",
        "Glutes",
        "Biceps",
        "Triceps",
        "Forearms",
        "Core",
        "Calves",
    ]

    static let selectableMuscleGroups: [String] = Array(muscleGroups.dropFirst())

    static let exerciseCategories: [String] = [
        "All",
        "Smith Machine",
        "Machine",
        "Barbell",
        "Dumbbell",
        "Cable",
        "Bodyweight",
    ]

    static let customExerciseCategories: [String] = [
        "Smith Machine",
        "Machine",
        "Barbell",
        "Dumbbell",
        "Cable",
        "Bodyweight",
        "Other",
    ]

    static let plateQuickAddersLbs: [Double] = [2.5, 5, 10, 25, 35, 45]
}

enum GymloHelpers {
    static func isBarbellExercise(_ exercise: ExerciseItem?) -> Bool {
        guard let exercise else { return false }
        let nameLower = exercise.name.lowercased()
        let equipLower = (exercise.equipment ?? "").lowercased()
        return exercise.category == "Barbell"
            || nameLower.contains("barbell")
            || (equipLower.contains("barbell") && !nameLower.contains("smith"))
    }

    static func isPlateLoadedExercise(_ exercise: ExerciseItem?) -> Bool {
        guard let exercise else { return false }
        if isBarbellExercise(exercise) { return true }
        let nameLower = exercise.name.lowercased()
        let equipLower = (exercise.equipment ?? "").lowercased()
        return exercise.category == "Smith Machine"
            || nameLower.contains("smith")
            || nameLower.contains("leg press")
            || nameLower.contains("hack squat")
            || nameLower.contains("calf raise")
            || equipLower.contains("smith")
            || equipLower.contains("leg press")
            || equipLower.contains("plate loaded")
    }

    static func formatPlateBreakdown(
        totalWeight: Double,
        isBarbell: Bool,
        unit: WeightUnit = .lbs
    ) -> String {
        guard totalWeight > 0 else { return "—" }

        let barWeight: Double = isBarbell ? (unit == .kg ? 20 : 45) : 0
        if isBarbell {
            if totalWeight < barWeight { return "Bar only" }
            if totalWeight == barWeight { return "Empty bar" }
        }

        let perSide = (totalWeight - barWeight) / 2.0
        guard perSide > 0 else { return "—" }

        let plates: [Double] = unit == .kg
            ? [25, 20, 15, 10, 5, 2.5, 1.25]
            : [45, 35, 25, 10, 5, 2.5]

        var remaining = perSide
        var parts: [String] = []

        for plate in plates {
            let count = Int(floor((remaining + 0.001) / plate))
            if count > 0 {
                let plateLabel = formatWeight(plate)
                if unit == .lbs && plate == 45 {
                    parts.append(count == 1 ? "1 plate" : "\(count) plates")
                } else if unit == .lbs {
                    parts.append(count == 1 ? "\(plateLabel)s" : "\(count)×\(plateLabel)s")
                } else {
                    parts.append(count == 1 ? plateLabel : "\(count)×\(plateLabel)")
                }
                remaining = ((remaining - Double(count) * plate) * 100.0).rounded() / 100.0
            }
        }

        if remaining >= 0.5 {
            parts.append("+\(formatWeight(remaining))")
        }

        if parts.isEmpty {
            return "\(formatWeight(perSide)) /side"
        }

        return parts.joined(separator: " + ")
    }

    static func formatTime(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }

    static func formatPresetDuration(_ seconds: Int) -> String {
        let mins = seconds / 60
        let secs = seconds % 60
        if mins == 0 { return "\(secs)s" }
        if secs == 0 { return "\(mins)m" }
        return "\(mins)m \(secs)s"
    }

    static func formatWeight(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let scaled = (value * 100).rounded()
        guard abs(scaled) < 1e15 else {
            return String(format: "%.0f", value)
        }
        let cents = Int(scaled)
        if cents % 100 == 0 {
            return String(cents / 100)
        }
        if cents % 10 == 0 {
            return String(format: "%.1f", scaled / 100.0)
        }
        return String(format: "%.2f", scaled / 100.0)
    }

    static func formatCompactVolume(_ value: Double) -> String {
        if value > 1000 {
            return String(format: "%.1fk", value / 1000.0)
        }
        return "\(Int(value.rounded()))"
    }

    static func calculateEst1RM(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return (weight * 10).rounded() / 10 }
        let raw: Double
        if reps < 37 {
            raw = weight * (36.0 / Double(37 - reps))
        } else {
            raw = weight * (1.0 + Double(reps) / 30.0)
        }
        return (raw * 10).rounded() / 10
    }

    static func toLocalDateString(_ date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2000
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    static func parseISODate(_ isoString: String?) -> Date? {
        guard let isoString, !isoString.isEmpty else { return nil }
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: isoString) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: isoString)
    }
}
