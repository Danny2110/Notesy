//
//  StyledPopupMenu.swift
//  Notesy
//
//  A Liquid Glass popup menu for toolbar actions.
//
//  AppKit's stock NSMenu paints a system-white panel with a system-blue
//  selection, which reads as a foreign element next to Notesy's tinted glass
//  chrome. This presenter keeps NSMenu as the model (titles, targets, actions,
//  enablement, separators, states) and draws the menu itself: a rounded glass
//  card, generously padded rows, SF Symbol icons, a soft theme-accent hover
//  pill, and full keyboard navigation.
//

import AppKit

@MainActor
enum StyledPopupMenu {
    /// Marks a menu item as destructive so its row and icon can use a red tint.
    static let destructiveTag = 9001

    enum Style {
        /// Icon + title rows, used for ordinary action menus.
        case standard
        /// Indented heading list with a small accent dot per row.
        case outline
    }

    /// Geometry shared by the live view and the layout tests.
    struct Metrics {
        let width: CGFloat
        let contentHeight: CGFloat
        let rowHeight: CGFloat
        let separatorHeight: CGFloat
        let paddingX: CGFloat
        let paddingY: CGFloat
        let hasIcons: Bool
        let hasStates: Bool
    }

    static let rowHeight: CGFloat = 36
    static let separatorHeight: CGFloat = 9
    static let paddingX: CGFloat = 6
    static let paddingY: CGFloat = 6
    static let minWidth: CGFloat = 208
    static let maxWidth: CGFloat = 360
    static let textInset: CGFloat = 10
    static let iconSize: CGFloat = 18
    static let iconTextGap: CGFloat = 10
    static let checkReserve: CGFloat = 22
    static let cardRadius: CGFloat = 18
    static let shadowMargin: CGFloat = 26
    static let anchorGap: CGFloat = 6
    static let screenEdge: CGFloat = 8

    static func font(for item: NSMenuItem) -> NSFont {
        .systemFont(ofSize: 13, weight: .medium)
    }

    /// Measures a menu before presentation. Width fits the longest title,
    /// bounded so a very long outline heading truncates instead of producing a
    /// card wider than the screen.
    static func metrics(for menu: NSMenu, style: Style) -> Metrics {
        metrics(for: menu.items, style: style)
    }

    static func metrics(for items: [NSMenuItem], style: Style) -> Metrics {
        let hasIcons = style == .standard && items.contains { !$0.isSeparatorItem && $0.image != nil }
        let hasStates = items.contains { !$0.isSeparatorItem && $0.state != .off }
        var widest: CGFloat = 0
        var contentHeight = paddingY * 2
        for item in items {
            if item.isSeparatorItem {
                contentHeight += separatorHeight
                continue
            }
            contentHeight += rowHeight
            let font = font(for: item)
            let titleWidth = ceil((item.title as NSString).size(withAttributes: [.font: font]).width)
            let indent = style == .outline ? CGFloat(max(0, item.indentationLevel)) * 14 : 0
            let leading = paddingX * 2 + textInset + indent
            let iconPart = style == .outline ? 14 : (hasIcons ? iconSize + iconTextGap : 0)
            let trailing = textInset + (hasStates ? checkReserve : 0)
            widest = max(widest, leading + iconPart + titleWidth + trailing)
        }
        let width = min(maxWidth, max(minWidth, ceil(widest)))
        return Metrics(width: width,
                       contentHeight: contentHeight,
                       rowHeight: rowHeight,
                       separatorHeight: separatorHeight,
                       paddingX: paddingX,
                       paddingY: paddingY,
                       hasIcons: hasIcons,
                       hasStates: hasStates)
    }

