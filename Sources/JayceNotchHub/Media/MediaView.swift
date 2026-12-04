import SwiftUI

struct MediaView: View {
    let media: NowPlayingService

    var body: some View {
        if media.hasTrack {
            player
        } else {
            emptyState
        }
    }

    private var player: some View {
        HStack(spacing: 18) {
            ArtworkView(image: media.artwork, accent: media.accent, size: 104, corner: 18,
                        glow: true, allowsWide: true)
                .overlay(alignment: .bottomTrailing) {
                    if let icon = media.appIcon {
                        Button { media.openSourceApp() } label: {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 28, height: 28)
                                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                        }
                        .buttonStyle(PressScaleStyle())
                        .offset(x: 8, y: 8)
                        .help("Open source app")
                    }
                }
                .frame(height: 104)
                .scaleEffect(media.isPlaying ? 1 : 0.9)
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: media.isPlaying)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(media.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(media.artist)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 12)
                    EqualizerBars(isPlaying: media.isPlaying, color: media.accent)
                        .frame(width: 18, height: 14)
                        .padding(.top, 2)
                }

                Spacer(minLength: 8)
                if media.duration > 0 {
                    ProgressScrubber(media: media)
                    Spacer(minLength: 6)
                }

                HStack(spacing: 26) {
                    IconButton(symbol: "backward.fill", size: 15) { media.previous() }
                    IconButton(symbol: media.isPlaying ? "pause.fill" : "play.fill", size: 22, diameter: 40) {
                        media.togglePlayPause()
                    }
                    .contentTransition(.symbolEffect(.replace))
                    IconButton(symbol: "forward.fill", size: 15) { media.next() }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var emptyState: some View {
        HStack(spacing: 18) {
            ArtworkView(image: nil, accent: .white, size: 104, corner: 18)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nothing playing")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Play anything — music, YouTube, podcasts — and it shows up here.")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                }
                HStack(spacing: 8) {
                    ForEach(NowPlayingService.quickLaunchApps, id: \.bundleID) { app in
                        if media.isInstalled(bundleID: app.bundleID) {
                            Button { media.open(bundleID: app.bundleID) } label: {
                                Text("Open \(app.name)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(.white.opacity(0.1)))
                            }
                            .buttonStyle(PressScaleStyle(pressedScale: 0.94))
                        }
                    }
                }
            }
            Spacer()
        }
    }
}

struct ProgressScrubber: View {
    let media: NowPlayingService
    @State private var dragPosition: Double?
    @State private var isHovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let position = dragPosition ?? media.position(at: context.date)
            let fraction = media.duration > 0 ? position / media.duration : 0

            VStack(spacing: 5) {
                GeometryReader { geo in
                    let barHeight: CGFloat = isHovering || dragPosition != nil ? 6 : 4
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.14))
                        Capsule()
                            .fill(media.accent)
                            .frame(width: max(barHeight, geo.size.width * fraction))
                    }
                    .frame(height: barHeight)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let f = min(max(value.location.x / geo.size.width, 0), 1)
                                dragPosition = f * media.duration
                            }
                            .onEnded { _ in
                                if let target = dragPosition { media.seek(to: target) }
                                dragPosition = nil
                            }
                    )
                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: barHeight)
                }
                .frame(height: 10)
                .onHover { isHovering = $0 }

                HStack {
                    Text(Self.format(position))
                    Spacer()
                    Text("-" + Self.format(max(0, media.duration - position)))
                }
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
