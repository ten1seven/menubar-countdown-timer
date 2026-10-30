import AppKit
import SwiftUI

struct TimersPopoverView: View {
    @ObservedObject var store: TimerStore
    var focusID: UUID?
    var onQuit: () -> Void

    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    @FocusState private var focusedTimer: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.timers.isEmpty {
                emptyState
            } else {
                ForEach(store.timers) { timer in
                    TimerRow(store: store, timer: timer, focused: $focusedTimer)
                    if timer.id != store.timers.last?.id {
                        Divider().padding(.leading, 12)
                    }
                }
                .padding(.vertical, 4)
            }

            Divider()

            HStack {
                Text("Hold ⌥ while dragging for finer steps")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Menu {
                    Button("Cancel All Timers") { store.cancelAll() }
                        .disabled(store.timers.isEmpty)
                    if LaunchAtLogin.isAvailable {
                        Toggle("Launch at Login", isOn: Binding(
                            get: { launchAtLogin },
                            set: { _ in
                                LaunchAtLogin.toggle()
                                launchAtLogin = LaunchAtLogin.isEnabled
                            }
                        ))
                    }
                    Button("Notification Settings…") {
                        openNotificationSettings()
                    }
                    Divider()
                    Button("Quit Menubar Timer", action: onQuit)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 320)
        .onAppear { focusedTimer = focusID }
    }

    /// Opens System Settings → Notifications so the alert style can be set to
    /// "Alerts" (persistent). Apps can't change that themselves.
    private func openNotificationSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=com.jeremyfields.MenubarTimer",
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
            Text("Drag the menu bar icon down to set a timer")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
    }
}

private struct TimerRow: View {
    @ObservedObject var store: TimerStore
    let timer: CountdownTimer
    var focused: FocusState<UUID?>.Binding

    private var titleBinding: Binding<String> {
        Binding(
            get: { timer.title },
            set: { store.setTitle(timer.id, $0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("Untitled timer", text: titleBinding)
                    .textFieldStyle(.plain)
                    .font(.body.weight(.medium))
                    .focused(focused, equals: timer.id)

                Spacer(minLength: 4)

                Text(formatCountdown(timer.remaining(at: store.now)))
                    .font(.system(.body, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Button {
                    store.extend(timer.id, by: 5 * 60)
                } label: {
                    Image(systemName: "plus.circle")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Add 5 minutes")

                Button {
                    store.cancel(timer.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Cancel timer")
            }

            ProgressView(value: timer.progress(at: store.now))
                .progressViewStyle(.linear)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
