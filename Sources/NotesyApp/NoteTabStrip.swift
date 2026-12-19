import AppKit

/// Tab order bookkeeping, kept apart from the views so the rules can be tested
/// without a window. A tab is a note id; the active tab is the note on screen.
///
/// The rules are browser rules: selecting a note from the list *navigates* the
/// active tab, ⌘-click (or the "+" button / ⌘T) opens a tab, and closing the
/// active tab steps to its right neighbour before its left one.
struct NoteTabs: Equatable {
    private(set) var ids: [UUID] = []
    private(set) var activeID: UUID?
    /// Recently closed tabs, oldest first, for Reopen Closed Tab (⇧⌘T).
    private(set) var closed: [UUID] = []

    init(ids: [UUID] = [], activeID: UUID? = nil) {
        self.ids = ids
        self.activeID = activeID
    }

    var count: Int { ids.count }
    var activeIndex: Int? { activeID.flatMap { ids.firstIndex(of: $0) } }

    func contains(_ id: UUID) -> Bool { ids.contains(id) }

    /// Shows `id`. An already-open note is simply activated; otherwise a plain
    /// selection navigates the active tab and `newTab` grows the strip.
    mutating func activate(_ id: UUID, newTab: Bool = false) {
        if ids.contains(id) {
            activeID = id
            return
        }
        if newTab || ids.isEmpty {
            if newTab, let active = activeID, let index = ids.firstIndex(of: active) {
                // A new tab lands beside the one it was opened from, the way a
                // browser orders ⌘-clicked links.
                self.ids.insert(id, at: index + 1)
            } else {
                self.ids.append(id)
            }
        } else if let active = activeID, let index = ids.firstIndex(of: active) {
            self.ids[index] = id
        } else {
            self.ids.append(id)
        }
        activeID = id
    }

    /// Removes a tab and returns the note to select next. Closing a background
    /// tab leaves the active note alone; closing the active one steps right,
    /// then left, and finally leaves nothing open.
    @discardableResult
    mutating func close(_ id: UUID) -> UUID? {
        guard let index = ids.firstIndex(of: id) else { return activeID }
        ids.remove(at: index)
        if !closed.contains(id) { closed.append(id) }
        guard activeID == id else { return activeID }
        guard !ids.isEmpty else {
            activeID = nil
            return nil
        }
        let next = ids[min(index, ids.count - 1)]
        activeID = next
        return next
    }

    /// Keeps one tab and forgets the rest, remembering them for ⇧⌘T.
    mutating func closeOthers(keeping id: UUID) {
        guard ids.contains(id) else { return }
        for other in ids where other != id {
            if !closed.contains(other) { closed.append(other) }
        }
        ids = [id]
        activeID = id
    }

    /// ⇧⌘T. Returns the note to show, or nil when nothing valid is remembered.
    mutating func reopenLastClosed(where valid: (UUID) -> Bool) -> UUID? {
        while let id = closed.popLast() {
            guard valid(id) else { continue }
            if ids.contains(id) {
                activeID = id
                return id
            }
            if let active = activeID, let index = ids.firstIndex(of: active) {
                self.ids.insert(id, at: index + 1)
            } else {
                self.ids.append(id)
            }
            activeID = id
            return id
        }
        return nil
    }

    /// Drops tabs whose note no longer exists or was trashed. The active tab
    /// falls back to the first open one rather than pointing at nothing.
    mutating func prune(where valid: (UUID) -> Bool) {
        ids.removeAll { !valid($0) }
        closed.removeAll { !valid($0) }
        if let activeID, !ids.contains(activeID) {
            self.activeID = ids.first
        }
    }

    func nextID() -> UUID? {
        guard !ids.isEmpty else { return nil }
        guard let index = activeIndex else { return ids.first }
        return ids[(index + 1) % ids.count]
    }

    func previousID() -> UUID? {
        guard !ids.isEmpty else { return nil }
        guard let index = activeIndex else { return ids.last }
        return ids[(index - 1 + ids.count) % ids.count]
    }

    mutating func select(id: UUID?) { activeID = id }
}

/// One browser-style tab: title, optional note-colour dot, and a close button
/// that appears on hover (and stays for the active tab).
@MainActor
final class NoteTabItemView: NSView, NSDraggingSource {
    let noteID: UUID

