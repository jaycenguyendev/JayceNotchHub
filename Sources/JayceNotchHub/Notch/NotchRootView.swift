import SwiftUI

struct NotchRootView: View {
    @Bindable var model: NotchViewModel
    @State private var isDropTargeted = false

    var body: some View {
        let size = model.currentSize
        let tr = model.topRadius
        let br = model.bottomRadius

        ZStack(alignment: .top) {
            NotchShape(topRadius: tr, bottomRadius: br)
                .fill(.black)
                .frame(width: size.width + tr * 2, height: size.height)
                .shadow(color: .black.opacity(model.isExpanded ? 0.5 : 0), radius: 20, y: 10)
                .modifier(AttentionGlow(color: model.agents.latestUnseen?.color,
                                        isActive: !model.isExpanded && model.agents.hasUnseen))

            Group {
                if model.isExpanded {
                    ExpandedView(model: model)
                        .transition(.expandedContent)
                } else {
                    CollapsedActivityView(model: model)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: br,
                                              bottomTrailingRadius: br,
                                              style: .continuous))
        }
        .frame(width: size.width + tr * 2, height: size.height, alignment: .top)
        .contentShape(Rectangle())
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            model.shelf.add(providers)
            return true
        }
        .onChange(of: isDropTargeted) { _, targeted in
            if targeted {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { model.tab = .shelf }
            }
        }
        .contextMenu {
            Button("Quit JayceNotchHub") { NSApp.terminate(nil) }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: model.activity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
}

struct ExpandedView: View {
    @Bindable var model: NotchViewModel

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(model: model)
                .frame(height: model.notchSize.height)

            Group {
                switch model.tab {
                case .media: MediaView(media: model.media)
                case .focus: FocusView(timer: model.focus)
                case .shelf: ShelfView(store: model.shelf)
                case .agents: AgentsView(monitor: model.agents)
                case .menuBar: MenuBarView(service: model.menuBar)
                }
            }
            .id(model.tab)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)),
                                    removal: .opacity))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
    }
}

struct HeaderBar: View {
    @Bindable var model: NotchViewModel

    var body: some View {
        HStack(spacing: 0) {
            TabSwitcher(tab: $model.tab)
                .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: model.notchSize.width)
            HStack(spacing: 10) {
                Text(Date.now, format: .dateTime.weekday(.abbreviated).day())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                BatteryBadge(battery: model.battery)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
    }
}

struct TabSwitcher: View {
    @Binding var tab: HubTab
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(HubTab.allCases, id: \.self) { item in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { tab = item }
                } label: {
                    Image(systemName: item.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(tab == item ? .white : .white.opacity(0.42))
                        .frame(width: 28, height: 22)
                        .background {
                            if tab == item {
                                Capsule()
                                    .fill(.white.opacity(0.14))
                                    .matchedGeometryEffect(id: "tab", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }
}

/// Pulsing colored halo around the collapsed notch while an alert is unseen.
private struct AttentionGlow: ViewModifier {
    let color: Color?
    let isActive: Bool

    func body(content: Content) -> some View {
        if isActive, let color {
            content.phaseAnimator([false, true]) { view, bright in
                view
                    .shadow(color: color.opacity(bright ? 0.95 : 0.35), radius: bright ? 12 : 5)
                    .shadow(color: color.opacity(bright ? 0.5 : 0.1), radius: bright ? 24 : 8)
            } animation: { _ in .easeInOut(duration: 0.9) }
        } else {
            content
        }
    }
}
