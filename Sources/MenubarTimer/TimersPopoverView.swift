import AppKit
import SwiftUI

struct TimersPopoverView: View {
    @ObservedObject var store: TimerStore
    @ObservedObject var updater = Updater.shared
    var onQuit: () -> Void

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @AppStorage(MenuBarIcon.showTimeKey) private var showTimeInMenuBar = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                if let next = store.nextTimer {
                    HeroTimer(store: store, timer: next)

                    let others = store.timers.filter { $0.id != next.id }
                    if !others.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ThemeLabel("Up next")
                            VStack(spacing: 0) {
                                ForEach(others) { timer in
                                    if timer.id != others.first?.id { ThemeHairline() }
                                    TimerRow(store: store, timer: timer)
                                }
                            }
                            .themePanel(cornerRadius: 14, padding: 0)
                        }
                    }
                } else {
                    emptyState
                }
            }
            .padding(16)

            if let version = updater.availableVersion {
                updateBanner(version)
            }

            ThemeHairline()

            HStack {
                Text("Hold ⌥ while dragging for finer steps")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
                Spacer()
                Menu {
                    Button("Cancel All Timers") { store.cancelAll() }
                        .disabled(store.timers.isEmpty)
                    Toggle("Show Time in Menu Bar", isOn: $showTimeInMenuBar)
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
                    if updater.isAvailable {
                        Button("Check for Updates…") { updater.checkForUpdates() }
                            .disabled(!updater.canCheckForUpdates)
                    }
                    Button("Quit Menubar Timer", action: onQuit)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(Theme.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 340)
        .foregroundStyle(Theme.primary)
        .background(ThemeBackground(accent: Theme.accent(for: store.nextTimer, at: store.now)))
        .environment(\.colorScheme, .dark)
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

    /// Shown when the daily check found a new version, since Sparkle's own window could open unseen.
    private func updateBanner(_ version: String) -> some View {
        Button { updater.checkForUpdates() } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Theme.emphasis)
                Text("Version \(version) is available")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("Update…")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Theme.track, lineWidth: 6)
                    .frame(width: 60, height: 60)
                Image(systemName: "hourglass")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            VStack(spacing: 4) {
                Text("No timers running")
                    .font(.system(size: 15, weight: .semibold))
                Text("Drag the hourglass in the menu bar down to start one.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .themePanel()
    }
}

/// The soonest timer, shown large with a progress ring around the countdown.
private struct HeroTimer: View {
    @ObservedObject var store: TimerStore
    let timer: CountdownTimer

    var body: some View {
        let remaining = timer.remaining(at: store.now)
        let accent = Theme.accent(for: timer, at: store.now)
        HStack(alignment: .center, spacing: 16) {
            ProgressRing(progress: timer.progress(at: store.now), lineWidth: 8, color: accent)
                .frame(width: 104, height: 104)
                .overlay {
                    Text(formatCountdown(remaining))
                        .font(.system(size: remaining >= 3600 ? 19 : 25, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 14)
                }
                .contentShape(Circle())
                .onTapGesture { store.togglePause(timer.id) }
                .help(timer.isPaused ? "Click to resume" : "Click to pause")

            VStack(alignment: .leading, spacing: 5) {
                EditableTitle(title: timer.title, font: .system(size: 17, weight: .semibold)) {
                    store.setTitle(timer.id, $0)
                }

                Label(
                    timer.isPaused ? "Paused" : "Ends \(formatClockTime(timer.endDate))",
                    systemImage: timer.isPaused ? "pause.fill" : "bell"
                )
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)

                Label(
                    "\(formatDuration(timer.duration)) timer",
                    systemImage: "hourglass"
                )
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiary)

                HStack(spacing: 8) {
                    Button(timer.isPaused ? "Resume" : "Pause") { store.togglePause(timer.id) }
                    Button("Cancel") { store.cancel(timer.id) }
                }
                .buttonStyle(ThemeButtonStyle(verticalPadding: 4))
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .themePanel()
    }
}

/// A secondary timer: small ring, title, end time, countdown, cancel.
private struct TimerRow: View {
    @ObservedObject var store: TimerStore
    let timer: CountdownTimer

    var body: some View {
        HStack(spacing: 12) {
            ProgressRing(
                progress: timer.progress(at: store.now),
                lineWidth: 3,
                color: Theme.accent(for: timer, at: store.now)
            )
            .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 2) {
                EditableTitle(title: timer.title, font: .system(size: 13, weight: .medium)) {
                    store.setTitle(timer.id, $0)
                }
                Text(timer.isPaused ? "Paused" : "Ends \(formatClockTime(timer.endDate))")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }

            Spacer(minLength: 4)

            Text(formatCountdown(timer.remaining(at: store.now)))
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.emphasis)

            Button {
                store.togglePause(timer.id)
            } label: {
                Image(systemName: timer.isPaused ? "play.circle.fill" : "pause.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.tertiary)
            .help(timer.isPaused ? "Resume timer" : "Pause timer")

            Button {
                store.cancel(timer.id)
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.tertiary)
            .help("Cancel timer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

/// Countdown ring: full at the start, drains clockwise from 12 o'clock
/// so the remaining arc shows how much time is left.
private struct ProgressRing: View {
    /// Elapsed fraction, 0...1.
    let progress: Double
    let lineWidth: CGFloat
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: 1 - progress)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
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
                .foregroundStyle(title.isEmpty ? Theme.tertiary : Theme.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(isHovering ? 0.08 : 0))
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
