import AppKit

/// A note the chooser can show. `id` is nil only for the leading "New Note"
/// row, so one list can mix an action with the library without a second view.
private struct ChooserEntry {
    let id: UUID
    let title: String
    let subtitle: String
    let symbol: String
    let tint: NSColor
    let isCurrent: Bool
}

/// The sheet behind the shelf's "+" button: pick any open note, or start a new
/// one. It is a real window, so it animates in like a sheet, keeps its own
/// focus and search field, and dismisses without disturbing the note underneath.
@MainActor
final class NoteChooserController: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onOpen: ((UUID) -> Void)?
    var onCreateNew: (() -> Void)?
    var onCancel: (() -> Void)?

    private let notes: [WorkspaceNote]
    private let currentID: UUID?
    private let theme: NotesyTheme
    private let allowsNewNote: Bool

    private let panel: NoteChooserPanel
    private let rootView = NoteChooserBackgroundView()
    private let titleLabel = NSTextField(labelWithString: "Open a Note")
    private let subtitleLabel = NSTextField(labelWithString: "Pick a note to switch to, or start a new one.")
    private let searchField = NSSearchField()
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "")
    private let footerLine = NSBox()
    private let cancelButton = NSButton()
    private let openGlass = GlassSurfaceView.control(cornerRadius: 7)
    private let openButton = NSButton()
    private let hintLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")

    private var entries: [ChooserEntry] = []
    private var isClosing = false
    private let newNoteTile = NewNoteTileView()

    init(notes: [WorkspaceNote], currentID: UUID?, theme: NotesyTheme, allowsNewNote: Bool) {
        self.notes = notes.filter { !$0.isTrashed }
        self.currentID = currentID
        self.theme = theme
        self.allowsNewNote = allowsNewNote

        panel = NoteChooserPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 570),
                                 styleMask: [.titled, .fullSizeContentView],
                                 backing: .buffered, defer: false)
        super.init()

        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.backgroundColor = theme.contentBackground
        panel.delegate = self
        panel.onReturn = { [weak self] in self?.activateSelected() }
        panel.onEscape = { [weak self] in self?.cancel() }

        buildContent()
        rebuildEntries(selectCurrent: true)
    }

    // MARK: - Presentation

    func beginSheet(on parent: NSWindow) {
        parent.beginSheet(panel) { _ in }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            guard let self else { return }
            self.panel.makeFirstResponder(self.searchField)
        }
    }

    var isPresented: Bool { panel.sheetParent != nil }

    /// Renders the sheet's content without a parent window, for the locked-screen
    /// snapshot seam. Returns false when the image could not be written.
    @discardableResult
    func renderSnapshot(to path: String) -> Bool {
        let size = panel.contentRect(forFrameRect: panel.frame).size
        rootView.frame = NSRect(origin: .zero, size: size)
        rootView.layoutSubtreeIfNeeded()
        rootView.displayIfNeeded()
        guard let rep = rootView.bitmapImageRepForCachingDisplay(in: rootView.bounds) else { return false }
        rootView.cacheDisplay(in: rootView.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try data.write(to: URL(fileURLWithPath: path))
            return true
        } catch {
            return false
        }
    }

    private func finish(then action: (() -> Void)?) {
        guard !isClosing else { return }
        isClosing = true
        if let parent = panel.sheetParent {
            parent.endSheet(panel)
        } else {
            panel.orderOut(nil)
        }
        if let action {
            DispatchQueue.main.async { action() }
        }
    }

    private func cancel() {
        let handler = onCancel
        finish(then: handler)
    }

    private func activateSelected() {
        let row = tableView.selectedRow
        guard entries.indices.contains(row) else { return }
        let entry = entries[row]
        let handler = onOpen
        finish(then: { handler?(entry.id) })
    }

    // MARK: - Content

    private func buildContent() {
        rootView.theme = theme
        rootView.frame = NSRect(origin: .zero, size: panel.contentRect(forFrameRect: panel.frame).size)
        panel.contentView = rootView

        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)
        titleLabel.textColor = theme.textPrimary
        titleLabel.lineBreakMode = .byTruncatingTail
        rootView.addSubview(titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 12.5, weight: .regular)
        subtitleLabel.textColor = theme.textSecondary
        subtitleLabel.lineBreakMode = .byTruncatingTail
        rootView.addSubview(subtitleLabel)

        countLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        countLabel.textColor = theme.textTertiary
        countLabel.alignment = .right
        countLabel.lineBreakMode = .byTruncatingTail
        rootView.addSubview(countLabel)

        searchField.placeholderString = "Search your notes"
        searchField.font = .systemFont(ofSize: 13)
        searchField.delegate = self
        if let cell = searchField.cell as? NSSearchFieldCell {
            cell.searchButtonCell?.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        }
        rootView.addSubview(searchField)

        newNoteTile.theme = theme
        newNoteTile.isHidden = !allowsNewNote
        newNoteTile.onActivate = { [weak self] in
            guard let self else { return }
            let handler = self.onCreateNew
            self.finish(then: handler)
        }
        rootView.addSubview(newNoteTile)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("note"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 58
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.backgroundColor = .clear
        tableView.gridColor = .clear
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.selectionHighlightStyle = .regular
        tableView.allowsEmptySelection = false
        tableView.allowsMultipleSelection = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(tableDoubleClicked)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        rootView.addSubview(scrollView)

        emptyLabel.font = .systemFont(ofSize: 12.5, weight: .regular)
        emptyLabel.textColor = theme.textTertiary
        emptyLabel.alignment = .center
        emptyLabel.isHidden = true
        rootView.addSubview(emptyLabel)

        footerLine.boxType = .separator
        rootView.addSubview(footerLine)

        cancelButton.title = "Cancel"
        cancelButton.bezelStyle = .rounded
        cancelButton.controlSize = .large
        cancelButton.font = .systemFont(ofSize: 13, weight: .medium)
        cancelButton.target = self
        cancelButton.action = #selector(cancelTapped)
        cancelButton.keyEquivalent = "\u{1b}"
        rootView.addSubview(cancelButton)

        hintLabel.stringValue = "Double-click to open"
        hintLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        hintLabel.textColor = theme.textTertiary
        hintLabel.alignment = .right
        rootView.addSubview(hintLabel)

        openGlass.cornerRadius = 7
        openGlass.style = .clear
        openGlass.tintColor = ChooserPalette.blue.withAlphaComponent(0.85)
        openGlass.isInteractive = true
        openGlass.contentView = openButton

        openButton.title = "Open"
        openButton.bezelStyle = .regularSquare
        openButton.isBordered = false
        openButton.contentTintColor = .white
        openButton.font = .systemFont(ofSize: 13, weight: .semibold)
        openButton.target = self
        openButton.action = #selector(openTapped)
        openButton.toolTip = "Open Note"
        openButton.setAccessibilityLabel("Open note")
        openGlass.toolTip = "Open Note"
        rootView.addSubview(openGlass)
    }

    private func layoutContent() {
        let width = rootView.bounds.width
        let height = rootView.bounds.height
        let pad: CGFloat = 22
        titleLabel.frame = NSRect(x: pad, y: 24, width: width - pad * 2 - 150, height: 30)
        countLabel.frame = NSRect(x: width - pad - 140, y: 31, width: 140, height: 16)
        subtitleLabel.frame = NSRect(x: pad, y: 55, width: width - pad * 2, height: 18)
        searchField.frame = NSRect(x: pad, y: 86, width: width - pad * 2, height: 32)

        let footerHeight: CGFloat = 66
        footerLine.frame = NSRect(x: 0, y: height - footerHeight, width: width, height: 1)
        cancelButton.frame = NSRect(x: pad, y: height - footerHeight + 17, width: 88, height: 30)
        openGlass.frame = NSRect(x: width - pad - 88, y: height - footerHeight + 17, width: 88, height: 30)
        hintLabel.frame = NSRect(x: openGlass.frame.minX - 12 - 150, y: height - footerHeight + 24, width: 150, height: 16)

        let hasQuery = !searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let showsNewNote = allowsNewNote && !hasQuery
        newNoteTile.isHidden = !showsNewNote
        var listTop = searchField.frame.maxY + 10
        if showsNewNote {
            newNoteTile.frame = NSRect(x: pad - 4, y: listTop, width: width - (pad - 4) * 2, height: 48)
            listTop = newNoteTile.frame.maxY + 8
        } else {
            newNoteTile.frame = .zero
        }
        let listBottom = height - footerHeight - 8
        scrollView.frame = NSRect(x: pad - 8, y: listTop, width: width - (pad - 8) * 2, height: max(0, listBottom - listTop))
        if let column = tableView.tableColumns.first {
            column.width = max(0, scrollView.contentSize.width)
        }
        tableView.frame = NSRect(x: 0, y: 0, width: scrollView.contentSize.width, height: max(scrollView.contentSize.height, CGFloat(entries.count) * 60))
        emptyLabel.frame = NSRect(x: pad, y: listTop + 40, width: width - pad * 2, height: 20)
    }

    // MARK: - Entries

    private func rebuildEntries(selectCurrent: Bool = false) {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = notes.filter { note in
            guard !query.isEmpty else { return true }
            return note.title.lowercased().contains(query) || note.body.lowercased().contains(query)
        }.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.modified > rhs.modified
        }

        entries = matches.map { note in
            ChooserEntry(id: note.id,
                         title: note.title.isEmpty ? "Untitled" : note.title,
                         subtitle: Self.subtitle(for: note),
                         symbol: Self.symbol(for: note),
                         tint: note.noteColor == .none ? ChooserPalette.slate : note.noteColor.nsColor,
                         isCurrent: note.id == currentID)
        }
        tableView.reloadData()
        countLabel.stringValue = query.isEmpty
            ? "\(matches.count) \(matches.count == 1 ? "note" : "notes")"
            : "\(matches.count) \(matches.count == 1 ? "match" : "matches")"
        emptyLabel.stringValue = query.isEmpty ? "Your library is empty." : "No notes match \u{201c}\(searchField.stringValue)\u{201d}"
        emptyLabel.isHidden = !matches.isEmpty

        let target: Int
        if selectCurrent, let id = currentID,
           let index = entries.firstIndex(where: { $0.id == id }) {
            target = index
        } else {
            target = entries.isEmpty ? -1 : 0
        }
        if target >= 0 {
            tableView.selectRowIndexes(IndexSet(integer: target), byExtendingSelection: false)
            tableView.scrollRowToVisible(target)
        }
        updateOpenButton()
        layoutContent()
    }

    private static func subtitle(for note: WorkspaceNote) -> String {
        if note.isLocked { return "Locked note" }
        if note.isCanvas {
            let count = note.canvasBlocks.count
            return "Canvas \u{00b7} \(count) \(count == 1 ? "card" : "cards")"
        }
        if note.isDrawing { return "Drawing" }
        let line = note.body
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return line.isEmpty ? "Empty note" : String(line.prefix(90))
    }

    private static func symbol(for note: WorkspaceNote) -> String {
        if note.isLocked { return "lock.fill" }
        if note.isCanvas { return "rectangle.3.group.fill" }
        if note.isDrawing { return "pencil.tip" }
        return "doc.text.fill"
    }

    private func updateOpenButton() {
        let row = tableView.selectedRow
        let valid = entries.indices.contains(row)
        openButton.isEnabled = valid
        openGlass.alphaValue = valid ? 1 : 0.45
    }

    // MARK: - Actions

    @objc private func cancelTapped() { cancel() }

    @objc private func openTapped() { activateSelected() }

    @objc private func tableDoubleClicked() {
        guard tableView.clickedRow >= 0 else { return }
        tableView.selectRowIndexes(IndexSet(integer: tableView.clickedRow), byExtendingSelection: false)
        activateSelected()
    }

    private func moveSelection(by delta: Int) {
        guard !entries.isEmpty else { return }
        let current = tableView.selectedRow >= 0 ? tableView.selectedRow : 0
        let next = max(0, min(entries.count - 1, current + delta))
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
        updateOpenButton()
    }

    func controlTextDidChange(_ obj: Notification) {
        rebuildEntries()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            moveSelection(by: 1)
            return true
        }
        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            moveSelection(by: -1)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            activateSelected()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancel()
            return true
        }
        return false
    }

    // MARK: - NSTableView

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rowView = ChooserRowView()
        rowView.theme = theme
        return rowView
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard entries.indices.contains(row) else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("chooser-cell")
        let cell: ChooserCellView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? ChooserCellView {
            cell = reused
        } else {
            cell = ChooserCellView()
            cell.identifier = identifier
        }
        cell.configure(with: entries[row], theme: theme)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateOpenButton()
    }

    // MARK: - NSWindowDelegate

    func windowDidResize(_ notification: Notification) {
        layoutContent()
    }

    func windowWillClose(_ notification: Notification) {
        // A close without a button (e.g. the parent window closing) is a cancel.
        if !isClosing {
            isClosing = true
            DispatchQueue.main.async { [weak self] in self?.onCancel?() }
        }
    }
}

