import AppKit
import SwiftUI
import Observation

/// System-wide Now Playing, the same source Control Center uses: any app or
/// browser tab that publishes media (YouTube in Chrome, Music, Spotify, Podcasts...).
/// Reading goes through the bundled perl bridge because macOS 15.4+ blocks
/// third-party apps from querying MediaRemote directly.
@MainActor
@Observable
final class NowPlayingService {
    static let quickLaunchApps: [(name: String, bundleID: String)] = [
        ("Music", "com.apple.Music"),
        ("Spotify", "com.spotify.client"),
    ]

    private(set) var bundleID: String?
    private(set) var appIcon: NSImage?
    private(set) var title = ""
    private(set) var artist = ""
    private(set) var duration: Double = 0
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var accent: Color = .white

    private var positionAnchor: Double = 0
    private var anchorDate = Date()
    private var trackKey = ""
    private var bridge: Process?
    private var bridgeInput: Pipe?
    private var lineBuffer = Data()
    private var bridgeFailed = false
    private var quickExits = 0

    var hasTrack: Bool { !title.isEmpty }

    init() {
        if ProcessInfo.processInfo.environment["NOTCHHUB_DEMO"] != nil {
            loadDemoTrack()
            return
        }
        startBridge()
    }

    func position(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        let p = isPlaying ? positionAnchor + date.timeIntervalSince(anchorDate) : positionAnchor
        return min(max(p, 0), duration)
    }

    func togglePlayPause() {
        reanchor(at: position(at: Date()))
        isPlaying.toggle()
        send("toggle")
    }

    func next() { send("next") }
    func previous() { send("previous") }

    func seek(to seconds: Double) {
        reanchor(at: seconds)
        send("seek", extra: ["NPH_SEEK_MS": String(Int(seconds * 1000))])
    }

    func openSourceApp() {
        guard let bundleID else { return }
        open(bundleID: bundleID)
    }

    func open(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func isInstalled(bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    // MARK: - Bridge process

    private var bridgePaths: (script: String, library: String)? {
        guard let resources = Bundle.main.resourceURL else { return nil }
        let script = resources.appendingPathComponent("nowplaying.pl").path
        let library = resources.appendingPathComponent("libNowPlayingBridge.dylib").path
        guard FileManager.default.fileExists(atPath: script),
              FileManager.default.fileExists(atPath: library) else { return nil }
        return (script, library)
    }

    private func startBridge() {
        guard !bridgeFailed, let paths = bridgePaths else { return }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [paths.script, paths.library, "nph_stream"]
        let output = Pipe()
        let input = Pipe()
        process.standardOutput = output
        process.standardInput = input
        process.standardError = FileHandle.nullDevice

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.consume(data) }
            }
        }
        let startedAt = Date()
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.bridgeDidExit(after: Date().timeIntervalSince(startedAt)) }
            }
        }

        do {
            try process.run()
            bridge = process
            bridgeInput = input
        } catch {
            bridgeFailed = true
        }
    }

    /// A bridge that dies right away (e.g. macOS blocked the dylib) would
    /// otherwise be respawned forever.
    private func bridgeDidExit(after lifetime: TimeInterval) {
        quickExits = lifetime < 5 ? quickExits + 1 : 0
        if quickExits >= 3 { bridgeFailed = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            MainActor.assumeIsolated { self.startBridge() }
        }
    }

    private func consume(_ data: Data) {
        lineBuffer.append(data)
        while let newline = lineBuffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = lineBuffer[lineBuffer.startIndex..<newline]
            lineBuffer.removeSubrange(lineBuffer.startIndex...newline)
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            apply(object)
        }
    }

    private func apply(_ payload: [String: Any]) {
        if payload["error"] != nil {
            bridgeFailed = true
            bridge?.terminate()
            return
        }
        guard payload["empty"] == nil, let newTitle = payload["title"] as? String, !newTitle.isEmpty else {
            clear()
            return
        }

        let parent = payload["parentBundleID"] as? String ?? ""
        let client = payload["bundleID"] as? String ?? ""
        let newBundleID = parent.isEmpty ? client : parent
        let newArtist = payload["artist"] as? String ?? ""
        let playing = payload["playing"] as? Bool ?? false
        let reportedPosition = payload["elapsed"] as? Double ?? 0
        let key = [newBundleID, newTitle, newArtist].joined(separator: "|")
        let isNewTrack = key != trackKey

        if newBundleID != bundleID {
            bundleID = newBundleID.isEmpty ? nil : newBundleID
            appIcon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: newBundleID)
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        title = newTitle
        artist = newArtist
        duration = payload["duration"] as? Double ?? 0

        // Keep the locally interpolated position unless it drifts, so the bar
        // doesn't jitter every second when an update lands.
        let drift = abs(position(at: Date()) - reportedPosition)
        if isNewTrack || !playing || playing != isPlaying || drift > 1.5 {
            reanchor(at: reportedPosition)
        }
        isPlaying = playing
        trackKey = key

        if let encoded = payload["artwork"] as? String {
            updateArtwork(base64: encoded)
        }
    }

    private func updateArtwork(base64: String) {
        let key = trackKey
        DispatchQueue.global(qos: .userInitiated).async {
            let image = Data(base64Encoded: base64).flatMap(NSImage.init(data:))
            let accent = image.map(ArtworkPalette.accent(for:)) ?? .white
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard self.trackKey == key else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        self.artwork = image
                        self.accent = accent
                    }
                }
            }
        }
    }

    private func clear() {
        guard hasTrack else { return }
        bundleID = nil
        appIcon = nil
        title = ""
        artist = ""
        duration = 0
        isPlaying = false
        trackKey = ""
        withAnimation(.easeInOut(duration: 0.3)) {
            artwork = nil
            accent = .white
        }
    }

    private func reanchor(at seconds: Double) {
        positionAnchor = seconds
        anchorDate = Date()
    }

    private func send(_ command: String, extra: [String: String] = [:]) {
        guard let paths = bridgePaths else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [paths.script, paths.library, "nph_send"]
        process.environment = ProcessInfo.processInfo.environment
            .merging(["NPH_COMMAND": command], uniquingKeysWith: { $1 })
            .merging(extra, uniquingKeysWith: { $1 })
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    /// Dev aid for screenshots without touching the user's players.
    private func loadDemoTrack() {
        bundleID = "com.apple.Music"
        appIcon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music")
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
        title = "Midnight Static"
        artist = "The Paper Lanterns"
        duration = 214
        isPlaying = true
        accent = Color(hue: 0.92, saturation: 0.6, brightness: 0.95)
        reanchor(at: 78)
    }
}
