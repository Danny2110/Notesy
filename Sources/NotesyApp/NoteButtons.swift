import AppKit

/// What a button does when it is clicked.
public enum ButtonKind: String, Codable, CaseIterable, Sendable {
    /// Jump to a note by title, creating it if it does not exist yet.
    case note
    /// Open a URL: a web page, a file, or a `notesy://` address.
    case url
    /// Run one of the app's own commands.
    case command

    public var title: String {
        switch self {
        case .note: return "Open a Note"
        case .url: return "Open a URL"
        case .command: return "Run a Command"
        }
    }
}

/// The in-app actions a button may run. Raw values are stored in the library,
/// so renaming a case needs a migration; adding one does not.
public enum ButtonCommand: String, Codable, CaseIterable, Sendable {
    case newNote = "new-note"
    case newDrawing = "new-drawing"
    case newCanvas = "new-canvas"
    case featureCanvas = "feature-canvas"
    case quickSwitcher = "quick-switcher"
    case search = "search"
    case nextNote = "next-note"
    case previousNote = "previous-note"

    public var title: String {
        switch self {
        case .newNote: return "New Note"
        case .newDrawing: return "New Drawing"
        case .newCanvas: return "New Canvas"
        case .featureCanvas: return "Feature Canvas"
        case .quickSwitcher: return "Quick Switcher"
        case .search: return "Search Notes"
        case .nextNote: return "Next Note"
        case .previousNote: return "Previous Note"
        }
    }
}

/// A clickable button on a note page or on a canvas card.
///
/// Stored as plain data next to the note rather than as text, so a button can
/// never be half-typed, and so a canvas card can carry one too. Buttons on a
/// note page float: they keep their own position and size.
public struct NoteButton: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var kind: ButtonKind
    /// Note title, URL string or `ButtonCommand` raw value, depending on `kind`.
    public var target: String
    /// Top-left corner in page points (from the page's top-left). `nil` means
    /// the note has no placement yet, and the page picks a default.
    public var position: CanvasPoint?
    /// Width and height in points. `nil` means the default pill size.
    public var size: CanvasSize?
    /// `#RRGGBB` tint. `nil` follows the system accent colour.
    public var colorHex: String?

    public init(id: UUID = UUID(), title: String, kind: ButtonKind, target: String,
                position: CanvasPoint? = nil, size: CanvasSize? = nil, colorHex: String? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.target = target
        self.position = position
        self.size = size
        self.colorHex = colorHex
    }

    /// The size a button falls back to before it has been resized.
    public static let defaultSize = CGSize(width: 168, height: 34)

    /// The smallest and largest a dragged corner may make a button.
    public static let minimumSize = CGSize(width: 64, height: 26)
    public static let maximumSize = CGSize(width: 560, height: 140)

    private enum CodingKeys: String, CodingKey { case id, title, kind, target, position, size, colorHex }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? "Button"
        kind = ButtonKind(rawValue: try values.decodeIfPresent(String.self, forKey: .kind) ?? "") ?? .command
        target = try values.decodeIfPresent(String.self, forKey: .target) ?? ""
        position = try values.decodeIfPresent(CanvasPoint.self, forKey: .position)
        size = try values.decodeIfPresent(CanvasSize.self, forKey: .size)
        colorHex = try values.decodeIfPresent(String.self, forKey: .colorHex)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(kind.rawValue, forKey: .kind)
        try container.encode(target, forKey: .target)
        try container.encodeIfPresent(position, forKey: .position)
        try container.encodeIfPresent(size, forKey: .size)
        try container.encodeIfPresent(colorHex, forKey: .colorHex)
    }

    /// The size this button draws at, clamped to what a page can hold.
    public var resolvedSize: CGSize {
        let raw = CGSize(width: size?.width ?? Self.defaultSize.width,
                         height: size?.height ?? Self.defaultSize.height)
        return CGSize(width: min(max(raw.width, Self.minimumSize.width), Self.maximumSize.width),
                      height: min(max(raw.height, Self.minimumSize.height), Self.maximumSize.height))
    }

    /// One line for a tooltip or menu.
    public var subtitle: String {
        switch kind {
        case .note:
            return target.isEmpty ? "Opens a note" : "Opens “\(target)”"
        case .url:
            return target.isEmpty ? "Opens a URL" : target
        case .command:
            let command = ButtonCommand(rawValue: target)
            return command.map { "Runs \($0.title)" } ?? "Runs an unknown command"
        }
    }

    /// Turns what someone typed into a URL. `example.com` becomes
    /// `https://example.com`; anything that already carries a scheme is kept
    /// verbatim so the address is never rewritten into something the site
    /// does not recognise. That includes scheme-only forms such as
    /// `mailto:`, `about:`, `data:` and app deep links, not just `…://`.
    public static func normalizedURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isNewline) else { return nil }
        // An explicit `scheme://` (any scheme).
        let hasSlashScheme = trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*://",
                                           options: .regularExpression) != nil
        // Scheme-only forms: the well-known ones, plus any `name:value` where
        // the colon is not a host:port (a digit after the colon means a port).
        let hasOtherScheme = !hasSlashScheme && (
            trimmed.range(of: "^(mailto|tel|sms|notesy|file|notes|obsidian|slack|shortcuts|about|data|javascript|facetime|message|x-apple\\.systempreferences):",
                          options: [.regularExpression, .caseInsensitive]) != nil
            || trimmed.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:(?!//)[^0-9]",
                             options: .regularExpression) != nil
        )
        let candidate: String
        if hasSlashScheme || hasOtherScheme {
            candidate = trimmed
        } else if trimmed.hasPrefix("//") {
            candidate = "https:" + trimmed
        } else {
            candidate = "https://" + trimmed
        }
        guard let url = URL(string: candidate) else { return nil }
        // A bare word with a space is a typo, not a host.
        if let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            guard let host = url.host,
                  host.contains(".") || host == "localhost" || host == "127.0.0.1" else { return nil }
        }
        return url
    }
}

