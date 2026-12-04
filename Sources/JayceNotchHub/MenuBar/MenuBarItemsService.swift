import AppKit
import ApplicationServices
import Observation
import ScreenCaptureKit

struct MenuBarItem: Identifiable {
    let id: CGWindowID
    /// Global CoreGraphics coordinates (top-left origin).
    let frame: CGRect
    var title: String?
    var image: NSImage?
}

/// Finds status items macOS pushed behind the notch because the menu bar ran
/// out of room. Since macOS 26 every status item window belongs to Control
/// Center, so window ownership can't tell items apart; names and clicks come
/// from Accessibility, and real glyphs from a ScreenCaptureKit snapshot.
@MainActor
@Observable
final class MenuBarItemsService {
    private(set) var hiddenItems: [MenuBarItem] = []
    private(set) var hasAccessibility = AXIsProcessTrusted()
    private(set) var hasScreenRecording = CGPreflightScreenCaptureAccess()

    private var titles: [CGWindowID: String] = [:]
    private var images: [CGWindowID: NSImage] = [:]
    private var isCapturing = false
    private var isReadingTitles = false

    func refresh() {
        hasAccessibility = AXIsProcessTrusted()
        hasScreenRecording = CGPreflightScreenCaptureAccess()

        let frames = Self.hiddenItemFrames()
        hiddenItems = frames.map { id, frame in
            MenuBarItem(id: id, frame: frame,
                        title: titles[id],
                        image: images[id])
        }
        if hasAccessibility { readTitles() }
        if hasScreenRecording { captureImages() }
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        hasAccessibility = AXIsProcessTrustedWithOptions(options)
    }

    func requestScreenRecording() {
        hasScreenRecording = CGRequestScreenCaptureAccess()
    }

    /// Opens the item's menu, the same as clicking it in the menu bar.
    func press(_ item: MenuBarItem) {
        guard hasAccessibility else {
            requestAccessibility()
            return
        }
        let frame = item.frame
        DispatchQueue.global(qos: .userInitiated).async {
            guard let match = Self.bestMatch(for: frame, in: Self.accessibilityItems()) else { return }
            // Runs the item's action for button-style items. Menu-style items
            // can't show their menu while hidden, so the owning app is opened too.
            AXUIElementPerformAction(match.element, kAXPressAction as CFString)
            guard let url = match.app?.bundleURL else { return }
            DispatchQueue.main.async {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            }
        }
    }

    func openMenuBarSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Window scan

