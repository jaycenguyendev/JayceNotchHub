import SwiftUI

struct ShelfView: View {
    @Bindable var store: ShelfStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(headerText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                if !store.items.isEmpty {
                    Button("Clear") { store.clear() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .buttonStyle(PressScaleStyle(pressedScale: 0.92))
                }
                ShelfModePicker(mode: $store.mode)
            }

            if store.items.isEmpty {
                emptyState
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.items, id: \.self) { url in
                            ShelfTile(url: url, store: store)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                }
            }
        }
        .onAppear { store.pruneMissing() }
    }

    private var headerText: String {
        switch store.items.count {
        case 0: "Shelf"
        case 1: "1 item"
        default: "\(store.items.count) items"
        }
    }

    private var emptyState: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
            .foregroundStyle(.white.opacity(0.18))
            .overlay {
                VStack(spacing: 5) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("Drop files here")
                        .font(.system(size: 13, weight: .semibold))
                    Text(store.mode.hint)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                        .contentTransition(.opacity)
                }
            }
    }
}

private struct ShelfModePicker: View {
    @Binding var mode: ShelfMode
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ShelfMode.allCases, id: \.self) { item in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { mode = item }
                } label: {
                    Label(item.title, systemImage: item.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(mode == item ? .white : .white.opacity(0.45))
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background {
                            if mode == item {
                                Capsule()
                                    .fill(.white.opacity(0.14))
                                    .matchedGeometryEffect(id: "mode", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle(pressedScale: 0.94))
            }
        }
        .padding(2)
        .background(Capsule().fill(.white.opacity(0.05)))
    }
}

private struct ShelfTile: View {
    let url: URL
    let store: ShelfStore
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 44, height: 44)
            Text(url.lastPathComponent)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 26, alignment: .top)
        }
        .frame(width: 78)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.white.opacity(isHovering ? 0.09 : 0)))
        .overlay {
            FileDragSource(url: url, mode: store.mode,
                           onMoved: { store.remove(url) },
                           onOpen: { NSWorkspace.shared.open(url) },
                           menuActions: [
                               ("Move to Folder…", { store.transfer(url, mode: .move) }),
                               ("Copy to Folder…", { store.transfer(url, mode: .copy) }),
                               ("-", {}),
                               ("Show in Finder", { NSWorkspace.shared.activateFileViewerSelecting([url]) }),
                               ("Remove from Shelf", { store.remove(url) }),
                           ])
        }
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button { store.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, .white.opacity(0.85))
                }
                .buttonStyle(PressScaleStyle())
                .offset(x: 2, y: -2)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovering = hovering }
        }
        .help(url.path)
    }
}