// MARK: - Colours

/// The named tints a button can wear. `hex == nil` follows the system accent,
/// so a button keeps matching the Mac it is on.
public struct ButtonColorOption: Sendable {
    public let name: String
    public let hex: String?
}

public enum NoteButtonColors {
    public static let palette: [ButtonColorOption] = [
        ButtonColorOption(name: "Accent", hex: nil),
        ButtonColorOption(name: "Red", hex: "#E5484D"),
        ButtonColorOption(name: "Orange", hex: "#F76B15"),
        ButtonColorOption(name: "Yellow", hex: "#E2A03F"),
        ButtonColorOption(name: "Green", hex: "#30A46C"),
        ButtonColorOption(name: "Blue", hex: "#3E63DD"),
        ButtonColorOption(name: "Purple", hex: "#8E4EC6"),
        ButtonColorOption(name: "Graphite", hex: "#6B6B70")
    ]

    /// The tint a button draws with. Accent follows the system setting.
    public static func color(forHex hex: String?) -> NSColor {
        guard let hex, let color = NSColor(hexString: hex) else { return .controlAccentColor }
        return color
    }

    public static func hex(from color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        let red = Int((rgb.redComponent * 255).rounded())
        let green = Int((rgb.greenComponent * 255).rounded())
        let blue = Int((rgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    /// Mixes two colours by `fraction` in sRGB. `NSColor.blended` is unreliable
    /// on dynamic/catalog colours, and the label ink has to be predictable.
    public static func blend(_ base: NSColor, with other: NSColor, fraction: CGFloat) -> NSColor {
        guard let a = base.usingColorSpace(.sRGB), let b = other.usingColorSpace(.sRGB) else { return base }
        let f = min(max(fraction, 0), 1)
        return NSColor(srgbRed: a.redComponent * (1 - f) + b.redComponent * f,
                       green: a.greenComponent * (1 - f) + b.greenComponent * f,
                       blue: a.blueComponent * (1 - f) + b.blueComponent * f,
                       alpha: 1)
    }

    /// Readable text and icon colour over the tinted fill in the current
    /// appearance: darker in light mode, lighter in dark mode.
    public static func contentColor(for base: NSColor, appearance: NSAppearance?) -> NSColor {
        guard let rgb = base.usingColorSpace(.sRGB) else { return .labelColor }
        let dark = appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let f: CGFloat = dark ? 0.55 : 0.52
        if dark {
            return NSColor(srgbRed: rgb.redComponent + (1 - rgb.redComponent) * f,
                           green: rgb.greenComponent + (1 - rgb.greenComponent) * f,
                           blue: rgb.blueComponent + (1 - rgb.blueComponent) * f,
                           alpha: 1)
        }
        return NSColor(srgbRed: rgb.redComponent * (1 - f),
                       green: rgb.greenComponent * (1 - f),
                       blue: rgb.blueComponent * (1 - f),
                       alpha: 1)
    }

    public static func fillColor(for tint: NSColor, appearance: NSAppearance?) -> NSColor {
        let dark = appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return tint.withAlphaComponent(dark ? 0.30 : 0.16)
    }

    public static func borderColor(for tint: NSColor) -> NSColor {
        tint.withAlphaComponent(0.55)
    }

    /// A menu of named tints plus the current custom colour, so the checkmark
    /// lands on the right row even after a custom pick.
    public static func menu(currentHex: String?,
                            action: Selector,
                            target: AnyObject,
                            customAction: Selector? = nil) -> NSMenu {
        let menu = NSMenu()
        for option in palette {
            let item = NSMenuItem(title: option.name, action: action, keyEquivalent: "")
            item.target = target
            item.representedObject = option.hex ?? NSNull()
            item.state = option.hex == currentHex ? .on : .off
            item.image = swatch(for: color(forHex: option.hex))
            menu.addItem(item)
        }
        if let customAction {
            menu.addItem(.separator())
            let custom = NSMenuItem(title: "Custom…", action: customAction, keyEquivalent: "")
            custom.target = target
            menu.addItem(custom)
        }
        return menu
    }

    public static func swatch(forHex hex: String?) -> NSImage {
        swatch(for: color(forHex: hex))
    }

    private static func swatch(for color: NSColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 12, height: 12))
        image.lockFocus()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 10, height: 10)).fill()
        image.unlockFocus()
        return image
    }
}

