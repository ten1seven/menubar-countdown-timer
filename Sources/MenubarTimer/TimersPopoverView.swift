import AppKit
import SwiftUI

struct TimersPopoverView: View {
    @ObservedObject var store: TimerStore
    var onQuit: () -> Void

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @AppStorage(MenuBarIcon.showTimeKey) private var showTimeInMenuBar = true
    @State private var snapToMeeting = CalendarProvider.shared.isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let next = store.nextTimer {
                HeroTimer(store: store, timer: next)

                let others = store.timers.filter { $0.id != next.id }
                if !others.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Up next")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                            .padding(.horizontal, 16)
                            .padding(.top, 10)
                            .padding(.bottom, 2)
                        ForEach(others) { timer in
                            TimerRow(store: store, timer: timer)
                        }
                    }
                    .padding(.bottom, 6)
                }
            } else {
                emptyState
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
                    Toggle("Show Time in Menu Bar", isOn: $showTimeInMenuBar)
                    Toggle("Snap to Next Meeting", isOn: Binding(
                        get: { snapToMeeting },
                        set: { turnOn in
                            if turnOn {
                                // macOS asks for calendar access the first time.
                                CalendarProvider.shared.enable { snapToMeeting = $0 }
                            } else {
                                CalendarProvider.shared.disable()
                                snapToMeeting = false
                            }
                        }
                    ))
                    if LaunchAtLogin.isAvailable {
                        Toggle("Launch at Login", isOn: Binding(
                            get: { launchAtLogin },
                            set: { _ in
                                LaunchAtLogin.toggle()
                                launchAtLogin = LaunchAtLogin.isEnabled
                            }
                        ))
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
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(width: 340)
        // Clicking anywhere that isn't a control ends an in-progress rename.
        .contentShape(Rectangle())
        .onTapGesture(perform: endEditing)
    }

    /// Resigns the field editor so an EditableTitle loses focus and commits.
    private func endEditing() {
        for window in NSApp.windows where window.firstResponder is NSTextView {
            window.makeFirstResponder(nil)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(.quaternary.opacity(0.5))
                    .frame(width: 60, height: 60)
                Image(systemName: "hourglass")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 4) {
                Text("No timers running")
                    .font(.headline)
                Text("Drag the hourglass in the menu bar down to start one.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 24)
    }
}

/// The soonest timer, shown large with a progress ring around the countdown.
private struct HeroTimer: View {
    @ObservedObject var store: TimerStore
    let timer: CountdownTimer

    var body: some View {
        let remaining = timer.remaining(at: store.now)
        HStack(alignment: .center, spacing: 18) {
            ProgressRing(progress: timer.progress(at: store.now), lineWidth: 8, isPaused: timer.isPaused)
                .frame(width: 108, height: 108)
                .overlay {
                    Text(formatCountdown(remaining))
                        .font(.system(size: remaining >= 3600 ? 20 : 26, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 14)
                        .foregroundStyle(timer.isPaused ? .secondary : .primary)
                }
                .contentShape(Circle())
                .onTapGesture { store.togglePause(timer.id) }
                .help(timer.isPaused ? "Click to resume" : "Click to pause")

            VStack(alignment: .leading, spacing: 5) {
                EditableTitle(title: timer.title, font: .title3.weight(.semibold)) {
                    store.setTitle(timer.id, $0)
                }

                Label(
                    timer.isPaused ? "Paused" : "Ends \(formatClockTime(timer.endDate))",
                    systemImage: timer.isPaused ? "pause.fill" : "bell"
                )
                .font(.callout)
                .foregroundStyle(.secondary)

                Label(
                    "\(formatDuration(timer.duration)) timer",
                    systemImage: "hourglass"
                )
                .font(.callout)
                .foregroundStyle(.tertiary)

                HStack(spacing: 8) {
                    Button(timer.isPaused ? "Resume" : "Pause") { store.togglePause(timer.id) }
                    Button("Cancel") { store.cancel(timer.id) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .background(
            LinearGradient(
                colors: [Color.accentColor.opacity(0.10), Color.accentColor.opacity(0.02)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}

/// A secondary timer: small ring, title, end time, countdown, cancel.
private struct TimerRow: View {
    @ObservedObject var store: TimerStore
    let timer: CountdownTimer

    var body: some View {
        HStack(spacing: 12) {
            ProgressRing(progress: timer.progress(at: store.now), lineWidth: 3, isPaused: timer.isPaused)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 1) {
                EditableTitle(title: timer.title, font: .body.weight(.medium)) {
                    store.setTitle(timer.id, $0)
                }
                Text(timer.isPaused ? "Paused" : "Ends \(formatClockTime(timer.endDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Text(formatCountdown(timer.remaining(at: store.now)))
                .font(.system(.body, design: .rounded).weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Button {
                store.togglePause(timer.id)
            } label: {
                Image(systemName: timer.isPaused ? "play.circle.fill" : "pause.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .help(timer.isPaused ? "Resume timer" : "Pause timer")

            Button {
                store.cancel(timer.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tertiary)
            .help("Cancel timer")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
    }
}

/// Countdown ring: full at the start, drains clockwise from 12 o'clock
/// so the remaining arc shows how much time is left.
private struct ProgressRing: View {
    /// Elapsed fraction, 0...1.
    let progress: Double
    let lineWidth: CGFloat
    var isPaused = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(.quaternary, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: 1 - progress)
                .stroke(
                    isPaused ? Color.secondary : Color.accentColor,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: progress)
        }
        .padding(lineWidth / 2)
    }
}

/// Shows the title as plain text (or a placeholder) and only becomes a text
/// field when clicked, so opening the popover never puts a cursor or a
/// selection in it. Return or clicking away commits; Esc reverts.
private struct EditableTitle: View {
    let title: String
    let font: Font
    let onCommit: (String) -> Void

    @State private var isEditing = false
    @State private var draft = ""
    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    var body: some View {
        if isEditing {
            TextField("Untitled timer", text: $draft)
                .textFieldStyle(.plain)
                .font(font)
                .focused($isFocused)
                .onSubmit(finish)
                .onExitCommand {
                    draft = title
                    finish()
                }
                .onChange(of: isFocused) { _, focused in
                    if !focused { finish() }
                }
                .onAppear { isFocused = true }
        } else {
            Text(title.isEmpty ? "Add a title" : title)
                .font(font)
                .foregroundStyle(title.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.quaternary.opacity(isHovering ? 0.6 : 0))
                )
                .padding(.horizontal, -4)
                .padding(.vertical, -1)
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
                .onTapGesture {
                    draft = title
                    isEditing = true
                }
                .help("Click to rename")
        }
    }

    private func finish() {
        guard isEditing else { return }
        isEditing = false
        onCommit(draft.trimmingCharacters(in: .whitespaces))
    }
}