    /// Presents the menu under `anchor` (a toolbar button's glass surface) and
    /// runs a modal tracking loop. Returns after the chosen action has been
    /// dispatched, or after dismissal.
    static func present(menu: NSMenu,
                        below anchor: NSView,
                        in hostWindow: NSWindow,
                        theme: NotesyTheme,
                        style: Style = .standard) {
        guard !menu.items.isEmpty, let anchorScreenRect = screenRect(of: anchor, in: hostWindow) else { return }
        let metrics = metrics(for: menu, style: style)
        let screen = hostWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let availableBelow = anchorScreenRect.minY - anchorGap - visible.minY - screenEdge
        let availableAbove = visible.maxY - anchorScreenRect.maxY - anchorGap - screenEdge
        let prefersBelow = metrics.contentHeight <= availableBelow || availableBelow >= availableAbove
        let available = prefersBelow ? availableBelow : availableAbove
        let maxCardHeight = max(120, min(visible.height - screenEdge * 2, available))
        let cardHeight = min(metrics.contentHeight, maxCardHeight)
        let cardWidth = metrics.width
        let needsScroll = metrics.contentHeight > cardHeight + 0.5

        let cardX = min(max(anchorScreenRect.minX, visible.minX + screenEdge),
                        visible.maxX - screenEdge - cardWidth)
        let cardY: CGFloat
        if prefersBelow {
            cardY = anchorScreenRect.minY - anchorGap - cardHeight
        } else {
            cardY = min(anchorScreenRect.maxY + anchorGap, visible.maxY - screenEdge - cardHeight)
        }

        let panelFrame = NSRect(x: cardX - shadowMargin,
                                y: cardY - shadowMargin,
                                width: cardWidth + shadowMargin * 2,
                                height: cardHeight + shadowMargin * 2)
        let cardFrame = NSRect(x: shadowMargin, y: shadowMargin, width: cardWidth, height: cardHeight)

        let panel = StyledPopupPanel(contentRect: panelFrame,
                                     styleMask: [.borderless],
                                     backing: .buffered,
                                     defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = true
        panel.acceptsMouseMovedEvents = true
        panel.appearance = hostWindow.effectiveAppearance

        let root = NSView(frame: NSRect(origin: .zero, size: panelFrame.size))
        root.wantsLayer = true
        panel.contentView = root

        let card = GlassSurfaceView.panel(cornerRadius: cardRadius)
        card.frame = cardFrame
        root.addSubview(card)

        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: cardFrame.size))
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = needsScroll
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = cardRadius
        scroll.layer?.masksToBounds = true
        scroll.layer?.backgroundColor = theme.contentBackground.withAlphaComponent(0.88).cgColor
        scroll.layer?.borderWidth = 1
        scroll.layer?.borderColor = theme.borderColor.withAlphaComponent(0.55).cgColor

        let popupView = StyledPopupMenuView(items: menu.items,
                                            theme: theme,
                                            style: style,
                                            metrics: metrics)
        popupView.autoresizingMask = [.width]
        popupView.frame = NSRect(x: 0, y: 0, width: cardWidth, height: metrics.contentHeight)
        scroll.documentView = popupView
        scroll.contentView.drawsBackground = false
        card.contentView = scroll

        var chosenIndex: Int?
        var shouldEnd = false
        popupView.onChoose = { index in
            chosenIndex = index
            shouldEnd = true
        }
        popupView.onCancel = {
            shouldEnd = true
        }

        // The panel is tracked with our own event loop rather than
        // NSApp.runModal(for:). A modal session filters mouse events aimed at
        // other windows before local monitors see them, so a click on another
        // button or on the editor never reached the dismissal path and the
        // popup stayed on screen. Reading events directly lets every outside
        // click end the menu immediately.
        let coordinator = StyledPopupCoordinator()
        coordinator.onResignKey = {
            shouldEnd = true
        }
        panel.delegate = coordinator

        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(popupView)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        CATransaction.flush()

        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                           .otherMouseDown, .otherMouseUp, .mouseMoved, .keyDown, .scrollWheel]
        while !shouldEnd {
            autoreleasepool {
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
                    let panelPoint = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
                    popupView.updateHover(atWindowPoint: panelPoint)
                case .keyDown:
                    if event.window === panel {
                        NSApp.sendEvent(event)
                    } else {
                        panel.sendEvent(event)
                    }
                case .scrollWheel:
                    if event.window === panel {
                        NSApp.sendEvent(event)
                    }
                default:
                    break
                }
            }
        }

        coordinator.onResignKey = nil
        panel.delegate = nil
        panel.orderOut(nil)
        if NSApp.isActive, hostWindow.isVisible { hostWindow.makeKey() }

        guard let index = chosenIndex, menu.items.indices.contains(index) else { return }
        let item = menu.items[index]
        if let action = item.action {
            NSApp.sendAction(action, to: item.target, from: item)
        }
    }

    private static func screenRect(of view: NSView, in window: NSWindow) -> NSRect? {
        guard view.window === window else { return nil }
        let inWindow = view.convert(view.bounds, to: nil)
        return window.convertToScreen(inWindow)
    }

    /// Renders a menu card offscreen for design review and layout tests.
    static func snapshotImage(items: [NSMenuItem],
                              theme: NotesyTheme,
                              style: Style = .standard,
                              maxHeight: CGFloat? = nil,
                              highlightedIndex: Int? = nil) -> NSBitmapImageRep? {
        let metrics = metrics(for: items, style: style)
        let height = min(metrics.contentHeight, maxHeight ?? metrics.contentHeight)
        let view = StyledPopupMenuView(items: items, theme: theme, style: style, metrics: metrics)
        view.highlightedIndex = highlightedIndex
        view.frame = NSRect(x: 0, y: 0, width: metrics.width, height: metrics.contentHeight)
        let container = PopupPreviewCardView(frame: NSRect(x: 0, y: 0, width: metrics.width, height: height),
                                             theme: theme,
                                             cardHeight: metrics.contentHeight)
        container.addSubview(view)
        container.layoutSubtreeIfNeeded()
        guard let rep = container.bitmapImageRepForCachingDisplay(in: container.bounds) else { return nil }
        container.cacheDisplay(in: container.bounds, to: rep)
        return rep
    }

    /// Tints an SF Symbol with a concrete theme color. Palette configuration
    /// keeps the glyph crisp at any backing scale.
    static func tintedSymbol(_ image: NSImage, tint: NSColor, pointSize: CGFloat = 13.5) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [tint]))
        return image.withSymbolConfiguration(config) ?? image
    }
}