extension NSColor {
    /// `#RRGGBB` (the `#` is optional). Returns nil for anything else.
    convenience init?(hexString: String) {
        var text = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                  green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255,
                  alpha: 1)
    }
}

extension NSImage {
    /// A copy of a template symbol drawn in one colour, for custom-drawn views.
    func tinted(_ color: NSColor) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        color.set()
        rect.fill(using: .sourceAtop)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }
}

// MARK: - Floating button

/// One button floating on a note page: click to run, drag to move, pull the
/// bottom-right corner to resize, right-click for edit / colour / remove.
@MainActor
final class NoteButtonChipView: NSView {
    /// The data behind this chip. The workspace owns persistence; the chip only
    /// reports what the pointer did.
    var button: NoteButton {
        didSet { needsDisplay = true }
    }
    /// Resolved tint: the named colour, or the system accent for `nil`.
    var tint: NSColor {
        didSet { needsDisplay = true }
    }
    /// Opaque paper under the tint. Without it the note's own text shows
    /// through the pill and the label competes with the words behind it.
    var background: NSColor {
        didSet { needsDisplay = true }
    }

    var onActivate: (() -> Void)?
    var onEdit: (() -> Void)?
    var onRemove: (() -> Void)?
    /// Right-click menu, built by the workspace so the colour list is live.
    var menuProvider: (() -> NSMenu?)?

    /// Called when a drag ends, with the new frame in page coordinates.
    var onCommit: ((NSRect) -> Void)?

    private var dragStart: NSPoint?
    private var dragOrigin: NSRect?
    private var resizing = false
    private var moved = false

    /// Corner grip size, in points.
    private static let grip: CGFloat = 16

