import SwiftUI

struct FocusRing: View {
    var progress: Double
    var lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, progress))
                .stroke(AngularGradient(colors: [FocusPalette.start, FocusPalette.end, FocusPalette.start],
                                        center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.25), value: progress)
        }
    }
}

struct FocusView: View {
    let timer: FocusTimer

    var body: some View {
        HStack(spacing: 24) {
            ZStack {
                FocusRing(progress: timer.progress, lineWidth: 8)
                VStack(spacing: 1) {
                    Text(FocusTimer.format(timer.remaining))
                        .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: Int(timer.remaining))
                    Text(timer.isRunning ? "FOCUS" : "READY")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Deep work")
                        .font(.system(size: 15, weight: .semibold))
                    Text(sessionsLabel)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                }

                HStack(spacing: 6) {
                    ForEach(FocusTimer.presets, id: \.self) { minutes in
                        let selected = timer.presetMinutes == minutes
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                timer.select(minutes: minutes)
                            }
                        } label: {
                            Text("\(minutes)m")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(selected ? .white : .white.opacity(0.55))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(.white.opacity(selected ? 0.18 : 0.06)))
                        }
                        .buttonStyle(PressScaleStyle(pressedScale: 0.92))
                        .disabled(timer.isRunning)
                        .opacity(timer.isRunning && !selected ? 0.4 : 1)
                    }
                }

                HStack(spacing: 8) {
                    Button { timer.toggle() } label: {
                        Label(timer.isRunning ? "Pause" : "Start",
                              systemImage: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(FocusPalette.gradient))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(PressScaleStyle(pressedScale: 0.94))

                    IconButton(symbol: "arrow.counterclockwise", size: 12, diameter: 30) {
                        withAnimation(.spring) { timer.reset() }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var sessionsLabel: String {
        switch timer.completedSessions {
        case 0: "No sessions finished yet"
        case 1: "1 session finished"
        default: "\(timer.completedSessions) sessions finished"
        }
    }
}
