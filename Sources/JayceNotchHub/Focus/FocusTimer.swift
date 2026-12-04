import AppKit
import SwiftUI
import Observation

enum FocusPalette {
    static let start = Color(red: 1.0, green: 0.62, blue: 0.26)
    static let end = Color(red: 1.0, green: 0.36, blue: 0.52)
    static let gradient = LinearGradient(colors: [start, end], startPoint: .leading, endPoint: .trailing)
}

@MainActor
@Observable
final class FocusTimer {
    static let presets = [15, 25, 50]

    private(set) var presetMinutes = 25
    private(set) var total: TimeInterval = 25 * 60
    private(set) var remaining: TimeInterval = 25 * 60
    private(set) var isRunning = false
    private(set) var completedSessions = 0

    private var endDate: Date?
    private var ticker: Timer?

    var progress: Double { total > 0 ? 1 - remaining / total : 0 }

    func select(minutes: Int) {
        guard !isRunning else { return }
        presetMinutes = minutes
        total = TimeInterval(minutes * 60)
        remaining = total
    }

    func toggle() { isRunning ? pause() : start() }

    func start() {
        if remaining <= 0 { remaining = total }
        endDate = Date().addingTimeInterval(remaining)
        isRunning = true
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    func pause() {
        tick()
        stopTicking()
    }

    func reset() {
        stopTicking()
        remaining = total
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining == 0 {
            stopTicking()
            completedSessions += 1
            NSSound(named: "Glass")?.play()
        }
    }

    private func stopTicking() {
        ticker?.invalidate()
        ticker = nil
        endDate = nil
        isRunning = false
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
