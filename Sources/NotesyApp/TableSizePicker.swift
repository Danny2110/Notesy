//
//  TableSizePicker.swift
//  Notesy
//
//  A compact Liquid Glass chooser for the Insert Table toolbar button. The
//  presets insert in one click; the two fields let the member type any size
//  in the supported range (columns × rows) and press Return or Insert.
//

import AppKit

@MainActor
enum TableSizePicker {
    static let cardWidth: CGFloat = 268
    static let cardHeight: CGFloat = 228
    static let cardRadius: CGFloat = 18

    private static let shadowMargin: CGFloat = 26
    private static let anchorGap: CGFloat = 6
    private static let screenEdge: CGFloat = 8

    /// Presents the chooser under `anchor` and runs its own tracking loop until
    /// the member picks a size, presses Return, or dismisses the card.
    static func present(below anchor: NSView,
                        in hostWindow: NSWindow,
                        theme: NotesyTheme,
                        onInsert: @escaping (_ columns: Int, _ rows: Int) -> Void) {
        guard let anchorScreenRect = screenRect(of: anchor, in: hostWindow) else { return }
        let screen = hostWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let availableBelow = anchorScreenRect.minY - anchorGap - visible.minY - screenEdge
        let availableAbove = visible.maxY - anchorScreenRect.maxY - anchorGap - screenEdge
        let prefersBelow = cardHeight <= availableBelow || availableBelow >= availableAbove
        let cardX = min(max(anchorScreenRect.midX - cardWidth / 2, visible.minX + screenEdge),
                        visible.maxX - screenEdge - cardWidth)
        let cardY: CGFloat
        if prefersBelow {
            cardY = anchorScreenRect.minY - anchorGap - cardHeight
        } else {
            cardY = max(visible.minY + screenEdge,
                        min(anchorScreenRect.maxY + anchorGap,
                            visible.maxY - screenEdge - cardHeight))
        }

        let panelFrame = NSRect(x: cardX - shadowMargin,
                                y: cardY - shadowMargin,
                                width: cardWidth + shadowMargin * 2,
                                height: cardHeight + shadowMargin * 2)
        let cardFrame = NSRect(x: shadowMargin, y: shadowMargin, width: cardWidth, height: cardHeight)

        let panel = TableSizePickerPanel(contentRect: panelFrame,
                                         styleMask: [.borderless],
                                         backing: .buffered,
                                         defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.appearance = hostWindow.effectiveAppearance

        let root = NSView(frame: NSRect(origin: .zero, size: panelFrame.size))
        root.wantsLayer = true
        panel.contentView = root

        let card = GlassSurfaceView.panel(cornerRadius: cardRadius)
        card.frame = cardFrame
        root.addSubview(card)

        let picker = TableSizePickerView(width: cardWidth, height: cardHeight, theme: theme)
        picker.frame = NSRect(origin: .zero, size: cardFrame.size)
        card.contentView = picker

        var chosenSize: NoteTable.Size?
        var shouldEnd = false
        picker.onInsert = { size in
            chosenSize = size
            shouldEnd = true
        }
        picker.onCancel = { shouldEnd = true }

        let coordinator = TableSizePickerCoordinator()
        coordinator.onResignKey = { shouldEnd = true }
        panel.delegate = coordinator
        panel.onCancel = { shouldEnd = true }

        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(picker.columnsField)
        picker.columnsField.selectText(nil)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        CATransaction.flush()

        // Like StyledPopupMenu, this loop pulls events directly instead of
        // running an NSApp modal session, so a click anywhere outside the card
        // dismisses the chooser immediately instead of being swallowed.
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                           .otherMouseDown, .otherMouseUp, .mouseMoved, .keyDown, .scrollWheel]
        while !shouldEnd {
            autoreleasepool {
                // Switching apps or hiding Notesy must never leave the
                // chooser's tracking loop waiting on a hidden panel.
                guard NSApp.isActive, panel.isVisible else {
                    shouldEnd = true
                    return
                }
                guard let event = NSApp.nextEvent(matching: mask,
                                                  until: Date(timeIntervalSinceNow: 0.15),
                                                  inMode: .eventTracking,
                                                  dequeue: true) else { return }
                switch event.type {
                case .leftMouseDown, .rightMouseDown, .otherMouseDown:
                    if event.window === panel, card.frame.contains(event.locationInWindow) {
                        NSApp.sendEvent(event)
                    } else {
                        shouldEnd = true
                    }
                case .leftMouseUp, .rightMouseUp, .otherMouseUp:
                    if event.window === panel, card.frame.contains(event.locationInWindow) {
                        NSApp.sendEvent(event)
                    }
                case .mouseMoved:
                    guard event.window === panel else { break }
                    let point = picker.convert(event.locationInWindow, from: nil)
                    // Tracking areas handle hover; make sure the card redraws
                    // when the pointer glides between preset pills.
                    picker.needsDisplay = true
                    _ = point
                case .keyDown:
                    if event.keyCode == 53 { // Escape
                        shouldEnd = true
                    } else if event.keyCode == 36 || event.keyCode == 76 { // Return / Enter
                        picker.attemptInsert()
                    } else if event.window === panel {
                        NSApp.sendEvent(event)
                    } else {
                        panel.sendEvent(event)
                    }
                case .scrollWheel:
                    if event.window === panel { NSApp.sendEvent(event) }
                default:
                    break
                }
            }
        }

        coordinator.onResignKey = nil
        panel.delegate = nil
        panel.onCancel = nil
        panel.orderOut(nil)
        if NSApp.isActive, hostWindow.isVisible { hostWindow.makeKey() }

        if let size = chosenSize {
            onInsert(size.columns, size.rows)
        }
    }