    var title: String {
        didSet { applyTitle() }
    }

    var isActive: Bool {
        didSet { applyState(animated: true) }
    }

    var dotColor: NSColor? {
        didSet { applyDot() }
    }

    var theme: NotesyTheme {
        didSet { applyTheme() }
    }

    /// Tabs with a sibling offer "Close Other Tabs" in their context menu.
    var hasOtherTabs = false

    var onSelect: (() -> Void)?
    var onClose: (() -> Void)?
    var onCloseOthers: (() -> Void)?
    var onOpenInNewWindow: (() -> Void)?

    private let fillLayer = CALayer()
    private let accentLayer = CALayer()
    private let dotLayer = CALayer()
    private let titleLabel = NSTextField(labelWithString: "")
    private let closeButton = NSButton()
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    private static let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    static let tabHeight: CGFloat = 30
    private static let closeSize: CGFloat = 16

    init(noteID: UUID, title: String, theme: NotesyTheme,
         isActive: Bool, dotColor: NSColor?) {
        self.noteID = noteID
        self.title = title
        self.theme = theme
        self.isActive = isActive
        self.dotColor = dotColor
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false

        fillLayer.cornerRadius = 9
        fillLayer.masksToBounds = true
        layer?.addSublayer(fillLayer)

        // A 2 pt accent line under the active tab: the browser's "you are here".
        accentLayer.cornerRadius = 1
        accentLayer.masksToBounds = true
        layer?.addSublayer(accentLayer)

        dotLayer.cornerRadius = 3.5
        dotLayer.masksToBounds = true
        layer?.addSublayer(dotLayer)

        titleLabel.font = Self.font
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.usesSingleLineMode = true
        titleLabel.cell?.truncatesLastVisibleLine = true
        titleLabel.isEditable = false
        titleLabel.isSelectable = false
        titleLabel.isBezeled = false
        titleLabel.drawsBackground = false
        titleLabel.maximumNumberOfLines = 1
        addSubview(titleLabel)

        closeButton.bezelStyle = .inline
        closeButton.isBordered = false
        closeButton.focusRingType = .none
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close tab")
        closeButton.imageScaling = .scaleProportionallyDown
        closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
        closeButton.toolTip = "Close Tab"
        closeButton.setAccessibilityLabel("Close tab")
        closeButton.target = self
        closeButton.action = #selector(closeTapped)
        addSubview(closeButton)

        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        applyTitle()
        applyTheme()
        applyDot()
        applyState(animated: false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Use init(noteID:...)") }

    override var isFlipped: Bool { true }

    /// Width follows the title, clamped so a long title cannot push the strip
    /// off screen and a short one is still a comfortable click target.
    var preferredWidth: CGFloat {
        let dotSpace: CGFloat = dotColor == nil ? 0 : 14
        let text = (title.isEmpty ? "Untitled" : title) as NSString
        let textWidth = min(160, text.size(withAttributes: [.font: Self.font]).width)
        return min(220, max(96, 11 + dotSpace + textWidth + 8 + Self.closeSize + 7))
    }

    override func layout() {
        super.layout()
        fillLayer.frame = bounds
        accentLayer.frame = NSRect(x: 9, y: bounds.height - 3, width: max(0, bounds.width - 18), height: 2)

        let dotSize: CGFloat = 7
        var x: CGFloat = 11
        if dotColor != nil {
            dotLayer.frame = NSRect(x: x, y: (bounds.height - dotSize) / 2,
                                    width: dotSize, height: dotSize)
            x += dotSize + 7
        } else {
            dotLayer.frame = .zero
        }
        closeButton.frame = NSRect(x: bounds.width - Self.closeSize - 7,
                                   y: (bounds.height - Self.closeSize) / 2,
                                   width: Self.closeSize, height: Self.closeSize)
        titleLabel.frame = NSRect(x: x, y: (bounds.height - 17) / 2,
                                  width: max(0, closeButton.frame.minX - 6 - x), height: 17)
    }

    // MARK: - Appearance

    private func applyTitle() {
        let shown = title.isEmpty ? "Untitled" : title
        titleLabel.stringValue = shown
        toolTip = shown
        setAccessibilityLabel("Note tab: \(shown)")
        needsLayout = true
    }

    private func applyDot() {
        if let dotColor {
            dotLayer.isHidden = false
            dotLayer.backgroundColor = dotColor.cgColor
        } else {
            dotLayer.isHidden = true
        }
        needsLayout = true
    }

    private func applyTheme() {
        titleLabel.font = Self.font
        closeButton.contentTintColor = theme.textSecondary
        dotLayer.backgroundColor = dotColor?.cgColor
        applyState(animated: false)
    }

    private func applyState(animated: Bool) {
        let fill: NSColor
        if isActive {
            fill = theme.contentBackground
        } else if isHovered {
            fill = theme.textPrimary.withAlphaComponent(0.07)
        } else {
            fill = .clear
        }
        let border = isActive ? theme.borderColor.withAlphaComponent(0.8) : NSColor.clear
        let titleColor = isActive ? theme.textPrimary : theme.textSecondary

        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.14 : 0)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        fillLayer.backgroundColor = fill.cgColor
        fillLayer.borderWidth = isActive ? 0.5 : 0
        fillLayer.borderColor = border.cgColor
        accentLayer.backgroundColor = theme.accentColor.cgColor
        accentLayer.opacity = isActive ? 1 : 0
        CATransaction.commit()

        titleLabel.textColor = titleColor
        // The close cross appears on hover and stays for the active tab, so the
        // tab you are on always has a visible way out.
        closeButton.isHidden = !(isHovered || isActive)
    }

    // MARK: - Events

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef { removeTrackingArea(trackingAreaRef) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard !isHovered else { return }
        isHovered = true
        applyState(animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        guard isHovered else { return }
        isHovered = false
        applyState(animated: true)
    }

    override func mouseDown(with event: NSEvent) {
        // Preserve a normal click, but let a deliberate drag tear this note
        // off into its own window when released outside the source window.
        let start = convert(event.locationInWindow, from: nil)
        var current = event
        var didDrag = false
        while true {
            guard let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else { break }
            current = next
            let point = convert(next.locationInWindow, from: nil)
            if next.type == .leftMouseUp { break }
            if hypot(point.x - start.x, point.y - start.y) >= 5 {
                didDrag = true
                break
            }
        }
        guard didDrag else { onSelect?(); return }

        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(noteID.uuidString, forType: NotesWorkspaceView.noteDragType)
        let image = NSImage(size: bounds.size)
        if let rep = bitmapImageRepForCachingDisplay(in: bounds) {
            cacheDisplay(in: bounds, to: rep)
            image.addRepresentation(rep)
        }
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        draggingItem.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [draggingItem], event: current, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        guard let window, !window.frame.contains(screenPoint) else { return }
        onOpenInNewWindow?()
    }

    /// Middle-click closes a tab, the way a browser does.
    override func otherMouseDown(with event: NSEvent) {
        if event.buttonNumber == 2 {
            onClose?()
        } else {
            super.otherMouseDown(with: event)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        guard !isHidden, alphaValue > 0, bounds.contains(localPoint) else { return nil }
        if !closeButton.isHidden, closeButton.frame.contains(localPoint) { return closeButton }
        // Labels and dots are decoration: every click outside the close cross
        // belongs to the tab itself.
        return self
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let close = NSMenuItem(title: "Close Tab", action: #selector(closeFromMenu), keyEquivalent: "")
        close.target = self
        menu.addItem(close)
        if hasOtherTabs {
            let closeOthers = NSMenuItem(title: "Close Other Tabs", action: #selector(closeOthersFromMenu), keyEquivalent: "")
            closeOthers.target = self
            menu.addItem(closeOthers)
        }
        return menu
    }

    @objc private func closeTapped() { onClose?() }
    @objc private func closeFromMenu() { onClose?() }
    @objc private func closeOthersFromMenu() { onCloseOthers?() }
}

/// Flipped document view for the horizontal row of tabs, so tab frames can be
/// laid out by hand while the scroll view scrolls them sideways.
@MainActor
final class TabRowView: NSView {
    override var isFlipped: Bool { true }
}
