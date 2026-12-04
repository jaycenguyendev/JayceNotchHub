import SwiftUI

struct MenuBarView: View {
    let service: MenuBarItemsService

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(headerText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                if !service.hasScreenRecording {
                    PermissionButton(title: "Show real icons", symbol: "eye") { service.requestScreenRecording() }
                }
                if !service.hasAccessibility {
                    PermissionButton(title: "Allow clicking", symbol: "hand.tap") { service.requestAccessibility() }
                }
                if !service.hiddenItems.isEmpty {
                    PermissionButton(title: "Make room", symbol: "slider.horizontal.3") { service.openMenuBarSettings() }
                        .help("Open Menu Bar settings to turn off icons you don't need")
                }
            }

            if service.hiddenItems.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                        ForEach(service.hiddenItems) { item in
                            HiddenItemTile(item: item) { service.press(item) }
                        }
                    }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                service.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var headerText: String {
        switch service.hiddenItems.count {
        case 0: "Menu bar"
        case 1: "1 icon hidden behind the notch"
        default: "\(service.hiddenItems.count) icons hidden behind the notch"
        }
    }

    private var emptyState: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.green.opacity(0.8))
            VStack(alignment: .leading, spacing: 2) {
                Text("Everything fits")
                    .font(.system(size: 13, weight: .semibold))
                Text("When the menu bar runs out of room, the hidden icons show up here.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }
}

private struct PermissionButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(Capsule().fill(.white.opacity(0.1)))
        }
        .buttonStyle(PressScaleStyle(pressedScale: 0.94))
    }
}

private struct HiddenItemTile: View {
    let item: MenuBarItem
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Group {
                    if let image = item.image {
                        Image(nsImage: image)
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(.white.opacity(0.92))
                    } else {
                        Image(systemName: "app.dashed")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(height: 22)

                if let title = item.title {
                    Text(title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(isHovering ? 0.12 : 0.06)))
        }
        .buttonStyle(PressScaleStyle(pressedScale: 0.94))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovering = hovering }
        }
        .help(item.title.map { "Open \($0)" } ?? "Hidden menu bar item")
    }
}
