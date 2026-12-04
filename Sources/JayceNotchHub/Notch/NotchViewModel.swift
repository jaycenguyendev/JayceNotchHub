import SwiftUI
import Observation

enum HubTab: String, CaseIterable {
    case media, focus, shelf, agents, menuBar

    var symbol: String {
        switch self {
        case .media: "music.note"
        case .focus: "timer"
        case .shelf: "tray.full.fill"
        case .agents: "sparkles"
        case .menuBar: "menubar.rectangle"
        }
    }
}

enum NotchActivity: Equatable {
    case none, music, focus, agent
}

@MainActor
@Observable
final class NotchViewModel {
    static let expandedSize = CGSize(width: 540, height: 200)

    var isExpanded = false
    var tab: HubTab = .media
    var notchSize = CGSize(width: 190, height: 32)

    let media = NowPlayingService()
    let focus = FocusTimer()
    let shelf = ShelfStore()
    let battery = BatteryMonitor()
    let agents = AgentMonitor()
    let menuBar = MenuBarItemsService()

    /// While set and in the future, the panel stays open to show a new agent alert.
    var peekUntil: Date?

    init() {
        agents.onAlert = { [weak self] _ in
            guard let self else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { self.tab = .agents }
            self.peekUntil = Date().addingTimeInterval(4)
        }
    }

    var activity: NotchActivity {
        if agents.hasUnseen { return .agent }
        if focus.isRunning { return .focus }
        if media.isPlaying && media.hasTrack { return .music }
        return .none
    }

    /// Width added on each side of the hardware notch. Kept as narrow as the
    /// content allows so the wings don't cover menu titles or status icons.
    var activityWing: CGFloat {
        switch activity {
        case .none: 0
        case .music: 28
        case .agent: 42
        case .focus: 46
        }
    }

    var collapsedSize: CGSize {
        let wings = activityWing * 2
        return CGSize(width: notchSize.width + wings, height: notchSize.height)
    }

    var currentSize: CGSize { isExpanded ? Self.expandedSize : collapsedSize }
    var topRadius: CGFloat { isExpanded ? 14 : 7 }
    var bottomRadius: CGFloat { isExpanded ? 30 : 11 }
}
