import AppKit
import Sparkle

/// Sparkle-backed updater.
///
/// Checks are user-initiated only: the app never polls GitHub on launch, the
/// updater runs when the member picks "Check for Updates…" from the app menu or
/// the button in Settings. Sparkle verifies each update twice — an EdDSA
/// signature on the archive with the key in `SUPublicEDKey`, and the Apple code
/// signature of the replacement bundle — then swaps the whole `.app` and
/// relaunches it.
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate {
    static let shared = Updater()

    private var controller: SPUStandardUpdaterController!

    private override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true,
                                                  updaterDelegate: self,
                                                  userDriverDelegate: nil)
        let updater = controller.updater
        updater.automaticallyChecksForUpdates = false
        updater.automaticallyDownloadsUpdates = false
    }

    /// Test hook: `CANVASNOTES_UPDATE_FEED` points the check at another
    /// appcast, so a newer release can be exercised without publishing one.
    func feedURLString(for updater: SPUUpdater) -> String? {
        ProcessInfo.processInfo.environment["CANVASNOTES_UPDATE_FEED"]
    }

    private var feedURL: URL? {
        if let override = feedURLString(for: controller.updater),
           let url = URL(string: override) {
            return url
        }
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String else { return nil }
        return URL(string: raw)
    }

    /// Runs a check and hands the result to Sparkle's own window.
    func check(presenting window: NSWindow? = nil) {
        // Sparkle's window is app-modal; bring Notesy forward first so it isn't
        // opened behind whatever the member was using.
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)

        guard let feed = feedURL else {
            controller.checkForUpdates(nil)
            return
        }
        // Sparkle reports an unreachable feed as a bare "Update Error!". Reach
        // the feed first so an offline Mac gets an answer that says so.
        Task { [weak self] in
            if let message = await Self.unreachableReason(for: feed) {
                self?.presentUnreachable(message, over: window)
            } else {
                self?.controller.checkForUpdates(nil)
            }
        }
    }

    private static func unreachableReason(for feed: URL) async -> String? {
        var request = URLRequest(url: feed)
        request.timeoutInterval = 10
        request.setValue("Notesy/\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0")",
                         forHTTPHeaderField: "User-Agent")
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return "GitHub sent an answer Notesy couldn't read." }
            if (200..<300).contains(http.statusCode) { return nil }
            if http.statusCode == 404 { return "The update feed isn't published yet." }
            return "GitHub replied with status \(http.statusCode)."
        } catch {
            return "Notesy couldn't reach GitHub."
        }
    }

    private func presentUnreachable(_ reason: String, over window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = "Couldn't check for updates"
        alert.informativeText = "\(reason) Check your internet connection and try again."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        if let window, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
