import AppKit

/// A read-only window that shows one note beside the main window.
///
/// The workspace owns the library, the editor and every save, so a second
/// window must not hold a second copy of the notes: two copies saving the same
/// file is how one of them silently wins and the other's work disappears. This
/// window therefore reads the live note out of the workspace on a short timer,
/// draws it, and hands editing back to the main window with one click. It is the
/// side-by-side reading half of multiple windows, without the split brain.
@MainActor
final class NotePreviewController: NSObject, NSWindowDelegate {
    private let noteID: UUID
    private weak var workspace: NotesWorkspaceView?
    private let window: NSWindow
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let scrollView = NSScrollView()
    private var refreshTimer: Timer?
    /// What was last drawn, so a 0.8 s tick does not rebuild an unchanged page.
    private var drawnFingerprint: String?

    /// Called when the window closes, so the app delegate can forget it.
    var onClose: (() -> Void)?

    init(noteID: UUID, workspace: NotesWorkspaceView) {
        self.noteID = noteID
        self.workspace = workspace

        let frame = NSRect(x: 0, y: 0, width: 620, height: 760)
        window = NSWindow(contentRect: frame,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Notesy"
        window.minSize = NSSize(width: 380, height: 300)
        window.isReleasedWhenClosed = false
        super.init()
        window.delegate = self
        window.contentView = buildContent()

        refresh()
        // Edits in the main window land in its model immediately; this keeps
        // the second window honest without the workspace having to know it
        // exists. A preview is cheap to redraw and only runs while visible.
        let timer = Timer(timeInterval: 0.8, target: self,
                          selector: #selector(refreshTick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    @objc private func refreshTick() {
        refreshIfVisible()
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        refresh()
    }

    func close() {
        window.close()
    }

    /// The view a debug snapshot renders. Offscreen drawing is the only way to
    /// see the window while the screen is locked.
    var contentViewForSnapshot: NSView? { window.contentView }
    var windowFrame: NSRect { window.frame }

    // MARK: - Content

    private func buildContent() -> NSView {
        let content = NSView(frame: NSRect(origin: .zero,
                                           size: window.contentRect(forFrameRect: window.frame).size))
        content.autoresizingMask = [.width, .height]

        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        // The window is a reader, not a sizer: a long title truncates instead of
        // stretching the window to fit itself.
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        subtitleLabel.font = .systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        let editButton = NSButton(title: "Edit in Main Window", target: self,
                                  action: #selector(editInMainWindow))
        editButton.bezelStyle = .rounded
        editButton.translatesAutoresizingMaskIntoConstraints = false

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        // A canvas preview is drawn at 100%, so pinch-to-zoom has to work for a
        // board wider than the window.
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.25
        scrollView.maxMagnification = 2

        for view in [titleLabel, subtitleLabel, editButton, scrollView] {
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            titleLabel.trailingAnchor.constraint(equalTo: editButton.leadingAnchor, constant: -12),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            editButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            editButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            scrollView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        return content
    }

    // MARK: - Drawing the note

    private func refreshIfVisible() {
        guard window.isVisible else { return }
        refresh()
    }

    private func refresh() {
        guard let note = workspace?.previewNote(id: noteID) else {
            titleLabel.stringValue = "Note Not Found"
            subtitleLabel.stringValue = "It was deleted, or the library is locked."
            scrollView.documentView = NSView()
            drawnFingerprint = nil
            return
        }
        window.title = note.title.isEmpty ? "Untitled" : note.title
        titleLabel.stringValue = note.title.isEmpty ? "Untitled" : note.title
        subtitleLabel.stringValue = subtitle(for: note)

        let fingerprint = Self.fingerprint(of: note)
        guard fingerprint != drawnFingerprint else { return }
        drawnFingerprint = fingerprint

        if note.isCanvas {
            showCanvas(note)
        } else if note.isDrawing {
            showDrawing(note)
        } else {
            showText(note)
        }
    }

    private func subtitle(for note: WorkspaceNote) -> String {
        var parts = [note.folder]
        if note.isCanvas { parts.append("Canvas") }
        else if note.isDrawing { parts.append("Drawing") }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        parts.append("Edited " + formatter.string(from: note.modified))
        return parts.joined(separator: " \u{00b7} ")
    }

    private func showText(_ note: WorkspaceNote) {
        let textView: NSTextView
        if let existing = scrollView.documentView as? NSTextView {
            // Typing in the main window ticks this refresh; keep the reader's
            // scroll position and selection instead of rebuilding the page.
            textView = existing
            textView.textStorage?.setAttributedString(Self.attributedBody(note.body))
        } else {
            textView = NSTextView(frame: NSRect(x: 0, y: 0, width: scrollView.contentSize.width, height: 400))
            textView.isEditable = false
            textView.isSelectable = true
            textView.drawsBackground = false
            textView.textContainerInset = NSSize(width: 22, height: 16)
            textView.textContainer?.widthTracksTextView = true
            textView.isVerticallyResizable = true
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            textView.textStorage?.setAttributedString(Self.attributedBody(note.body))
        }
        // The text view has to be as tall as the laid-out text, or the scroll
        // view lets go of everything below the first screenful.
        if let layout = textView.layoutManager, let container = textView.textContainer {
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container).height
            textView.frame.size.height = max(scrollView.contentSize.height,
                                             used + textView.textContainerInset.height * 2)
        }
        scrollView.documentView = textView
    }

    /// A note as styled text: headings, lists and paragraphs, with the plain
    /// body the editor stores. The editor is plain text, so this preview is the
    /// one place the shape of a note shows.
    static func attributedBody(_ body: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.paragraphSpacing = 4
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]
        let lines = body.components(separatedBy: "\n")
        for (index, line) in lines.enumerated() {
            let suffix = index == lines.count - 1 ? "" : "\n"
            let hashes = line.prefix { $0 == "#" }.count
            let heading = hashes > 0 && hashes <= 6 && line.count > hashes
            if heading {
                let text = String(line.dropFirst(hashes)).trimmingCharacters(in: .whitespaces)
                let size: CGFloat = hashes == 1 ? 21 : hashes == 2 ? 18 : 15.5
                result.append(NSAttributedString(string: text + suffix, attributes: [
                    .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                    .foregroundColor: NSColor.labelColor,
                    .paragraphStyle: paragraph
                ]))
            } else {
                result.append(NSAttributedString(string: line + suffix, attributes: base))
            }
        }
        return result
    }

    private func showCanvas(_ note: WorkspaceNote) {
        // Keep the reader's place when the board changes under them.
        let previousOrigin = scrollView.documentVisibleRect.origin
        let previousMagnification = scrollView.magnification
        let board = CanvasBoardPreviewView(blocks: note.canvasBlocks, connections: note.connections)
        scrollView.documentView = board
        scrollView.magnification = previousMagnification
        board.frame = NSRect(origin: .zero, size: board.fittingSize)
        let clip = scrollView.contentView
        let x = max(0, (clip.bounds.width - board.frame.width) / 2)
        let y = max(0, (clip.bounds.height - board.frame.height) / 2)
        board.frame.origin = NSPoint(x: x, y: y)
        if previousOrigin != .zero {
            scrollView.contentView.scroll(to: previousOrigin)
        }
    }

    private func showDrawing(_ note: WorkspaceNote) {
        let image = note.drawingPreviewFile.flatMap { DrawingMedia.image(for: $0) }
            ?? note.drawingFile.flatMap { DrawingMedia.image(for: $0) }
        let imageView = NSImageView(frame: NSRect(origin: .zero, size: scrollView.contentSize))
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image = image
        imageView.autoresizingMask = [.width, .height]
        scrollView.documentView = imageView
    }

    private static func fingerprint(of note: WorkspaceNote) -> String {
        var parts = [note.id.uuidString, note.title, note.body,
                     String(note.canvasBlocks.count), String(note.connections.count)]
        for block in note.canvasBlocks {
            parts.append([block.text, block.body, block.assetName ?? "",
                          String(block.position.x), String(block.position.y),
                          String(block.size.width), String(block.size.height)].joined(separator: "|"))
        }
        return String(parts.joined(separator: "\u{1F}").hashValue)
    }

    // MARK: - Actions

    @objc private func editInMainWindow() {
        workspace?.openNoteInMainWindow(id: noteID)
        close()
    }

    func windowWillClose(_ notification: Notification) {
        refreshTimer?.invalidate()
        refreshTimer = nil
        onClose?()
    }
}

/// The board at 100%, on paper, for the preview window.
private final class CanvasBoardPreviewView: NSView {
    private let renderer: CanvasBoardRenderer

    init(blocks: [NoteBlock], connections: [NoteConnection]) {
        renderer = CanvasBoardRenderer(blocks: blocks, connections: connections)
        super.init(frame: NSRect(origin: .zero, size: renderer.boardSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(blocks:connections:)") }

    override var isFlipped: Bool { true }

    override var fittingSize: NSSize {
        NSSize(width: max(240, renderer.boardSize.width),
               height: max(200, renderer.boardSize.height))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        renderer.draw(scale: 1, origin: .zero)
    }
}
