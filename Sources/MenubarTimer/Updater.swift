import AppKit
import Combine
import Sparkle

/// Sparkle auto-updates. Checks daily against the appcast on the project's GitHub Pages site
/// (SUFeedURL in Info.plist) and installs only updates signed with the project's EdDSA key.
final class Updater: ObservableObject {
    static let shared = Updater()

    @Published private(set) var canCheckForUpdates = false
    /// A version the daily check found that hasn't been looked at yet. The app lives in the menu bar, so
    /// Sparkle's window could open unseen behind other apps; the popover shows a banner instead.
    @Published private(set) var availableVersion: String?

    private let controller: SPUStandardUpdaterController?
    private let reminders = GentleReminders()
    private var observation: NSKeyValueObservation?

    private init() {
        // `swift run` has no bundle, and builds run from .build never update either.
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil,
              !Bundle.main.bundlePath.contains("/.build/") else {
            controller = nil
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: reminders)
        self.controller = controller
        reminders.onChange = { [weak self] version in
            DispatchQueue.main.async { self?.availableVersion = version }
        }
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
            let can = updater.canCheckForUpdates
            DispatchQueue.main.async { self?.canCheckForUpdates = can }
        }
    }

    var isAvailable: Bool { controller != nil }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    /// Checks now, or brings up the update a scheduled check already found.
    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
}

/// Sparkle's "gentle reminders" for background apps: when a scheduled check finds an update and the app
/// isn't in front, Sparkle leaves showing it to us and the popover shows a banner.
private final class GentleReminders: NSObject, SPUStandardUserDriverDelegate {
    var onChange: ((String?) -> Void)?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !state.userInitiated { onChange?(update.displayVersionString) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { onChange?(nil) }

    func standardUserDriverWillFinishUpdateSession() { onChange?(nil) }
}
