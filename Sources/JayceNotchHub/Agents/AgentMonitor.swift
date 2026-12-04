import AppKit
import SwiftUI
import Observation

struct AgentAlert: Identifiable, Equatable {
    enum Kind { case finished, needsInput }

    let id = UUID()
    let agent: String
    let kind: Kind
    let detail: String
    let date: Date

    var title: String {
        kind == .finished ? "\(agent) finished" : "\(agent) needs you"
    }
    var color: Color { kind == .finished ? .green : .orange }
    var symbol: String { kind == .finished ? "checkmark.circle.fill" : "exclamationmark.bubble.fill" }
}

struct RunningAgent: Identifiable {
    var id: String { name }
    let name: String
    var count: Int
    var isWorking: Bool
    var icon: NSImage?
}

@MainActor
@Observable
final class AgentMonitor {
    private static let hooksKey = "claudeHooksEnabled"
    private static let watchKey = "watchOtherAgents"
    private static let desktopApps: [(name: String, bundleID: String)] = [
        ("Claude", "com.anthropic.claudefordesktop"),
        ("ChatGPT", "com.openai.chat"),
        ("Cursor", "com.todesktop.230313mzl4w4u92"),
    ]

    private(set) var alerts: [AgentAlert] = []
    private(set) var running: [RunningAgent] = []
    private(set) var hasUnseen = false
    private(set) var hookError: String?

    var claudeHooksEnabled: Bool {
        didSet {
            UserDefaults.standard.set(claudeHooksEnabled, forKey: Self.hooksKey)
            applyHookSetting()
        }
    }
    var watchOtherAgents: Bool {
        didSet { UserDefaults.standard.set(watchOtherAgents, forKey: Self.watchKey) }
    }

    var onAlert: ((AgentAlert) -> Void)?
    var latestUnseen: AgentAlert? { hasUnseen ? alerts.first : nil }

    private let scanner = ProcessScanner()
    private var activity: [pid_t: ActivityTracker] = [:]
    private var lastScan = Date()
    private var scanTimer: Timer?
    private var directoryWatcher: DispatchSourceFileSystemObject?

    init() {
        UserDefaults.standard.register(defaults: [Self.hooksKey: true, Self.watchKey: true])
        claudeHooksEnabled = UserDefaults.standard.bool(forKey: Self.hooksKey)
        watchOtherAgents = UserDefaults.standard.bool(forKey: Self.watchKey)

        applyHookSetting()
        startWatchingEvents()

        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scanProcesses() }
        }
        RunLoop.main.add(timer, forMode: .common)
        scanTimer = timer
        scanProcesses()
    }

    func markSeen() {
        guard hasUnseen else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { hasUnseen = false }
    }

    func dismiss(_ alert: AgentAlert) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            alerts.removeAll { $0.id == alert.id }
        }
    }

    func clearAlerts() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            alerts.removeAll()
            hasUnseen = false
        }
    }

    // MARK: - Claude Code hooks

    private func applyHookSetting() {
        do {
            if claudeHooksEnabled != ClaudeHookInstaller.isInstalled() {
                try ClaudeHookInstaller.setEnabled(claudeHooksEnabled)
            }
            hookError = nil
        } catch {
            hookError = error.localizedDescription
        }
    }

    private func startWatchingEvents() {
        let directory = ClaudeHookInstaller.eventsDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Events written while the app was closed are stale; don't replay them.
        drainEvents(maxAge: 30)

        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.drainEvents(maxAge: 120) }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        directoryWatcher = source
    }

    private func drainEvents(maxAge: TimeInterval) {
        let directory = ClaudeHookInstaller.eventsDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]))?
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []

        for file in files {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let data = try? Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file)
            guard Date().timeIntervalSince(modified) <= maxAge,
                  let data,
                  let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            handleHookPayload(payload)
        }
    }

    private func handleHookPayload(_ payload: [String: Any]) {
        let event = payload["hook_event_name"] as? String ?? ""
        let project = (payload["cwd"] as? String).map { ($0 as NSString).lastPathComponent } ?? ""
        switch event {
        case "Stop":
            push(AgentAlert(agent: "Claude", kind: .finished,
                            detail: project.isEmpty ? "Ready for your next message" : project,
                            date: Date()))
        case "Notification":
            let message = payload["message"] as? String ?? "Waiting for you"
            let detail = project.isEmpty ? message : "\(project) · \(message)"
            push(AgentAlert(agent: "Claude", kind: .needsInput, detail: detail, date: Date()))
        default:
            break
        }
    }

    private func push(_ alert: AgentAlert) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
            alerts.insert(alert, at: 0)
            if alerts.count > 12 { alerts.removeLast(alerts.count - 12) }
            hasUnseen = true
        }
        NSSound(named: alert.kind == .finished ? "Glass" : "Ping")?.play()
        onAlert?(alert)
    }

    // MARK: - Process watching

    private func scanProcesses() {
        let now = Date()
        let interval = now.timeIntervalSince(lastScan)
        lastScan = now
        let processes = scanner.scan()

        var groups: [String: RunningAgent] = [:]
        var seen: Set<pid_t> = []
        for process in processes {
            seen.insert(process.pid)
            var tracker = activity[process.pid] ?? ActivityTracker(lastCPUTime: process.cpuTime)
            let finished = tracker.update(cpuTime: process.cpuTime, interval: interval)
            activity[process.pid] = tracker

            let hookCovered = process.agent == "Claude Code" && claudeHooksEnabled
            if finished, watchOtherAgents, !hookCovered {
                push(AgentAlert(agent: process.agent, kind: .finished,
                                detail: "Went quiet, probably done", date: now))
            }
            var group = groups[process.agent] ?? RunningAgent(name: process.agent, count: 0, isWorking: false)
            group.count += 1
            group.isWorking = group.isWorking || tracker.isBusy
            groups[process.agent] = group
        }
        activity = activity.filter { seen.contains($0.key) }

        let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        for app in Self.desktopApps where runningBundles.contains(app.bundleID) {
            let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID)
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
            groups["\(app.name) app"] = RunningAgent(name: app.name, count: 1, isWorking: false, icon: icon)
        }

        let order = ProcessScanner.cliAgents.map(\.name)
        running = groups.values.sorted {
            (order.firstIndex(of: $0.name) ?? 99, $0.name) < (order.firstIndex(of: $1.name) ?? 99, $1.name)
        }
    }
}

/// Busy → quiet detection for agents that have no hook: a stretch of real
/// CPU work followed by several seconds of near-idle counts as "finished".
struct ActivityTracker {
    var lastCPUTime: UInt64
    private(set) var isBusy = false
    private var busySeconds: TimeInterval = 0
    private var quietSeconds: TimeInterval = 0

    init(lastCPUTime: UInt64) { self.lastCPUTime = lastCPUTime }

    mutating func update(cpuTime: UInt64, interval: TimeInterval) -> Bool {
        defer { lastCPUTime = cpuTime }
        guard interval > 0, cpuTime >= lastCPUTime else { return false }
        let usage = Double(cpuTime - lastCPUTime) / 1_000_000_000 / interval

        if usage > 0.10 {
            busySeconds += interval
            quietSeconds = 0
            isBusy = busySeconds >= 4
            return false
        }
        guard busySeconds >= 6, usage < 0.02 else { return false }
        quietSeconds += interval
        if quietSeconds >= 8 {
            busySeconds = 0
            quietSeconds = 0
            isBusy = false
            return true
        }
        return false
    }
}
