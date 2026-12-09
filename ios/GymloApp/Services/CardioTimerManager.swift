import Foundation
import Observation

@MainActor
@Observable
final class CardioTimerManager {
    private static let persistedKey = "gymlo_active_cardio_v1"

    private struct PersistedCardio: Codable {
        let sessionId: String?
        let activityType: String
        let intensity: String
        let distanceUnit: String
        let distanceText: String
        let notes: String
        let accumulatedSeconds: Int
        let startedTimestamp: TimeInterval?
        let isRunning: Bool
    }

    var activeSessionId: String?
    var activity: CardioActivity = .run
    var intensity: CardioIntensity = .moderate
    var distanceUnit: String = "miles"
    var distanceText: String = ""
    var manualMinutesText: String = ""
    var notes: String = ""

    var isRunning: Bool = false
    var elapsedSeconds: Int = 0
    var isSaving: Bool = false
    var errorMessage: String?

    private var accumulatedSeconds: Int = 0
    private var runStartedAt: Date?
    private var tickTimer: Timer?

    init() {
        restoreLocal()
    }

    func hydrateFromServer() async {
        do {
            if let live = try await APIClient.shared.fetchActiveCardio() {
                if activeSessionId == nil || activeSessionId == live.id {
                    activeSessionId = live.id
                    activity = live.resolvedActivity
                    intensity = CardioIntensity(rawValue: live.intensity) ?? .moderate
                    distanceUnit = live.distanceUnit == "km" ? "km" : "miles"
                    if live.distance > 0 {
                        distanceText = GymloHelpers.formatWeight(live.distance)
                    }
                    if let n = live.notes, !n.isEmpty {
                        notes = n
                    }
                    if !isRunning {
                        let started = GymloHelpers.parseISODate(live.startedAt) ?? Date()
                        let secs = max(live.durationSeconds, Int(Date().timeIntervalSince(started)))
                        accumulatedSeconds = max(0, secs)
                        elapsedSeconds = accumulatedSeconds
                        runStartedAt = Date()
                        isRunning = true
                        persistLocal()
                        startTicking()
                    }
                }
            }
        } catch {
            // Silent fallback to local state
        }
    }

    func toggleStartPause(workoutSessionId: String?) async -> Bool {
        errorMessage = nil
        if isRunning {
            syncWithWallClock()
            accumulatedSeconds = elapsedSeconds
            runStartedAt = nil
            isRunning = false
            stopTicking()
            persistLocal()
            return true
        } else {
            if activeSessionId == nil {
                let dist = Double(distanceText) ?? 0
                let payload = CreateCardioPayload(
                    activityType: activity.rawValue,
                    durationMinutes: 0,
                    durationSeconds: 0,
                    distance: max(0, dist),
                    distanceUnit: distanceUnit,
                    intensity: intensity.rawValue,
                    notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes,
                    workoutSessionId: workoutSessionId,
                    isLive: true
                )
                do {
                    let created = try await APIClient.shared.createCardio(payload)
                    activeSessionId = created.id
                } catch let err as APIError {
                    if case .unauthorized = err {
                        return false
                    }
                    errorMessage = err.localizedDescription
                    return true
                } catch {
                    errorMessage = error.localizedDescription
                    return true
                }
            }

            runStartedAt = Date()
            isRunning = true
            persistLocal()
            startTicking()
            return true
        }
    }

    func finishLive() async -> CardioSessionItem? {
        guard let sessionId = activeSessionId else { return nil }
        syncWithWallClock()
        let totalSecs = max(1, elapsedSeconds)
        let totalMins = Int((Double(totalSecs) / 60.0).rounded())
        let dist = max(0, Double(distanceText) ?? 0)
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let payload = UpdateCardioPayload(
            activityType: activity.rawValue,
            distance: dist,
            distanceUnit: distanceUnit,
            intensity: intensity.rawValue,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes,
            durationMinutes: totalMins,
            durationSeconds: totalSecs,
            finish: true
        )

        do {
            let finished = try await APIClient.shared.updateCardio(id: sessionId, payload: payload)
            clearState()
            return finished
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func resetLive() async {
        let idToDelete = activeSessionId
        clearState()
        if let idToDelete {
            try? await APIClient.shared.deleteCardio(id: idToDelete)
        }
    }

    func logManual(workoutSessionId: String?) async -> Result<CardioSessionItem, APIError> {
        let mins = Int(manualMinutesText) ?? 0
        let dist = Double(distanceText) ?? 0
        guard mins > 0 || dist > 0 else {
            return .failure(.serverError("Enter a duration or distance to log cardio."))
        }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let payload = CreateCardioPayload(
            activityType: activity.rawValue,
            durationMinutes: max(0, mins),
            durationSeconds: max(0, mins * 60),
            distance: max(0, dist),
            distanceUnit: distanceUnit,
            intensity: intensity.rawValue,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes,
            workoutSessionId: workoutSessionId,
            isLive: false
        )

        do {
            let created = try await APIClient.shared.createCardio(payload)
            distanceText = ""
            manualMinutesText = ""
            notes = ""
            return .success(created)
        } catch let err as APIError {
            errorMessage = err.localizedDescription
            return .failure(err)
        } catch {
            errorMessage = error.localizedDescription
            return .failure(.networkError(error.localizedDescription))
        }
    }

    func syncWithWallClock() {
        guard isRunning, let start = runStartedAt else { return }
        elapsedSeconds = accumulatedSeconds + max(0, Int(Date().timeIntervalSince(start)))
    }

    private func clearState() {
        stopTicking()
        activeSessionId = nil
        isRunning = false
        elapsedSeconds = 0
        accumulatedSeconds = 0
        runStartedAt = nil
        distanceText = ""
        manualMinutesText = ""
        notes = ""
        UserDefaults.standard.removeObject(forKey: Self.persistedKey)
    }

    private func startTicking() {
        stopTicking()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncWithWallClock()
            }
        }
    }

    private func stopTicking() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func persistLocal() {
        let saved = PersistedCardio(
            sessionId: activeSessionId,
            activityType: activity.rawValue,
            intensity: intensity.rawValue,
            distanceUnit: distanceUnit,
            distanceText: distanceText,
            notes: notes,
            accumulatedSeconds: accumulatedSeconds,
            startedTimestamp: runStartedAt?.timeIntervalSince1970,
            isRunning: isRunning
        )
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: Self.persistedKey)
        }
    }

    private func restoreLocal() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedKey),
              let saved = try? JSONDecoder().decode(PersistedCardio.self, from: data) else {
            return
        }
        activeSessionId = saved.sessionId
        activity = CardioActivity(rawValue: saved.activityType) ?? .run
        intensity = CardioIntensity(rawValue: saved.intensity) ?? .moderate
        distanceUnit = saved.distanceUnit == "km" ? "km" : "miles"
        distanceText = saved.distanceText
        notes = saved.notes
        accumulatedSeconds = saved.accumulatedSeconds
        if saved.isRunning, let ts = saved.startedTimestamp {
            runStartedAt = Date(timeIntervalSince1970: ts)
            isRunning = true
            syncWithWallClock()
            startTicking()
        } else {
            elapsedSeconds = saved.accumulatedSeconds
            isRunning = false
        }
    }
}
