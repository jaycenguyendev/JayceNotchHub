import SwiftUI

struct PressScaleStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.86

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct IconButton: View {
    let symbol: String
    var size: CGFloat = 15
    var diameter: CGFloat = 34
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(.white.opacity(isHovering ? 0.12 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovering = hovering }
        }
    }
}

struct EqualizerBars: View {
    var isPlaying: Bool
    var color: Color
    var barCount = 4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                HStack(alignment: .center, spacing: geo.size.width * 0.14) {
                    ForEach(0..<barCount, id: \.self) { i in
                        Capsule()
                            .fill(color)
                            .frame(height: max(2, geo.size.height * level(bar: i, time: t)))
                            .animation(.easeInOut(duration: 1.0 / 12.0), value: t)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func level(bar i: Int, time t: Double) -> CGFloat {
        guard isPlaying else { return 0.22 }
        let phase = Double(i) * 1.7
        let fast = abs(sin(t * (3.1 + Double(i) * 0.9) + phase))
        let slow = 0.6 + 0.4 * abs(sin(t * 1.3 + phase))
        return CGFloat(0.3 + 0.7 * fast * slow)
    }
}

struct ArtworkView: View {
    var image: NSImage?
    var accent: Color
    var size: CGFloat
    var corner: CGFloat
    var glow = false
    /// Video thumbnails keep their 16:9 shape instead of being cropped square.
    var allowsWide = false

    private var frameSize: CGSize {
        guard allowsWide, let image, image.size.height > 0 else { return CGSize(width: size, height: size) }
        let ratio = image.size.width / image.size.height
        guard ratio > 1.25 else { return CGSize(width: size, height: size) }
        let width = size * 1.35
        return CGSize(width: width, height: width / min(ratio, 2))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let frameSize = frameSize
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.05)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .frame(width: frameSize.width, height: frameSize.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
        .background {
            if glow {
                shape.fill(accent)
                    .blur(radius: 18)
                    .opacity(0.45)
                    .offset(y: 6)
            }
        }
    }
}

struct BatteryBadge: View {
    let battery: BatteryMonitor

    var body: some View {
        if let level = battery.level {
            HStack(spacing: 4) {
                Text("\(level)%")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
                ZStack {
                    Image(systemName: symbol(for: level))
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(tint(for: level), .white.opacity(0.4))
                        .symbolRenderingMode(.palette)
                    if battery.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: -1)
                    }
                }
            }
        }
    }

    private func symbol(for level: Int) -> String {
        switch level {
        case 88...: "battery.100percent"
        case 63...: "battery.75percent"
        case 38...: "battery.50percent"
        case 13...: "battery.25percent"
        default: "battery.0percent"
        }
    }

    private func tint(for level: Int) -> Color {
        if battery.isCharging { return .green }
        return level <= 20 ? .red : .white
    }
}

private struct BlurFade: ViewModifier {
    let blur: CGFloat
    let opacity: Double
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .blur(radius: blur)
            .opacity(opacity)
            .scaleEffect(scale, anchor: .top)
    }
}

extension AnyTransition {
    static var expandedContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(blur: 10, opacity: 0, scale: 0.9),
                                 identity: BlurFade(blur: 0, opacity: 1, scale: 1))
                .animation(.spring(response: 0.42, dampingFraction: 0.82).delay(0.04)),
            removal: .modifier(active: BlurFade(blur: 6, opacity: 0, scale: 0.95),
                               identity: BlurFade(blur: 0, opacity: 1, scale: 1))
                .animation(.easeOut(duration: 0.12))
        )
    }
}