    private static func screenRect(of view: NSView, in window: NSWindow) -> NSRect? {
        guard view.window === window else { return nil }
        let inWindow = view.convert(view.bounds, to: nil)
        return window.convertToScreen(inWindow)
    }
}

// MARK: - Panel

private final class TableSizePickerPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

private final class TableSizePickerCoordinator: NSObject, NSWindowDelegate {
    var onResignKey: (() -> Void)?

    func windowDidResignKey(_ notification: Notification) {
        onResignKey?()
    }
}

// MARK: - Picker content

private final class TableSizePickerView: NSView, NSTextFieldDelegate {
    var onInsert: ((NoteTable.Size) -> Void)?
    var onCancel: (() -> Void)?

    let columnsField = NSTextField(string: "\(NoteTable.defaultColumns)")
    let rowsField = NSTextField(string: "\(NoteTable.defaultRows)")

    private let theme: NotesyTheme
    private let isDark: Bool

    private let padding: CGFloat = 16
    private let titleLabel = NSTextField(labelWithString: "Insert Table")
    private let subtitleLabel = NSTextField(labelWithString: "Pick a preset or type your own size.")
    private let columnsLabel = NSTextField(labelWithString: "Columns")
    private let rowsLabel = NSTextField(labelWithString: "Rows")
    private let timesLabel = NSTextField(labelWithString: "×")
    private let hintLabel = NSTextField(labelWithString: "")

    private let insertButton = PickerPillButton(title: "Insert Table")
    private var presetButtons: [PickerPillButton] = []

    private let fieldRowY: CGFloat = 118
    private let fieldHeight: CGFloat = 32
    private let fieldWidth: CGFloat = 96
    private var columnsFieldRect: NSRect { NSRect(x: padding, y: fieldRowY, width: fieldWidth, height: fieldHeight) }
    private var rowsFieldRect: NSRect {
        NSRect(x: bounds.width - padding - fieldWidth, y: fieldRowY, width: fieldWidth, height: fieldHeight)
    }