// MARK: - Views

private enum ChooserPalette {
    static let blue = NSColor(srgbRed: 0.15, green: 0.46, blue: 0.98, alpha: 1)
    static let slate = NSColor(srgbRed: 0.45, green: 0.47, blue: 0.53, alpha: 1)
}

/// A sheet panel that turns Return/Escape into controller callbacks even when
/// the table, not the search field, owns the keyboard.
private final class NoteChooserPanel: NSPanel {
    var onReturn: (() -> Void)?
    var onEscape: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            onReturn?()
            return
        }
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

/// The sheet's paper. Solid themed colour with a soft top highlight, so the
/// sheet reads as a surface rather than a flat rectangle over the app.
private final class NoteChooserBackgroundView: NSView {
    var theme: NotesyTheme = themeForID(.blue) {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        theme.contentBackground.setFill()
        bounds.fill()
    }
}

/// The always-visible "New Note" action above the list. Clicking it creates a
/// blank note in its own tab; the blue Open button below opens whichever note
/// is selected in the list.
private final class NewNoteTileView: NSView {
    var theme: NotesyTheme = themeForID(.blue) {
        didSet { needsDisplay = true }
    }
    var onActivate: (() -> Void)?

    private var isHovered = false
    private var isPressed = false
    private var trackingAreaRef: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("New Note")
        setAccessibilityHelp("Start a blank note in a new tab")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef { removeTrackingArea(trackingAreaRef) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
        needsDisplay = true
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) { onActivate?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 2, dy: 1)
        let blue = ChooserPalette.blue
        let fill = blue.withAlphaComponent(isPressed ? 0.20 : (isHovered ? 0.14 : 0.08))
        fill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 11, yRadius: 11).fill()
        blue.withAlphaComponent(isHovered ? 0.38 : 0.24).setStroke()
        let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 10.5, yRadius: 10.5)
        border.lineWidth = 1
        border.stroke()

        let well = NSRect(x: 14, y: (bounds.height - 30) / 2, width: 30, height: 30)
        blue.withAlphaComponent(0.16).setFill()
        NSBezierPath(ovalIn: well).fill()
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [blue]))
        if let image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let size = image.size
            image.draw(in: NSRect(x: well.midX - size.width / 2, y: well.midY - size.height / 2,
                                  width: size.width, height: size.height))
        }

        let titleStyle: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold),
            .foregroundColor: theme.textPrimary
        ]
        let subtitleStyle: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: theme.textSecondary
        ]
        ("New Note" as NSString).draw(in: NSRect(x: 58, y: bounds.midY - 16, width: bounds.width - 120, height: 17),
                                      withAttributes: titleStyle)
        ("Start a blank note in a new tab" as NSString).draw(in: NSRect(x: 58, y: bounds.midY + 2, width: bounds.width - 120, height: 15),
                                                             withAttributes: subtitleStyle)
    }
}

