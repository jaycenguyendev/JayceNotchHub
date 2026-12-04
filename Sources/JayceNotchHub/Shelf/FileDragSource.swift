import AppKit
import SwiftUI

/// SwiftUI's `onDrag` can't pick the drag operation, so Finder decides between
/// copy and move by itself. An AppKit drag source lets the shelf mode decide.
struct FileDragSource: NSViewRepresentable {
    let url: URL
    let mode: ShelfMode
    let onMoved: () -> Void
    let onOpen: () -> Void
    let menuActions: [(title: String, action: () -> Void)]

    func makeNSView(context: Context) -> FileDragSourceView {
        let view = FileDragSourceView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: FileDragSourceView, context: Context) {
        view.url = url
        view.mode = mode
        view.onMoved = onMoved
        view.onOpen = onOpen
        view.menuActions = menuActions
    }
}

final class FileDragSourceView: NSView, NSDraggingSource {
    var url: URL?
    var mode: ShelfMode = .move
    var onMoved: (() -> Void)?
    var onOpen: (() -> Void)?
    var menuActions: [(title: String, action: () -> Void)] = []
    private var mouseDownEvent: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        for entry in menuActions {
            if entry.title == "-" {
                menu.addItem(.separator())
            } else {
                let item = NSMenuItem(title: entry.title, action: #selector(runMenuAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = entry.action
                menu.addItem(item)
            }
        }
        return menu
    }

    @objc private func runMenuAction(_ sender: NSMenuItem) {
        (sender.representedObject as? () -> Void)?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onOpen?()
            mouseDownEvent = nil
        } else {
            mouseDownEvent = event
        }
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownEvent = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = mouseDownEvent, let url else { return }
        mouseDownEvent = nil

        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 48, height: 48)
        let point = convert(down.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: point.x - 24, y: point.y - 24, width: 48, height: 48), contents: icon)
        beginDraggingSession(with: [item], event: down, source: self)
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        guard context == .outsideApplication else { return [] }
        return mode == .move ? .move : .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        if operation == .move { onMoved?() }
    }
}