    init(button: NoteButton, tint: NSColor, background: NSColor) {
        self.button = button
        self.tint = tint
        self.background = background
        super.init(frame: .zero)
        focusRingType = .none
        setAccessibilityRole(.button)
        setAccessibilityLabel("Button \(button.title)")
        toolTip = "\(button.subtitle). Drag to move, pull the corner to resize."
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(button:tint:background:)") }

    /// Top-down page coordinates, like the page itself.
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    /// The colour the pill actually looks like once the tint sits on the paper,
    /// used to pick readable label ink.
    private var visibleBase: NSColor {
        NoteButtonColors.blend(background, with: tint, fraction: 0.18)
    }

    private var contentColor: NSColor {
        NoteButtonColors.contentColor(for: visibleBase, appearance: effectiveAppearance)
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = min(bounds.height / 2, 22)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
                                xRadius: radius, yRadius: radius)
        background.setFill()
        path.fill()
        NoteButtonColors.fillColor(for: tint, appearance: effectiveAppearance).setFill()
        path.fill()
        NoteButtonColors.borderColor(for: tint).setStroke()
        path.lineWidth = 1
        path.stroke()

        let color = contentColor
        // Icon + label, centred as one unit, clipped with an ellipsis.
        let font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        let icon = NSImage(systemSymbolName: symbolName,
                           accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold))?
            .tinted(color)
        let iconSize = NSSize(width: 14, height: 14)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let text = button.title as NSString
        let available = max(0, bounds.width - 24 - (icon == nil ? 0 : iconSize.width + 6))
        var textSize = text.size(withAttributes: attributes)
        textSize.width = min(textSize.width, available)
        let total = textSize.width + (icon == nil ? 0 : iconSize.width + 6)
        var x = max(10, (bounds.width - total) / 2)
        if let icon {
            icon.draw(in: NSRect(x: x, y: (bounds.height - iconSize.height) / 2,
                                 width: iconSize.width, height: iconSize.height))
            x += iconSize.width + 6
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        var textAttributes = attributes
        textAttributes[.paragraphStyle] = paragraph
        text.draw(in: NSRect(x: x, y: (bounds.height - textSize.height) / 2,
                             width: max(0, available), height: textSize.height),
                  withAttributes: textAttributes)

        // A faint corner grip: the only hint that the button can be resized.
        if bounds.width > 90, bounds.height > 30 {
            let grip = NSBezierPath()
            let base = NSPoint(x: bounds.maxX - 7, y: bounds.maxY - 7)
            for offset: CGFloat in [0, 4] {
                grip.move(to: NSPoint(x: base.x - 6 + offset, y: base.y))
                grip.line(to: NSPoint(x: base.x, y: base.y - 6 + offset))
            }
            grip.lineWidth = 1.2
            grip.lineCapStyle = .round
            color.withAlphaComponent(0.35).setStroke()
            grip.stroke()
        }
    }

    private var symbolName: String {
        switch button.kind {
        case .note: return "note.text"
        case .url: return "link"
        case .command: return "bolt"
        }
    }

    // MARK: - Pointer

    private var cornerRect: NSRect {
        NSRect(x: bounds.maxX - Self.grip, y: bounds.maxY - Self.grip,
               width: Self.grip, height: Self.grip)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
        addCursorRect(cornerRect, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        resizing = cornerRect.contains(point)
        dragStart = point
        dragOrigin = frame
        moved = false
        window?.makeFirstResponder(self)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart, let dragOrigin, let parent = superview else { return }
        let point = convert(event.locationInWindow, from: nil)
        let dx = point.x - dragStart.x
        let dy = point.y - dragStart.y
        if abs(dx) > 2 || abs(dy) > 2 { moved = true }
        if resizing {
            let size = CGSize(
                width: min(max(dragOrigin.width + dx, NoteButton.minimumSize.width), NoteButton.maximumSize.width),
                height: min(max(dragOrigin.height + dy, NoteButton.minimumSize.height), NoteButton.maximumSize.height)
            )
            frame = NSRect(x: dragOrigin.minX, y: dragOrigin.minY, width: size.width, height: size.height)
        } else {
            NSCursor.closedHand.set()
            var origin = NSPoint(x: dragOrigin.minX + dx, y: dragOrigin.minY + dy)
            origin.x = min(max(0, origin.x), max(0, parent.bounds.width - frame.width))
            origin.y = min(max(0, origin.y), max(0, parent.bounds.height - frame.height))
            frame.origin = origin
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragStart = nil
            dragOrigin = nil
            NSCursor.openHand.set()
        }
        if moved {
            onCommit?(frame)
        } else if !resizing {
            onActivate?()
        }
        moved = false
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        menuProvider?()
    }

    override func rightMouseDown(with event: NSEvent) {
        // Select on right-click, then show the menu, so the action lands on
        // the button under the pointer even if it was not focused.
        window?.makeFirstResponder(self)
        super.rightMouseDown(with: event)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: - Debug seams

    /// Presses the button through the real pointer path (down + up in the
    /// middle), without posting events to the system.
    func debugClick() {
        guard let window else { return }
        let point = convert(NSPoint(x: bounds.midX, y: bounds.midY), to: nil)
        guard let down = NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
                                            timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                            eventNumber: 0, clickCount: 1, pressure: 1),
              let up = NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [],
                                          timestamp: 0.05, windowNumber: window.windowNumber, context: nil,
                                          eventNumber: 1, clickCount: 1, pressure: 0) else { return }
        mouseDown(with: down)
        mouseUp(with: up)
    }