private final class ChooserRowView: NSTableRowView {
    var theme: NotesyTheme = themeForID(.blue)

    override func drawSelection(in dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 4, dy: 1)
        theme.selectionHighlight.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()

        // A slim accent edge makes the keyboard selection unmistakable even
        // when the sheet is not the key window.
        theme.accentColor.setFill()
        NSBezierPath(roundedRect: NSRect(x: rect.minX + 2, y: rect.minY + 9,
                                         width: 2.5, height: max(0, rect.height - 18)),
                     xRadius: 1.25, yRadius: 1.25).fill()
    }
}

private final class ChooserCellView: NSTableCellView {
    private let iconWell = NSView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let folderLabel = NSTextField(labelWithString: "")
    private let currentBadge = NSTextField(labelWithString: "Current")

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        iconWell.wantsLayer = true
        iconWell.layer?.cornerRadius = 15
        addSubview(iconWell)

        iconView.imageScaling = .scaleProportionallyDown
        iconWell.addSubview(iconView)

        titleLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.usesSingleLineMode = true
        addSubview(titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.usesSingleLineMode = true
        addSubview(subtitleLabel)

        folderLabel.font = .systemFont(ofSize: 11, weight: .medium)
        folderLabel.alignment = .right
        folderLabel.lineBreakMode = .byTruncatingHead
        folderLabel.usesSingleLineMode = true
        addSubview(folderLabel)

        currentBadge.font = .systemFont(ofSize: 9.5, weight: .bold)
        currentBadge.alignment = .center
        currentBadge.wantsLayer = true
        currentBadge.layer?.cornerRadius = 7
        currentBadge.layer?.masksToBounds = true
        addSubview(currentBadge)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(with entry: ChooserEntry, theme: NotesyTheme) {
        let iconTint = entry.tint
        iconWell.layer?.backgroundColor = iconTint.withAlphaComponent(0.14).cgColor
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [iconTint]))
        iconView.image = NSImage(systemSymbolName: entry.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)

        titleLabel.stringValue = entry.title
        titleLabel.textColor = theme.textPrimary
        subtitleLabel.stringValue = entry.subtitle
        subtitleLabel.textColor = theme.textSecondary

        if entry.isCurrent {
            folderLabel.stringValue = "Current"
            folderLabel.textColor = theme.accentColor
        } else {
            folderLabel.stringValue = ""
        }
        currentBadge.isHidden = true
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let midY = bounds.midY
        iconWell.frame = NSRect(x: 16, y: midY - 15, width: 30, height: 30)
        iconView.frame = NSRect(x: 7, y: 7, width: 16, height: 16)
        titleLabel.frame = NSRect(x: 58, y: midY - 15, width: max(0, bounds.width - 58 - 106), height: 17)
        subtitleLabel.frame = NSRect(x: 58, y: midY + 3, width: max(0, bounds.width - 58 - 106), height: 15)
        folderLabel.frame = NSRect(x: bounds.width - 108, y: midY - 8, width: 92, height: 16)
    }
}