    init(width: CGFloat, height: CGFloat, theme: NotesyTheme) {
        self.theme = theme
        if let rgb = theme.contentBackground.usingColorSpace(.sRGB) {
            self.isDark = (0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent) < 0.5
        } else {
            self.isDark = false
        }
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(width:height:theme:)") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    // MARK: Build

    private func build() {
        let innerWidth = bounds.width - padding * 2

        titleLabel.font = .systemFont(ofSize: 14.5, weight: .semibold)
        titleLabel.textColor = theme.textPrimary
        titleLabel.frame = NSRect(x: padding, y: 15, width: innerWidth, height: 19)
        addSubview(titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        subtitleLabel.textColor = theme.textSecondary
        subtitleLabel.frame = NSRect(x: padding, y: 36, width: innerWidth, height: 15)
        addSubview(subtitleLabel)

        let presets: [(columns: Int, rows: Int, title: String)] = [
            (2, 2, "2 × 2"),
            (3, 3, "3 × 3"),
            (4, 4, "4 × 4"),
        ]
        let gap: CGFloat = 8
        let presetWidth = (innerWidth - gap * CGFloat(presets.count - 1)) / CGFloat(presets.count)
        let presetY: CGFloat = 60
        let presetHeight: CGFloat = 30
        for (index, preset) in presets.enumerated() {
            let button = PickerPillButton(title: preset.title)
            button.frame = NSRect(x: padding + CGFloat(index) * (presetWidth + gap),
                                  y: presetY, width: presetWidth, height: presetHeight)
            button.tag = preset.columns * 100 + preset.rows
            button.target = self
            button.action = #selector(presetPressed(_:))
            button.toolTip = "Insert a \(preset.columns) × \(preset.rows) table"
            stylePresetButton(button)
            addSubview(button)
            presetButtons.append(button)
        }

        let labelFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        for (label, rect) in [
            (columnsLabel, NSRect(x: columnsFieldRect.minX, y: 102, width: columnsFieldRect.width, height: 13)),
            (rowsLabel, NSRect(x: rowsFieldRect.minX, y: 102, width: rowsFieldRect.width, height: 13)),
        ] {
            label.font = labelFont
            label.textColor = theme.textSecondary
            label.alignment = .center
            label.frame = rect
            addSubview(label)
        }

        timesLabel.font = .systemFont(ofSize: 13, weight: .medium)
        timesLabel.textColor = theme.textTertiary
        timesLabel.alignment = .center
        timesLabel.frame = NSRect(x: columnsFieldRect.maxX, y: fieldRowY + 7,
                                  width: rowsFieldRect.minX - columnsFieldRect.maxX, height: 18)
        addSubview(timesLabel)

        configure(columnsField, accessibilityLabel: "Columns")
        configure(rowsField, accessibilityLabel: "Rows")
        columnsField.frame = columnsFieldRect.insetBy(dx: 8, dy: 6)
        rowsField.frame = rowsFieldRect.insetBy(dx: 8, dy: 6)
        addSubview(columnsField)
        addSubview(rowsField)

        hintLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        hintLabel.textColor = theme.textTertiary
        hintLabel.alignment = .center
        hintLabel.frame = NSRect(x: padding, y: 155, width: innerWidth, height: 13)
        addSubview(hintLabel)

        insertButton.frame = NSRect(x: padding, y: 177, width: innerWidth, height: 34)
        insertButton.target = self
        insertButton.action = #selector(insertPressed)
        insertButton.font = .systemFont(ofSize: 13, weight: .semibold)
        styleInsertButton()
        addSubview(insertButton)

        columnsField.nextKeyView = rowsField
        rowsField.nextKeyView = insertButton
        insertButton.nextKeyView = columnsField

        updateValidation()
    }

    private func configure(_ field: NSTextField, accessibilityLabel: String) {
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.alignment = .center
        field.font = .systemFont(ofSize: 14, weight: .semibold)
        field.textColor = theme.textPrimary
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        field.setAccessibilityLabel(accessibilityLabel)
    }

    private func stylePresetButton(_ button: PickerPillButton) {
        button.fillColor = theme.textPrimary.withAlphaComponent(isDark ? 0.10 : 0.055)
        button.strokeColor = theme.borderColor.withAlphaComponent(isDark ? 0.42 : 0.55)
        button.hoverFillColor = theme.selectionHighlight
        button.hoverStrokeColor = theme.accentColor.withAlphaComponent(isDark ? 0.62 : 0.45)
        button.titleColor = theme.textPrimary
        button.hoverTitleColor = theme.accentColor
    }

    private func styleInsertButton() {
        let accent = theme.accentColor
        let text = Self.contrastingText(on: accent)
        insertButton.fillColor = accent
        insertButton.strokeColor = accent.withAlphaComponent(0.9)
        insertButton.hoverFillColor = Self.blend(accent, isDark ? .white : .black, isDark ? 0.16 : 0.10)
        insertButton.hoverStrokeColor = insertButton.hoverFillColor
        insertButton.titleColor = text
        insertButton.hoverTitleColor = text
        insertButton.disabledFillColor = accent.withAlphaComponent(0.32)
    }

    private static func blend(_ base: NSColor, _ tint: NSColor, _ amount: CGFloat) -> NSColor {
        guard let b = base.usingColorSpace(.sRGB), let t = tint.usingColorSpace(.sRGB) else { return base }
        return NSColor(srgbRed: b.redComponent + (t.redComponent - b.redComponent) * amount,
                       green: b.greenComponent + (t.greenComponent - b.greenComponent) * amount,
                       blue: b.blueComponent + (t.blueComponent - b.blueComponent) * amount,
                       alpha: 1)
    }

    private static func contrastingText(on color: NSColor) -> NSColor {
        guard let rgb = color.usingColorSpace(.sRGB) else { return .white }
        let luminance = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
        return luminance > 0.55 ? NSColor(srgbRed: 0.10, green: 0.09, blue: 0.07, alpha: 1) : .white
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawFieldBackground(columnsFieldRect, focused: isEditing(columnsField))
        drawFieldBackground(rowsFieldRect, focused: isEditing(rowsField))
    }

    private func isEditing(_ field: NSTextField) -> Bool {
        guard let editor = field.currentEditor() else { return false }
        return window?.firstResponder === editor
    }

    private func drawFieldBackground(_ rect: NSRect, focused: Bool) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 9, yRadius: 9)
        let baseFill = theme.textPrimary.withAlphaComponent(isDark ? 0.10 : 0.055)
        let fill = focused ? theme.accentColor.withAlphaComponent(isDark ? 0.22 : 0.13) : baseFill
        fill.setFill()
        path.fill()
        let stroke = focused
            ? theme.accentColor.withAlphaComponent(0.78)
            : theme.borderColor.withAlphaComponent(isDark ? 0.42 : 0.55)
        stroke.setStroke()
        path.lineWidth = focused ? 1.5 : 1
        path.stroke()
    }

