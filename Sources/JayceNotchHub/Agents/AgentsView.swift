import SwiftUI

struct AgentsView: View {
    @Bindable var monitor: AgentMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            runningRow

            if monitor.alerts.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(monitor.alerts) { alert in
                            AlertRow(alert: alert) { monitor.dismiss(alert) }
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                }
            }

            Spacer(minLength: 0)
            switchesRow
        }
    }

    private var runningRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if monitor.running.isEmpty {
                    Text("No AI running right now")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
                ForEach(monitor.running) { agent in
                    AgentChip(agent: agent)
                }
            }
        }
        .frame(height: 22)
    }

    private var emptyState: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text("All quiet")
                    .font(.system(size: 13, weight: .semibold))
                Text("You'll get a nudge here when an AI finishes or needs you.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
    }

    private var switchesRow: some View {
        HStack(spacing: 14) {
            Toggle("Claude Code alerts", isOn: $monitor.claudeHooksEnabled)
            Toggle("Watch other AIs", isOn: $monitor.watchOtherAgents)
            Spacer()
            if let error = monitor.hookError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .help(error)
            }
            if !monitor.alerts.isEmpty {
                Button("Clear") { monitor.clearAlerts() }
                    .buttonStyle(PressScaleStyle(pressedScale: 0.92))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
        .tint(.green)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.white.opacity(0.7))
    }
}

private struct AgentChip: View {
    let agent: RunningAgent

    var body: some View {
        HStack(spacing: 5) {
            if let icon = agent.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 13, height: 13)
            } else {
                Circle()
                    .fill(agent.isWorking ? Color.green : .white.opacity(0.35))
                    .frame(width: 6, height: 6)
                    .phaseAnimator([false, true]) { dot, bright in
                        dot.opacity(agent.isWorking && bright ? 0.35 : 1)
                    } animation: { _ in .easeInOut(duration: 0.8) }
            }
            Text(agent.count > 1 ? "\(agent.name) ×\(agent.count)" : agent.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            if agent.isWorking {
                Text("working")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.green.opacity(0.9))
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Capsule().fill(.white.opacity(0.07)))
    }
}

private struct AlertRow: View {
    let alert: AgentAlert
    let onDismiss: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: alert.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(alert.color)
                .frame(width: 28, height: 28)
                .background(Circle().fill(alert.color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.title)
                    .font(.system(size: 12, weight: .semibold))
                Text(alert.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if isHovering {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.white.opacity(0.1)))
                }
                .buttonStyle(PressScaleStyle())
            } else {
                Text(alert.date, format: .dateTime.hour().minute())
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.05)))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovering = hovering }
        }
    }
}