    private static var notchScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private static func hiddenItemFrames() -> [(CGWindowID, CGRect)] {
        guard let screen = notchScreen, let primary = NSScreen.screens.first else { return [] }
        let screenFrame = CGRect(x: screen.frame.minX,
                                 y: primary.frame.maxY - screen.frame.maxY,
                                 width: screen.frame.width,
                                 height: screen.frame.height)
        let notchWidth: CGFloat
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notchWidth = screen.frame.width - left.width - right.width
        } else {
            notchWidth = 0
        }
        let notchRight = screenFrame.midX + notchWidth / 2
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))
        let ownPID = Int(getpid())

        let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        var found: [(CGWindowID, CGRect)] = []
        for window in windows {
            guard window[kCGWindowLayer as String] as? Int == statusLevel,
                  window[kCGWindowOwnerPID as String] as? Int != ownPID,
                  let id = window[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { continue }

            let inMenuBarRow = abs(frame.minY - screenFrame.minY) < 2 && frame.height < 60 && frame.width < 300
            let onThisScreen = frame.midX > screenFrame.minX && frame.midX < screenFrame.maxX
            let isOnscreen = window[kCGWindowIsOnscreen as String] as? Bool ?? false
            guard inMenuBarRow, onThisScreen, !isOnscreen || frame.minX < notchRight else { continue }
            found.append((id, frame))
        }
        return found.sorted { $0.1.minX < $1.1.minX }
    }

    // MARK: - Accessibility

    private func readTitles() {
        guard !isReadingTitles else { return }
        isReadingTitles = true
        let frames = hiddenItems.map { ($0.id, $0.frame) }
        DispatchQueue.global(qos: .utility).async {
            let axItems = Self.accessibilityItems()
            var map: [CGWindowID: String] = [:]
            for (id, frame) in frames {
                if let title = Self.bestMatch(for: frame, in: axItems)?.title { map[id] = title }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.isReadingTitles = false
                    self.titles = map
                    for index in self.hiddenItems.indices {
                        self.hiddenItems[index].title = map[self.hiddenItems[index].id]
                    }
                }
            }
        }
    }

    private struct AXItem {
        let frame: CGRect
        let element: AXUIElement
        let title: String?
        let ownedByControlCenter: Bool
        let app: NSRunningApplication?
    }

    /// Accessibility reports the item's content box, which sits inside the
    /// window frame with different insets, so match by center instead of edges.
    /// Control Center also mirrors some third-party items without a name;
    /// prefer the entry from the app that owns the item.
    nonisolated private static func bestMatch(for frame: CGRect, in items: [AXItem]) -> AXItem? {
        items
            .filter { $0.frame.width > 0 && frame.contains(CGPoint(x: $0.frame.midX, y: frame.midY)) }
            .max { score($0) < score($1) }
    }

    nonisolated private static func score(_ item: AXItem) -> Int {
        (item.ownedByControlCenter ? 0 : 2) + (item.title == nil ? 0 : 1)
    }

    nonisolated private static func accessibilityItems() -> [AXItem] {
        var result: [AXItem] = []
        for app in NSWorkspace.shared.runningApplications {
            let appElement = AXUIElementCreateApplication(app.processIdentifier)
            // A hung app would otherwise stall the scan for the default 6s.
            AXUIElementSetMessagingTimeout(appElement, 0.15)
            guard let bar = attribute(appElement, "AXExtrasMenuBar") else { continue }
            let isControlCenter = app.bundleIdentifier == "com.apple.controlcenter"
            let children = attribute(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement] ?? []
            for child in children {
                var position = CGPoint.zero
                var size = CGSize.zero
                if let value = attribute(child, kAXPositionAttribute) {
                    AXValueGetValue(value as! AXValue, .cgPoint, &position)
                }
                if let value = attribute(child, kAXSizeAttribute) {
                    AXValueGetValue(value as! AXValue, .cgSize, &size)
                }
                let ownTitle = [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute]
                    .lazy
                    .compactMap { attribute(child, $0) as? String }
                    .first { !$0.isEmpty }
                result.append(AXItem(frame: CGRect(origin: position, size: size),
                                     element: child,
                                     title: ownTitle ?? (isControlCenter ? nil : app.localizedName),
                                     ownedByControlCenter: isControlCenter,
                                     app: isControlCenter ? nil : app))
            }
        }
        return result
    }

    nonisolated private static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    // MARK: - Glyph capture

    private func captureImages() {
        let missing = hiddenItems.filter { images[$0.id] == nil }
        guard !missing.isEmpty, !isCapturing else { return }
        isCapturing = true
        Task { @MainActor in
            defer { isCapturing = false }
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return }
            for item in missing {
                guard let window = content.windows.first(where: { $0.windowID == item.id }) else { continue }
                let config = SCStreamConfiguration()
                config.width = Int(item.frame.width * 2)
                config.height = Int(item.frame.height * 2)
                config.showsCursor = false
                config.captureResolution = .best
                let filter = SCContentFilter(desktopIndependentWindow: window)
                guard let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) else { continue }
                let image = NSImage(cgImage: cgImage, size: item.frame.size)
                // Hidden items render in their inactive (dimmed) state; drawing them
                // as a template keeps every glyph crisp white on the black panel.
                image.isTemplate = true
                images[item.id] = image
                if let index = hiddenItems.firstIndex(where: { $0.id == item.id }) {
                    hiddenItems[index].image = image
                }
            }
        }
    }
}
