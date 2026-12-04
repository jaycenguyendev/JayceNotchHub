import AppKit
import SwiftUI

final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // isFloatingPanel resets the level, so it must be set before `level`.
        isFloatingPanel = true
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
    }

    // AppKit otherwise pushes the window below the menu bar, away from the notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class NotchWindowController {
    private static let windowSize = CGSize(width: 640, height: 280)
    private static let hoverDelay: TimeInterval = 0.1
    private static let exitDelay: TimeInterval = 0.25

    private let panel: NotchPanel
    private let model: NotchViewModel
    private var tracker: Timer?
    private var hoverStart: Date?
    private var exitStart: Date?
    private var insideSince: Date?
    private var lastMouse: CGPoint = .zero
    /// Dev aid: `NOTCHHUB_PIN=focus open build/JayceNotchHub.app` keeps that tab open for screenshots.
    private let pinnedTab = ProcessInfo.processInfo.environment["NOTCHHUB_PIN"].flatMap(HubTab.init(rawValue:))

    init(model: NotchViewModel) {
        self.model = model
        if let pinnedTab {
            model.tab = pinnedTab
            model.isExpanded = true
        }
        panel = NotchPanel(contentRect: NSRect(origin: .zero, size: Self.windowSize))

        let host = NSHostingView(rootView: NotchRootView(model: model))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: Self.windowSize)
        panel.contentView = host

        reposition()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }

        // Polling the cursor instead of tracking areas: the panel ignores mouse
        // events outside the notch so clicks pass through to the menu bar.
        let timer = Timer(timeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackCursor() }
        }
        RunLoop.main.add(timer, forMode: .common)
        tracker = timer

        // Dev aid: `NOTCHHUB_CYCLE=1` opens and closes the panel on a loop so the
        // hover animation can be recorded without moving the cursor.
        if ProcessInfo.processInfo.environment["NOTCHHUB_CYCLE"] != nil {
            let cycle = Timer(timeInterval: 1.6, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.setExpanded(!self.model.isExpanded)
                }
            }
            RunLoop.main.add(cycle, forMode: .common)
        }
    }

    private var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private func reposition() {
        let s = screen
        let frame = s.frame
        if s.safeAreaInsets.top > 0, let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea {
            model.notchSize = CGSize(width: frame.width - left.width - right.width,
                                     height: s.safeAreaInsets.top)
        } else {
            model.notchSize = CGSize(width: 190, height: max(24, frame.maxY - s.visibleFrame.maxY))
        }
        let origin = CGPoint(x: frame.midX - Self.windowSize.width / 2,
                             y: frame.maxY - Self.windowSize.height)
        panel.setFrame(NSRect(origin: origin, size: Self.windowSize), display: true)
    }

    private func trackCursor() {
        let frame = screen.frame
        let size = model.currentSize
        let padX: CGFloat = model.isExpanded ? 12 : 8
        let padY: CGFloat = model.isExpanded ? 16 : 4
        let hotZone = CGRect(x: frame.midX - size.width / 2 - padX,
                             y: frame.maxY - size.height - padY,
                             width: size.width + padX * 2,
                             height: size.height + padY + 2)
        let mouse = NSEvent.mouseLocation
        let inside = hotZone.contains(mouse)
        defer { lastMouse = mouse }

        if panel.ignoresMouseEvents == inside {
            panel.ignoresMouseEvents = !inside
        }

        guard pinnedTab == nil, ProcessInfo.processInfo.environment["NOTCHHUB_CYCLE"] == nil else { return }
        let now = Date()
        let isPeeking = model.peekUntil.map { $0 > now } ?? false
        if isPeeking, !model.isExpanded {
            setExpanded(true)
            return
        }
        if !isPeeking { model.peekUntil = nil }

        if inside {
            exitStart = nil
            if model.isExpanded {
                // Hovering the open panel counts as having seen the alert, but only
                // once the cursor moves: a peek can open right under a resting cursor.
                if insideSince == nil, mouse != lastMouse { insideSince = now }
                if let start = insideSince, now.timeIntervalSince(start) >= 0.6 { model.agents.markSeen() }
                return
            }
            let start = hoverStart ?? now
            hoverStart = start
            if now.timeIntervalSince(start) >= Self.hoverDelay { setExpanded(true) }
        } else {
            hoverStart = nil
            insideSince = nil
            guard model.isExpanded, !isPeeking, NSEvent.pressedMouseButtons == 0 else { return }
            let start = exitStart ?? now
            exitStart = start
            if now.timeIntervalSince(start) >= Self.exitDelay { setExpanded(false) }
        }
    }

    private func setExpanded(_ expanded: Bool) {
        let animation: Animation = expanded
            ? .spring(response: 0.42, dampingFraction: 0.74)
            : .spring(response: 0.34, dampingFraction: 0.92)
        withAnimation(animation) { model.isExpanded = expanded }
        exitStart = nil
        hoverStart = nil
    }
}