/// Draws the rounded card behind an offscreen popup snapshot.
private final class PopupPreviewCardView: NSView {
    let theme: NotesyTheme
    let cardHeight: CGFloat

    init(frame: NSRect, theme: NotesyTheme, cardHeight: CGFloat) {
        self.theme = theme
        self.cardHeight = cardHeight
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:theme:cardHeight:)") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        // A neutral desktop-like backdrop so the rounded corners read clearly.
        let dark = (0.2126 * (theme.contentBackground.usingColorSpace(.sRGB)?.redComponent ?? 1)
            + 0.7152 * (theme.contentBackground.usingColorSpace(.sRGB)?.greenComponent ?? 1)
            + 0.0722 * (theme.contentBackground.usingColorSpace(.sRGB)?.blueComponent ?? 1)) < 0.5
        (dark ? NSColor(white: 0.24, alpha: 1) : NSColor(white: 0.90, alpha: 1)).setFill()
        bounds.fill()
        let cardRect = NSRect(x: 0, y: 0, width: bounds.width, height: min(bounds.height, cardHeight))
        let path = NSBezierPath(roundedRect: cardRect, xRadius: StyledPopupMenu.cardRadius, yRadius: StyledPopupMenu.cardRadius)
        theme.contentBackground.withAlphaComponent(0.92).setFill()
        path.fill()
        theme.borderColor.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

/// Borderless panel that can take keyboard focus for arrow-key navigation.
private final class StyledPopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Reports when the popup loses key status (another app, Command-Tab) so the
/// tracking loop can dismiss itself.
@MainActor
private final class StyledPopupCoordinator: NSObject, NSWindowDelegate {
    var onResignKey: (() -> Void)?

    func windowDidResignKey(_ notification: Notification) {
        onResignKey?()
    }
}

/// The drawn menu: one glass card of padded, icon-led rows with a hover pill.
final class StyledPopupMenuView: NSView {
    struct Entry {
        let item: NSMenuItem?
        let rect: NSRect
        let isSeparator: Bool
        let icon: NSImage?
        let accentIcon: NSImage?
    }

    let metrics: StyledPopupMenu.Metrics
    let theme: NotesyTheme
    let style: StyledPopupMenu.Style
    let entries: [Entry]

    var highlightedIndex: Int? {
        didSet {
            if oldValue != highlightedIndex { needsDisplay = true }
        }
    }
    var onChoose: ((Int) -> Void)?
    var onCancel: (() -> Void)?

    private let isDark: Bool

