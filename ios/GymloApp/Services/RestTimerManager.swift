import AVFoundation
import Foundation
import Observation
import UIKit
import UserNotifications

final class GymloNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = GymloNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // When app is active in foreground, RestTimerManager plays the ambient chime
        // so music doesn't duck; still show banner/list if needed.
        let isActive = await MainActor.run {
            UIApplication.shared.applicationState == .active
        }
        return isActive ? [.banner, .list] : [.banner, .list, .sound]
    }
}

@MainActor
@Observable
final class RestTimerManager {
    private static let notificationId = "gymlo-rest-timer"
    private static let persistedTimerKey = "gymlo_active_rest_timer_v1"

    private struct PersistedTimer: Codable {
        let targetEndTimestamp: TimeInterval
        let totalSeconds: Int
    }

    var isVisible: Bool = false
    var isMinimized: Bool = false
    var isRunning: Bool = false
    var isCompleted: Bool = false
    var secondsRemaining: Int = 90
    var activePresetDuration: Int = 90
    var notificationStatus: UNAuthorizationStatus = .notDetermined

    private var targetEndTime: Date?
    private var tickTimer: Timer?
    private var chimePlayer: AmbientChimePlayer?

    var progress: Double {
        guard activePresetDuration > 0 else { return 0 }
        return min(1.0, max(0.0, Double(secondsRemaining) / Double(activePresetDuration)))
    }

    init() {
        UNUserNotificationCenter.current().delegate = GymloNotificationDelegate.shared
        restoreIfActive()
        Task {
            await refreshNotificationPermission()
        }
    }

    func refreshNotificationPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationStatus = settings.authorizationStatus
    }

    func requestNotificationPermission() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshNotificationPermission()
            if granted, isRunning, let end = targetEndTime {
                let rem = end.timeIntervalSinceNow
                if rem > 0.5 {
                    scheduleLocalNotification(after: rem)
                }
            }
            return granted
        } catch {
            await refreshNotificationPermission()
            return false
        }
    }

    func start(seconds: Int) {
        let duration = max(1, seconds)
        isVisible = true
        isMinimized = false
        isCompleted = false
        isRunning = true
        activePresetDuration = duration
        secondsRemaining = duration
        let endDate = Date().addingTimeInterval(Double(duration))
        targetEndTime = endDate

        persist(endDate: endDate, totalSeconds: duration)
        scheduleLocalNotification(after: Double(duration))
        setIdleTimerDisabled(true)
        startTicking()

        // Request permission automatically the first time a timer starts if undetermined.
        if notificationStatus == .notDetermined {
            Task { _ = await requestNotificationPermission() }
        }
    }

    func togglePause() {
        if isRunning {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        guard isRunning else { return }
        if let end = targetEndTime {
            secondsRemaining = max(1, Int(ceil(end.timeIntervalSinceNow)))
        }
        isRunning = false
        targetEndTime = nil
        stopTicking()
        clearPersisted()
        cancelLocalNotification()
        setIdleTimerDisabled(false)
    }

    func resume() {
        let duration = secondsRemaining > 0 ? secondsRemaining : activePresetDuration
        isCompleted = false
        isRunning = true
        secondsRemaining = duration
        let endDate = Date().addingTimeInterval(Double(duration))
        targetEndTime = endDate
        persist(endDate: endDate, totalSeconds: activePresetDuration)
        scheduleLocalNotification(after: Double(duration))
        setIdleTimerDisabled(true)
        startTicking()
    }

    func reset() {
        start(seconds: activePresetDuration)
    }

    func addSeconds(_ delta: Int) {
        let currentRem: Int
        if isRunning, let end = targetEndTime {
            currentRem = max(0, Int(ceil(end.timeIntervalSinceNow)))
        } else {
            currentRem = max(0, secondsRemaining)
        }
        let nextRem = max(1, currentRem + delta)
        activePresetDuration = max(nextRem, activePresetDuration + delta)
        isCompleted = false
        isRunning = true
        secondsRemaining = nextRem
        let endDate = Date().addingTimeInterval(Double(nextRem))
        targetEndTime = endDate
        persist(endDate: endDate, totalSeconds: activePresetDuration)
        scheduleLocalNotification(after: Double(nextRem))
        setIdleTimerDisabled(true)
        startTicking()
    }

    func selectPreset(_ seconds: Int) {
        start(seconds: seconds)
    }

    func close() {
        stopTicking()
        cancelLocalNotification()
        clearPersisted()
        setIdleTimerDisabled(false)
        targetEndTime = nil
        isRunning = false
        isCompleted = false
        isVisible = false
        isMinimized = false
    }

    func syncWithWallClock() {
        guard isRunning, let end = targetEndTime else { return }
        let delta = end.timeIntervalSinceNow
        if delta <= 0 {
            let playAudio = delta > -3.0
            handleCompletion(playAudio: playAudio)
        } else {
            secondsRemaining = Int(ceil(delta))
        }
    }

    private func handleCompletion(playAudio: Bool) {
        stopTicking()
        clearPersisted()
        cancelLocalNotification()
        setIdleTimerDisabled(false)

        targetEndTime = nil
        isRunning = false
        isCompleted = true
        secondsRemaining = 0

        if playAudio {
            playAmbientChimeAndHaptics()
        }
    }

    private func startTicking() {
        stopTicking()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncWithWallClock()
            }
        }
    }

    private func stopTicking() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func scheduleLocalNotification(after seconds: TimeInterval) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationId])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationId])

        let content = UNMutableNotificationContent()
        content.title = "Rest Timer Done!"
        content.body = "Your rest period is over. Time for your next set!"
        content.sound = .default
        content.interruptionLevel = .active

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1.0, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: Self.notificationId, content: content, trigger: trigger)
        center.add(request) { _ in }
    }

    private func cancelLocalNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationId])
    }

    private func setIdleTimerDisabled(_ disabled: Bool) {
        UIApplication.shared.isIdleTimerDisabled = disabled
    }

    private func persist(endDate: Date, totalSeconds: Int) {
        let item = PersistedTimer(targetEndTimestamp: endDate.timeIntervalSince1970, totalSeconds: totalSeconds)
        if let data = try? JSONEncoder().encode(item) {
            UserDefaults.standard.set(data, forKey: Self.persistedTimerKey)
        }
    }

    private func clearPersisted() {
        UserDefaults.standard.removeObject(forKey: Self.persistedTimerKey)
    }

    private func restoreIfActive() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedTimerKey),
              let saved = try? JSONDecoder().decode(PersistedTimer.self, from: data) else {
            return
        }
        let endDate = Date(timeIntervalSince1970: saved.targetEndTimestamp)
        let remaining = endDate.timeIntervalSinceNow
        if remaining > 0 {
            isVisible = true
            isMinimized = false
            isRunning = true
            isCompleted = false
            activePresetDuration = max(1, saved.totalSeconds)
            secondsRemaining = Int(ceil(remaining))
            targetEndTime = endDate
            setIdleTimerDisabled(true)
            startTicking()
        } else {
            clearPersisted()
        }
    }

    private func playAmbientChimeAndHaptics() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)

        let player = AmbientChimePlayer()
        self.chimePlayer = player
        player.playChime()
    }
}

