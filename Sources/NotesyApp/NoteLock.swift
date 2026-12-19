import AppKit
import LocalAuthentication

/// Per-note lock.
///
/// The library is already encrypted at rest, so a note lock guards the smaller
/// thing: the person standing behind you while the Mac is open. A locked note
/// shows its title and nothing else, and unlocking asks for Touch ID or the
/// account password — the same check the system uses for its own prompts.
enum NoteLock {
    /// Words on the card that covers a locked note.
    static let title = "This note is locked"
    static let subtitle = "Unlock with Touch ID or your Mac password to read and edit it."

    /// Whether this Mac can ask at all. A Mac with no password and no Touch ID
    /// cannot protect anything, and pretending otherwise would be worse.
    static func canAuthenticate() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Asks for Touch ID or the account password. `true` when the member proved
    /// who they are.
    @MainActor
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                  localizedReason: reason)) ?? false
    }

    /// Menu wording: the verb that will happen next.
    static func actionTitle(forLocked locked: Bool) -> String {
        locked ? "Unlock Note…" : "Lock Note…"
    }
}

/// The card that stands in for a locked note's text: the title stays, the body
/// does not, and there is one way forward.
@MainActor
final class NoteLockCard: NSView {
    var onUnlock: (() -> Void)?

    private let icon = NSImageView()
    private let heading = NSTextField(labelWithString: NoteLock.title)
    private let detail = NSTextField(labelWithString: NoteLock.subtitle)
    private let unlockButton = NSButton(title: "Unlock", target: nil, action: nil)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.borderWidth = 0.5

        icon.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 26, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor

        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        heading.alignment = .center
        detail.font = .systemFont(ofSize: 11.5)
        detail.textColor = .secondaryLabelColor
        detail.alignment = .center
        detail.lineBreakMode = .byWordWrapping
        detail.maximumNumberOfLines = 2

        unlockButton.bezelStyle = .rounded
        unlockButton.target = self
        unlockButton.action = #selector(unlock)
        unlockButton.keyEquivalent = "\r"
        unlockButton.setAccessibilityLabel("Unlock note")

        for view in [icon, heading, detail, unlockButton] { addSubview(view) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(NoteLock.title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let width = min(bounds.width - 40, 320)
        let x = (bounds.width - width) / 2
        let middle = bounds.midY
        icon.frame = NSRect(x: bounds.midX - 16, y: middle + 44, width: 32, height: 32)
        heading.frame = NSRect(x: x, y: middle + 18, width: width, height: 20)
        detail.frame = NSRect(x: x, y: middle - 22, width: width, height: 34)
        unlockButton.frame = NSRect(x: bounds.midX - 48, y: middle - 62, width: 96, height: 28)
    }

    /// Colors follow the page, so the card never reads as a hole in the paper.
    func apply(background: NSColor, border: NSColor) {
        layer?.backgroundColor = background.cgColor
        layer?.borderColor = border.cgColor
    }

    @objc private func unlock() { onUnlock?() }
}
