import AppKit

/// The find-and-replace strip that floats over the page.
///
/// It owns only the controls: matching, counting and replacing live in
/// `NoteFind`, so the rules can be tested without a window. The delegate-style
/// closures keep the workspace in charge of the text view, which means the
/// replace all goes through the editor's own undo stack.
final class NoteFindBar: NSView, NSTextFieldDelegate {
    /// Query text or the case toggle changed.
    var onQueryChanged: ((String, Bool) -> Void)?
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onReplace: ((String) -> Void)?
    var onReplaceAll: ((String) -> Void)?
    var onClose: (() -> Void)?
    /// Called when the strip switches between one and two rows, so the host can
    /// reserve the new height instead of clipping the replace row.
    var onHeightChanged: (() -> Void)?

    private(set) var isCaseSensitive = false
    private(set) var showsReplace = false

    private let queryField = NSTextField()
    private let replaceField = NSTextField()
    private let statusLabel = NSTextField(labelWithString: "")
    private let caseButton = NSButton()
    private let previousButton = NSButton()
    private let nextButton = NSButton()
    private let replaceButton = NSButton()
    private let replaceAllButton = NSButton()
    private let closeButton = NSButton()

    override var isFlipped: Bool { true }

    /// Height the bar needs in its current mode. The workspace reserves exactly
    /// this much above the editor, so the strip never covers the first line.
    var preferredHeight: CGFloat { showsReplace ? 76 : 40 }

    var query: String { queryField.stringValue }
    var replacement: String { replaceField.stringValue }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    private func build() {
        queryField.placeholderString = "Find in note"
        queryField.bezelStyle = .roundedBezel
        queryField.controlSize = .small
        queryField.font = .systemFont(ofSize: 12)
        queryField.delegate = self
        queryField.target = self
        queryField.action = #selector(nextPressed)
        queryField.setAccessibilityLabel("Find in note")
        addSubview(queryField)

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.isBordered = false
        statusLabel.drawsBackground = false
        statusLabel.setAccessibilityLabel("Match count")
        addSubview(statusLabel)

        caseButton.title = "Aa"
        caseButton.bezelStyle = .inline
        caseButton.setButtonType(.toggle)
        caseButton.font = .systemFont(ofSize: 11, weight: .semibold)
        caseButton.toolTip = "Match case"
        caseButton.target = self
        caseButton.action = #selector(caseToggled)
        caseButton.setAccessibilityLabel("Match case")
        addSubview(caseButton)

        configureSymbol(previousButton, symbol: "chevron.up", help: "Previous match", action: #selector(previousPressed))
        configureSymbol(nextButton, symbol: "chevron.down", help: "Next match", action: #selector(nextPressed))
        configureSymbol(closeButton, symbol: "xmark", help: "Close find bar", action: #selector(closePressed))

        replaceField.placeholderString = "Replace with"
        replaceField.bezelStyle = .roundedBezel
        replaceField.controlSize = .small
        replaceField.font = .systemFont(ofSize: 12)
        replaceField.delegate = self
        replaceField.target = self
        replaceField.action = #selector(replacePressed)
        replaceField.setAccessibilityLabel("Replace with")
        addSubview(replaceField)

        configureTextButton(replaceButton, title: "Replace", action: #selector(replacePressed))
        configureTextButton(replaceAllButton, title: "Replace All", action: #selector(replaceAllPressed))
        replaceAllButton.toolTip = "Replace every match in one undoable edit"
    }

    private func configureSymbol(_ button: NSButton, symbol: String, help: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)
        button.bezelStyle = .inline
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = help
        button.target = self
        button.action = action
        button.setAccessibilityLabel(help)
        addSubview(button)
    }

    private func configureTextButton(_ button: NSButton, title: String, action: Selector) {
        button.title = title
        button.bezelStyle = .rounded
        button.controlSize = .small
        button.font = .systemFont(ofSize: 11)
        button.target = self
        button.action = action
        addSubview(button)
    }

    /// Opens the bar with a starting query, optionally in replace mode.
    func prepare(query: String, showsReplace: Bool) {
        self.showsReplace = showsReplace
        queryField.stringValue = query
        replaceField.isHidden = !showsReplace
        replaceButton.isHidden = !showsReplace
        replaceAllButton.isHidden = !showsReplace
        statusLabel.stringValue = ""
        needsLayout = true
        onHeightChanged?()
        onQueryChanged?(query, isCaseSensitive)
    }

    func updateStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    func focusQuery() {
        window?.makeFirstResponder(queryField)
        // Select the text so a mistyped query is one keystroke from replaced.
        queryField.currentEditor()?.selectAll(nil)
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let rowOne: CGFloat = 8
        let rowHeight: CGFloat = 26
        closeButton.frame = NSRect(x: width - 32, y: rowOne + 5, width: 20, height: 20)
        // The query field takes a share of the width, never the whole row: the
        // case toggle, the two arrows and the count all sit to its right.
        let fieldWidth = max(120, min(300, width * 0.42))
        queryField.frame = NSRect(x: 10, y: rowOne, width: fieldWidth, height: rowHeight)
        caseButton.frame = NSRect(x: queryField.frame.maxX + 6, y: rowOne + 4, width: 26, height: 20)
        previousButton.frame = NSRect(x: caseButton.frame.maxX + 4, y: rowOne + 3, width: 22, height: 20)
        nextButton.frame = NSRect(x: previousButton.frame.maxX, y: rowOne + 3, width: 22, height: 20)
        statusLabel.frame = NSRect(x: nextButton.frame.maxX + 8, y: rowOne + 5,
                                   width: max(0, closeButton.frame.minX - nextButton.frame.maxX - 16), height: 18)

        guard showsReplace else { return }
        let rowTwo: CGFloat = 42
        let replaceFieldWidth = max(120, min(320, width * 0.42))
        replaceField.frame = NSRect(x: 10, y: rowTwo, width: replaceFieldWidth, height: rowHeight)
        replaceButton.frame = NSRect(x: replaceField.frame.maxX + 8, y: rowTwo + 1, width: 68, height: 24)
        replaceAllButton.frame = NSRect(x: replaceButton.frame.maxX + 6, y: rowTwo + 1, width: 86, height: 24)
    }

    // MARK: - Actions

    @objc private func caseToggled() {
        isCaseSensitive = caseButton.state == .on
        onQueryChanged?(queryField.stringValue, isCaseSensitive)
    }

    @objc private func nextPressed() {
        onNext?()
    }

    @objc private func previousPressed() {
        onPrevious?()
    }

    @objc private func replacePressed() {
        onReplace?(replaceField.stringValue)
    }

    @objc private func replaceAllPressed() {
        onReplaceAll?(replaceField.stringValue)
    }

    @objc private func closePressed() {
        onClose?()
    }

    override func cancelOperation(_ sender: Any?) {
        onClose?()
    }

    func controlTextDidChange(_ notification: Notification) {
        guard (notification.object as? NSTextField) === queryField else { return }
        onQueryChanged?(queryField.stringValue, isCaseSensitive)
    }
}