/// Synthesizes Gymlo's 3-tone ascending ambient chime (E5 -> G#5 -> B5)
/// using AVAudioSession.Category.ambient + .mixWithOthers so Spotify/Apple Music never pauses.
private final class AmbientChimePlayer {
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()

    func playChime() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }

        let sampleRate: Double = 44100
        let totalDuration: Double = 0.72
        let frameCount = AVAudioFrameCount(sampleRate * totalDuration)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return
        }
        buffer.frameLength = frameCount
        guard let samples = buffer.floatChannelData?[0] else { return }

        // Initialize silence
        for i in 0..<Int(frameCount) {
            samples[i] = 0
        }

        let notes: [(freq: Double, start: Double, duration: Double)] = [
            (659.25, 0.00, 0.12), // E5
            (830.61, 0.13, 0.12), // G#5
            (987.77, 0.26, 0.35), // B5
        ]

        for note in notes {
            let startFrame = Int(note.start * sampleRate)
            let noteFrames = Int(note.duration * sampleRate)
            for i in 0..<noteFrames {
                let idx = startFrame + i
                guard idx < Int(frameCount) else { break }
                let t = Double(i) / sampleRate
                let attack = min(1.0, t / 0.015)
                let release = max(0.0, 1.0 - (t / note.duration))
                let envelope = attack * release * 0.22
                let wave = sin(2.0 * Double.pi * note.freq * t)
                samples[idx] += Float(wave * envelope)
            }
        }

        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)

        do {
            try engine.start()
            playerNode.scheduleBuffer(buffer, at: nil, options: []) { [weak self] in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self?.engine.stop()
                }
            }
            playerNode.play()
        } catch {
            engine.stop()
        }
    }
}