    /// Drags the button by a delta through the real pointer path, then resizes
    /// it by another delta from its bottom-right corner.
    func debugDrag(by delta: CGSize, resizeBy growth: CGSize) {
        guard let window else { return }
        func event(_ type: NSEvent.EventType, at point: NSPoint, number: Int) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: convert(point, to: nil), modifierFlags: [],
                               timestamp: 0, windowNumber: window.windowNumber, context: nil,
                               eventNumber: number, clickCount: 1, pressure: 1)
        }
        let start = NSPoint(x: bounds.midX, y: bounds.midY)
        if let down = event(.leftMouseDown, at: start, number: 0),
           let dragged = event(.leftMouseDragged, at: NSPoint(x: start.x + delta.width, y: start.y + delta.height), number: 1),
           let up = event(.leftMouseUp, at: NSPoint(x: start.x + delta.width, y: start.y + delta.height), number: 2) {
            mouseDown(with: down)
            mouseDragged(with: dragged)
            mouseUp(with: up)
        }
        // Now the corner: down inside the grip, drag outward, release.
        let corner = NSPoint(x: bounds.maxX - 4, y: bounds.maxY - 4)
        let target = NSPoint(x: corner.x + growth.width, y: corner.y + growth.height)
        if let down = event(.leftMouseDown, at: corner, number: 3),
           let dragged = event(.leftMouseDragged, at: target, number: 4),
           let up = event(.leftMouseUp, at: target, number: 5) {
            mouseDown(with: down)
            mouseDragged(with: dragged)
            mouseUp(with: up)
        }
    }
}

// MARK: - Editor

/// A small dialog for creating or editing a `NoteButton`.
///
/// Three buttons when editing (Save / Cancel / Remove), two when adding.
@MainActor
final class NoteButtonEditor {
    enum Outcome {
        case save(NoteButton)
        case remove
        case cancel
    }