    // MARK: Input

    private var typedSize: NoteTable.Size? {
        guard let columns = Int(columnsField.stringValue),
              let rows = Int(rowsField.stringValue),
              columns >= NoteTable.minColumns, columns <= NoteTable.maxColumns,
              rows >= NoteTable.minRows, rows <= NoteTable.maxRows else { return nil }
        return NoteTable.Size(columns: columns, rows: rows)
    }

    private func updateValidation() {
        let valid = typedSize != nil
        insertButton.isEnabled = valid
        hintLabel.stringValue = "\(NoteTable.minColumns)–\(NoteTable.maxColumns) columns · \(NoteTable.minRows)–\(NoteTable.maxRows) rows"
        let hasBothFields = !columnsField.stringValue.isEmpty && !rowsField.stringValue.isEmpty
        hintLabel.textColor = valid || !hasBothFields
            ? theme.textTertiary
            : NSColor.systemRed.withAlphaComponent(0.9)
    }

    func attemptInsert() {
        guard let size = typedSize else {
            NSSound.beep()
            return
        }
        onInsert?(size)
    }

    @objc private func presetPressed(_ sender: NSButton) {
        let columns = sender.tag / 100
        let rows = sender.tag % 100
        onInsert?(NoteTable.clamped(columns: columns, rows: rows))
    }

    @objc private func insertPressed() {
        attemptInsert()
    }

    // MARK: NSTextFieldDelegate

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        let digits = field.stringValue.filter { "0123456789".contains($0) }
        let limited = String(digits.prefix(2))
        if limited != field.stringValue {
            field.stringValue = limited
            if let editor = field.currentEditor() as? NSTextView {
                editor.selectedRange = NSRange(location: (limited as NSString).length, length: 0)
            }
        }
        updateValidation()
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        needsDisplay = true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        needsDisplay = true
    }
}

// MARK: - Pill button

/// Custom-drawn capsule used for both the preset chips and the Insert button.
/// Keeps the menu's pill geometry while staying a real NSButton for hit
/// testing, accessibility, and target/action dispatch.
private final class PickerPillButton: NSButton {
    var fillColor: NSColor = .clear { didSet { needsDisplay = true } }
    var strokeColor: NSColor = .clear { didSet { needsDisplay = true } }
    var hoverFillColor: NSColor = .clear { didSet { needsDisplay = true } }
    var hoverStrokeColor: NSColor = .clear { didSet { needsDisplay = true } }
    var titleColor: NSColor = .labelColor { didSet { needsDisplay = true } }
    var hoverTitleColor: NSColor = .labelColor { didSet { needsDisplay = true } }
    var disabledFillColor: NSColor?

    private var isHovered = false { didSet { if oldValue != isHovered { needsDisplay = true } } }
    private var isPressed = false { didSet { if oldValue != isPressed { needsDisplay = true } } }
    private var trackingArea: NSTrackingArea?

    init(title: String) {
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        focusRingType = .none
        setAccessibilityLabel(title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(title:)") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        if isEnabled { isHovered = true }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        super.mouseDown(with: event)
        isPressed = false
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.75, dy: 0.75)
        let path = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        let enabled = isEnabled
        let active = enabled && (isHovered || isPressed)
        let fill: NSColor
        if !enabled {
            fill = disabledFillColor ?? fillColor.withAlphaComponent(0.35)
        } else {
            fill = active ? hoverFillColor : fillColor
        }
        fill.setFill()
        path.fill()

        let stroke = enabled ? (active ? hoverStrokeColor : strokeColor) : strokeColor.withAlphaComponent(0.35)
        stroke.setStroke()
        path.lineWidth = 1
        path.stroke()

        let baseTitle = active ? hoverTitleColor : titleColor
        let color = enabled ? baseTitle : baseTitle.withAlphaComponent(0.55)
        let drawFont = font ?? .systemFont(ofSize: 12.5, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [.font: drawFont, .foregroundColor: color]
        let size = (title as NSString).size(withAttributes: attributes)
        let textRect = NSRect(x: (bounds.width - size.width) / 2,
                              y: (bounds.height - size.height) / 2,
                              width: size.width, height: size.height)
        (title as NSString).draw(in: textRect, withAttributes: attributes)
    }
}
