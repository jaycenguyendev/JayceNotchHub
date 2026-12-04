import AppKit
import SwiftUI
import Observation

enum ShelfMode: String, CaseIterable {
    case move, copy

    var title: String { self == .move ? "Move" : "Copy" }
    var symbol: String { self == .move ? "scissors" : "doc.on.doc" }
    var hint: String {
        self == .move
            ? "Files leave their old spot when you drop them somewhere."
            : "You drag out a copy. Originals stay where they are."
    }
}

@MainActor
@Observable
final class ShelfStore {
    private static let modeKey = "shelfMode"

    private(set) var items: [URL] = []
    var mode: ShelfMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey) }
    }

    init() {
        mode = UserDefaults.standard.string(forKey: Self.modeKey).flatMap(ShelfMode.init(rawValue:)) ?? .move
    }

    func add(_ providers: [NSItemProvider]) {
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.isFileURL else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.insert(url) }
                }
            }
        }
    }

    func remove(_ url: URL) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            items.removeAll { $0 == url }
        }
    }

    func clear() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { items.removeAll() }
    }

    /// Drops files that were moved or deleted outside the shelf.
    func pruneMissing() {
        let existing = items.filter { FileManager.default.fileExists(atPath: $0.path) }
        if existing.count != items.count {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { items = existing }
        }
    }

    func transfer(_ url: URL, mode: ShelfMode) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = mode == .move ? "Move Here" : "Copy Here"
        panel.message = "\(mode.title) “\(url.lastPathComponent)” to…"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        let destination = Self.availableURL(for: url.lastPathComponent, in: folder)
        do {
            if mode == .move {
                try FileManager.default.moveItem(at: url, to: destination)
                remove(url)
            } else {
                try FileManager.default.copyItem(at: url, to: destination)
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func insert(_ url: URL) {
        guard !items.contains(url) else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { items.append(url) }
    }

    /// "Report.pdf" → "Report 2.pdf" when the name is already taken, like Finder does.
    private static func availableURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let numbered = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = folder.appendingPathComponent(numbered)
            index += 1
        }
        return candidate
    }
}