    private let alert = NSAlert()
    private let labelField = NSTextField(string: "")
    private let kindPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let targetField = NSTextField(string: "")
    private let commandPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let colorPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 138))
    private let existing: NoteButton?

    init(button: NoteButton?) {
        existing = button
        build()
    }

    private var kind: ButtonKind {
        let index = kindPopup.indexOfSelectedItem
        guard ButtonKind.allCases.indices.contains(index) else { return .note }
        return ButtonKind.allCases[index]
    }

    private var selectedColorHex: String? {
        let index = colorPopup.indexOfSelectedItem
        guard NoteButtonColors.palette.indices.contains(index) else { return nil }
        return NoteButtonColors.palette[index].hex
    }

    private func build() {
        alert.messageText = existing == nil ? "New Button" : "Edit Button"
        alert.informativeText = "The button floats on the page. Drag it anywhere, pull its bottom-right corner to resize it, and right-click for colour."
        alert.addButton(withTitle: existing == nil ? "Add" : "Save")
        alert.addButton(withTitle: "Cancel")
        if existing != nil { alert.addButton(withTitle: "Remove") }
        alert.accessoryView = accessory

        labelField.placeholderString = "Label"
        labelField.frame = NSRect(x: 12, y: 104, width: 336, height: 24)

        for kind in ButtonKind.allCases {
            kindPopup.addItem(withTitle: kind.title)
        }
        kindPopup.target = self
        kindPopup.action = #selector(kindChanged)
        kindPopup.frame = NSRect(x: 12, y: 72, width: 336, height: 24)

        targetField.placeholderString = "Note title or address"
        targetField.frame = NSRect(x: 12, y: 36, width: 336, height: 24)
        commandPopup.frame = targetField.frame
        commandPopup.isHidden = true
        for command in ButtonCommand.allCases {
            commandPopup.addItem(withTitle: command.title)
            commandPopup.lastItem?.representedObject = command.rawValue
        }
        commandPopup.selectItem(at: 0)

        for option in NoteButtonColors.palette {
            colorPopup.addItem(withTitle: option.name)
            colorPopup.lastItem?.image = NoteButtonColors.swatch(forHex: option.hex)
        }
        colorPopup.frame = NSRect(x: 12, y: 4, width: 336, height: 24)

        accessory.addSubview(labelField)
        accessory.addSubview(kindPopup)
        accessory.addSubview(targetField)
        accessory.addSubview(commandPopup)
        accessory.addSubview(colorPopup)

        if let existing {
            labelField.stringValue = existing.title
            kindPopup.selectItem(at: ButtonKind.allCases.firstIndex(of: existing.kind) ?? 0)
            if existing.kind == .command {
                let index = ButtonCommand.allCases.firstIndex { $0.rawValue == existing.target }
                if let index { commandPopup.selectItem(at: index) }
            } else {
                targetField.stringValue = existing.target
            }
            if let hex = existing.colorHex,
               let index = NoteButtonColors.palette.firstIndex(where: { $0.hex == hex }) {
                colorPopup.selectItem(at: index)
            } else if existing.colorHex != nil {
                // A custom colour keeps its own chip at the end of the list.
                colorPopup.addItem(withTitle: "Custom")
                colorPopup.lastItem?.image = NoteButtonColors.swatch(forHex: existing.colorHex)
                colorPopup.selectItem(at: colorPopup.numberOfItems - 1)
            }
        }
        kindChanged()
        alert.window.initialFirstResponder = labelField
    }

    @objc private func kindChanged() {
        switch kind {
        case .note:
            targetField.placeholderString = "Note title"
            targetField.isHidden = false
            commandPopup.isHidden = true
        case .url:
            targetField.placeholderString = "example.com or https://example.com"
            targetField.isHidden = false
            commandPopup.isHidden = true
        case .command:
            targetField.isHidden = true
            commandPopup.isHidden = false
        }
    }

    func run() -> Outcome {
        while true {
            let response = alert.runModal()
            if response == .alertThirdButtonReturn, existing != nil { return .remove }
            guard response == .alertFirstButtonReturn else { return .cancel }

            let title = labelField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty {
                complain("Give the button a label.", field: labelField)
                continue
            }
            // Layout and colour survive an edit; only the action is rewritten.
            var button = existing ?? NoteButton(title: title, kind: .note, target: "")
            button.title = title
            button.kind = kind
            if colorPopup.indexOfSelectedItem < NoteButtonColors.palette.count {
                button.colorHex = selectedColorHex
            }
            switch kind {
            case .note:
                let target = targetField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if target.isEmpty {
                    complain("Type the title of the note this button should open.", field: targetField)
                    continue
                }
                button.target = target
            case .url:
                let raw = targetField.stringValue
                guard let url = NoteButton.normalizedURL(raw) else {
                    complain("That doesn't look like an address. Try example.com or https://example.com.", field: targetField)
                    continue
                }
                button.target = url.absoluteString
            case .command:
                let index = commandPopup.indexOfSelectedItem
                guard ButtonCommand.allCases.indices.contains(index) else {
                    complain("Pick a command for this button.", field: nil)
                    continue
                }
                button.target = ButtonCommand.allCases[index].rawValue
            }
            return .save(button)
        }
    }

    private func complain(_ message: String, field: NSTextField?) {
        let problem = NSAlert()
        problem.messageText = "Check the Button"
        problem.informativeText = message
        problem.addButton(withTitle: "OK")
        problem.runModal()
        if let field {
            alert.window.makeFirstResponder(field)
        }
    }
}
