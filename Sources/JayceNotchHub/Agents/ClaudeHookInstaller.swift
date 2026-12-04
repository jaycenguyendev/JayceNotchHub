import Foundation

/// Adds or removes our entries in ~/.claude/settings.json. Only entries whose
/// command points at our script are touched; the user's other hooks stay as-is.
enum ClaudeHookInstaller {
    static let events = ["Stop", "Notification"]

    static var supportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/JayceNotchHub")
    }
    static var eventsDirectory: URL { supportDirectory.appendingPathComponent("events") }
    static var scriptURL: URL { supportDirectory.appendingPathComponent("claude-hook.sh") }

    private static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }
    private static let marker = "JayceNotchHub/claude-hook.sh"

    private static let script = """
    #!/bin/sh
    # Written by JayceNotchHub: forwards Claude Code hook events to the notch.
    dir="$HOME/Library/Application Support/JayceNotchHub/events"
    mkdir -p "$dir" 2>/dev/null
    name="$(date +%s)-$$-${1:-event}"
    cat > "$dir/.$name.tmp" 2>/dev/null && mv "$dir/.$name.tmp" "$dir/$name.json"
    exit 0

    """

    enum InstallError: LocalizedError {
        case unreadableSettings

        var errorDescription: String? {
            "~/.claude/settings.json isn't valid JSON, so it was left untouched."
        }
    }

    static func isInstalled() -> Bool {
        guard let root = try? loadSettings(), let hooks = root["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { event in
            (hooks[event] as? [[String: Any]] ?? []).contains(where: isOurs)
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled { try writeScript() }

        var root = try loadSettings()
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        for event in events {
            var entries = (hooks[event] as? [[String: Any]] ?? []).filter { !isOurs($0) }
            if enabled {
                entries.append(["hooks": [["type": "command",
                                           "command": "\"\(scriptURL.path)\" \(event)"]]])
            }
            hooks[event] = entries.isEmpty ? nil : entries
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks

        try backupOnce()
        let data = try JSONSerialization.data(withJSONObject: root,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: settingsURL, options: .atomic)
    }

    private static func isOurs(_ entry: [String: Any]) -> Bool {
        (entry["hooks"] as? [[String: Any]] ?? []).contains {
            ($0["command"] as? String)?.contains(marker) == true
        }
    }

    private static func loadSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        if data.isEmpty { return [:] }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InstallError.unreadableSettings
        }
        return root
    }

    private static func writeScript() throws {
        try FileManager.default.createDirectory(at: eventsDirectory, withIntermediateDirectories: true)
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
    }

    private static func backupOnce() throws {
        let backup = settingsURL.appendingPathExtension("jaycenotchhub-backup")
        guard FileManager.default.fileExists(atPath: settingsURL.path),
              !FileManager.default.fileExists(atPath: backup.path) else { return }
        try FileManager.default.copyItem(at: settingsURL, to: backup)
    }
}
