import SwiftUI

struct CollapsedActivityView: View {
    let model: NotchViewModel

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(width: NotchViewModel.activityWing, alignment: .leading)
                .padding(.leading, 12)
            Spacer(minLength: 0)
            trailing
                .frame(width: NotchViewModel.activityWing, alignment: .trailing)
                .padding(.trailing, 12)
        }
        .frame(height: model.notchSize.height)
        .opacity(model.activity == .none ? 0 : 1)
    }

    @ViewBuilder private var leading: some View {
        switch model.activity {
        case .agent:
            if let alert = model.agents.latestUnseen {
                Image(systemName: alert.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(alert.color)
                    .symbolEffect(.pulse, options: .repeating)
                    .transition(.scale.combined(with: .opacity))
            }
        case .music:
            ArtworkView(image: model.media.artwork, accent: model.media.accent, size: 20, corner: 5)
                .transition(.scale.combined(with: .opacity))
        case .focus:
            FocusRing(progress: model.focus.progress, lineWidth: 2.5)
                .frame(width: 16, height: 16)
                .transition(.scale.combined(with: .opacity))
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder private var trailing: some View {
        switch model.activity {
        case .agent:
            if let alert = model.agents.latestUnseen {
                Text(alert.kind == .finished ? "Done" : "Ask")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(alert.color)
                    .transition(.opacity)
            }
        case .music:
            EqualizerBars(isPlaying: model.media.isPlaying, color: model.media.accent)
                .frame(width: 16, height: 12)
                .transition(.scale.combined(with: .opacity))
        case .focus:
            Text(FocusTimer.format(model.focus.remaining))
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(FocusPalette.gradient)
                .contentTransition(.numericText(countsDown: true))
                .transition(.opacity)
        case .none:
            EmptyView()
        }
    }
}