    init(items: [NSMenuItem], theme: NotesyTheme, style: StyledPopupMenu.Style, metrics: StyledPopupMenu.Metrics) {
        self.metrics = metrics
        self.theme = theme
        self.style = style
        if let rgb = theme.contentBackground.usingColorSpace(.sRGB) {
            self.isDark = (0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent) < 0.5
        } else {
            self.isDark = false
        }

        var built: [Entry] = []
        var y = metrics.paddingY
        for item in items {
            if item.isSeparatorItem {
                built.append(Entry(item: nil,
                                   rect: NSRect(x: metrics.paddingX, y: y,
                                                width: metrics.width - metrics.paddingX * 2,
                                                height: metrics.separatorHeight),
                                   isSeparator: true,
                                   icon: nil,
                                   accentIcon: nil))
                y += metrics.separatorHeight
                continue
            }
            let destructive = item.tag == StyledPopupMenu.destructiveTag
            let normalColor = destructive ? NSColor.systemRed : theme.textSecondary
            let accentColor = destructive ? NSColor.systemRed : theme.accentColor
            let icon = item.image.map { StyledPopupMenu.tintedSymbol($0, tint: normalColor) }
            let accentIcon = item.image.map { StyledPopupMenu.tintedSymbol($0, tint: accentColor) }
            built.append(Entry(item: item,
                               rect: NSRect(x: metrics.paddingX, y: y,
                                            width: metrics.width - metrics.paddingX * 2,
                                            height: metrics.rowHeight),
                               isSeparator: false,
                               icon: icon,
                               accentIcon: accentIcon))
            y += metrics.rowHeight
        }
        self.entries = built
        super.init(frame: NSRect(x: 0, y: 0, width: metrics.width, height: metrics.contentHeight))
        wantsLayer = true
        layer?.backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(items:theme:style:metrics:)") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        for (index, entry) in entries.enumerated() {
            if entry.isSeparator {
                let line = NSBezierPath()
                let y = entry.rect.midY
                line.move(to: NSPoint(x: entry.rect.minX + 10, y: y))
                line.line(to: NSPoint(x: entry.rect.maxX - 10, y: y))
                line.lineWidth = 1
                theme.borderColor.withAlphaComponent(0.55).setStroke()
                line.stroke()
                continue
            }
            guard let item = entry.item else { continue }
            let highlighted = index == highlightedIndex
            let destructive = item.tag == StyledPopupMenu.destructiveTag

            if highlighted {
                let pillRect = entry.rect.insetBy(dx: 0, dy: 1.5)
                let pill = NSBezierPath(roundedRect: pillRect, xRadius: 10, yRadius: 10)
                let fill = destructive
                    ? NSColor.systemRed.withAlphaComponent(isDark ? 0.26 : 0.13)
                    : theme.selectionHighlight
                fill.setFill()
                pill.fill()
                let rim = destructive ? NSColor.systemRed : theme.accentColor
                rim.withAlphaComponent(isDark ? 0.45 : 0.32).setStroke()
                pill.lineWidth = 1
                pill.stroke()
            }

            let enabled = item.isEnabled
            let textColor: NSColor
            if !enabled {
                textColor = theme.textTertiary.withAlphaComponent(0.7)
            } else if highlighted && destructive {
                textColor = .systemRed
            } else {
                textColor = theme.textPrimary
            }

            let indentLevel = max(0, item.indentationLevel)
            var textX = entry.rect.minX + StyledPopupMenu.textInset
            if style == .outline {
                textX += CGFloat(indentLevel) * 14
                let dotAlpha: CGFloat = enabled ? max(0.32, 0.92 - 0.2 * CGFloat(indentLevel)) : 0.22
                let dotColor = (highlighted ? theme.accentColor : theme.accentColor.withAlphaComponent(dotAlpha))
                let dotRect = NSRect(x: textX + 1.5, y: entry.rect.midY - 2.5, width: 5, height: 5)
                dotColor.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
                textX += 14
            } else if metrics.hasIcons {
                let box = NSRect(x: textX, y: entry.rect.midY - StyledPopupMenu.iconSize / 2,
                                 width: StyledPopupMenu.iconSize, height: StyledPopupMenu.iconSize)
                if let icon = (highlighted ? entry.accentIcon : entry.icon) ?? entry.icon {
                    let size = icon.size
                    let scale = min(box.width / max(size.width, 1), box.height / max(size.height, 1))
                    let drawSize = NSSize(width: size.width * scale, height: size.height * scale)
                    let drawRect = NSRect(x: box.midX - drawSize.width / 2,
                                          y: box.midY - drawSize.height / 2,
                                          width: drawSize.width,
                                          height: drawSize.height)
                    icon.draw(in: drawRect, from: .zero, operation: .sourceOver,
                              fraction: enabled ? 1 : 0.45, respectFlipped: true, hints: nil)
                }
                textX += StyledPopupMenu.iconSize + StyledPopupMenu.iconTextGap
            }

            if metrics.hasStates, item.state == .on {
                let checkBox = NSRect(x: entry.rect.maxX - StyledPopupMenu.textInset - 14,
                                      y: entry.rect.midY - 7,
                                      width: 14, height: 14)
                if let check = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil) {
                    let tint = enabled ? theme.accentColor : theme.textTertiary
                    let image = StyledPopupMenu.tintedSymbol(check, tint: tint, pointSize: 11.5)
                    let size = image.size
                    let scale = min(checkBox.width / max(size.width, 1), checkBox.height / max(size.height, 1))
                    let drawSize = NSSize(width: size.width * scale, height: size.height * scale)
                    let drawRect = NSRect(x: checkBox.midX - drawSize.width / 2,
                                          y: checkBox.midY - drawSize.height / 2,
                                          width: drawSize.width,
                                          height: drawSize.height)
                    image.draw(in: drawRect, from: .zero, operation: .sourceOver,
                               fraction: 1, respectFlipped: true, hints: nil)
                }
            }

            let trailing = StyledPopupMenu.textInset + (metrics.hasStates ? StyledPopupMenu.checkReserve : 0)
            let maxTextWidth = max(20, entry.rect.maxX - textX - trailing)
            let font = StyledPopupMenu.font(for: item)
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            let attributed = NSAttributedString(string: item.title, attributes: [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: paragraph
            ])
            let measured = attributed.boundingRect(with: NSSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
                                                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            let lineHeight = ceil(max(measured.height, font.ascender - font.descender))
            let textRect = NSRect(x: textX,
                                  y: entry.rect.midY - lineHeight / 2,
                                  width: maxTextWidth,
                                  height: lineHeight + 1)
            attributed.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }

    // MARK: - Interaction

    private func entryIndex(at point: NSPoint) -> Int? {
        entries.firstIndex { !$0.isSeparator && $0.rect.contains(point) }
    }

    private func selectableIndices() -> [Int] {
        entries.indices.filter { index in
            let entry = entries[index]
            guard !entry.isSeparator, let item = entry.item else { return false }
            return item.isEnabled
        }
    }

    private func moveHighlight(_ delta: Int) {
        let selectable = selectableIndices()
        guard !selectable.isEmpty else { return }
        guard let current = highlightedIndex, let position = selectable.firstIndex(of: current) else {
            highlightedIndex = delta >= 0 ? selectable.first : selectable.last
            scrollHighlightIntoView()
            return
        }
        let next = min(max(position + delta, 0), selectable.count - 1)
        highlightedIndex = selectable[next]
        scrollHighlightIntoView()
    }

    private func scrollHighlightIntoView() {
        guard let index = highlightedIndex, entries.indices.contains(index) else { return }
        scrollToVisible(entries[index].rect.insetBy(dx: 0, dy: -2))
    }

    private func choose(_ index: Int) {
        guard entries.indices.contains(index) else { return }
        let entry = entries[index]
        guard !entry.isSeparator, let item = entry.item, item.isEnabled else { return }
        onChoose?(index)
    }

    /// Updates the hover pill for a pointer position expressed in the popup
    /// panel's coordinate space. Driven by the presenter's tracking loop so it
    /// works even when the pointer is outside the panel window.
    func updateHover(atWindowPoint point: NSPoint) {
        let local = convert(point, from: nil)
        guard let index = entryIndex(at: local), let item = entries[index].item, item.isEnabled else {
            highlightedIndex = nil
            return
        }
        if highlightedIndex != index { highlightedIndex = index }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let index = entryIndex(at: point) else {
            onCancel?()
            return
        }
        choose(index)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: // Escape
            onCancel?()
        case 36, 76: // Return, Enter
            if let index = highlightedIndex {
                choose(index)
            }
        case 125: // Down arrow
            moveHighlight(1)
        case 126: // Up arrow
            moveHighlight(-1)
        default:
            if event.modifierFlags.contains(.command),
               let characters = event.charactersIgnoringModifiers?.lowercased(),
               !characters.isEmpty,
               let match = entries.firstIndex(where: { entry in
                   guard let item = entry.item, item.isEnabled, !item.keyEquivalent.isEmpty else { return false }
                   return item.keyEquivalent.lowercased() == characters
               }) {
                choose(match)
                return
            }
            // Other keys are ignored, matching a native menu.
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
