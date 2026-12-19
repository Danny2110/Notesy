import AppKit

/// Printing and PDF export for a canvas.
///
/// A canvas has no page on screen: cards sit wherever they were dropped, at
/// whatever size they were dragged to, joined by connections. Export has to
/// invent a page, so it uses the bounding box of the cards, scaled to fit a
/// sheet, with the note's title as a header.
///
/// The view draws from the stored blocks rather than screenshotting the live
/// canvas. That means a canvas exports the same whether or not it is on screen,
/// the text stays vector-sharp in the PDF, and a card that is scrolled out of
/// view is still on the page. The look follows the card on the desk — title at
/// the top, image behind it, body below — but on white paper with black text,
/// because glass and a dotted grid are a screen, not a sheet.
///
/// Two layouts share that renderer:
/// - **fit to page** keeps the whole board on one sheet, shrinking as needed;
/// - **actual size** prints the board at the size its author chose, tiled over
///   as many sheets as it needs. A forty-card board on one page turns 13 pt
///   cards into 5 pt text; tiling is the difference between readable and not.
enum CanvasExport {
    /// Padding around the outermost cards, so a card against the edge of the
    /// board does not print flush against the page margin.
    static let padding: CGFloat = 32

    /// How much neighbouring tiles share, so a card cut by a page seam is
    /// continued in full at the edge of the next sheet instead of vanishing
    /// into the gutter.
    static let tileOverlap: CGFloat = 16

    /// Which page strategy an export uses.
    enum Layout: String, CaseIterable, Sendable {
        case fitToPage
        case actualSize

        var title: String {
            switch self {
            case .fitToPage: return "Fit to Page"
            case .actualSize: return "Actual Size (Multiple Pages)"
            }
        }
    }

    /// The smallest box that holds every card, in canvas coordinates
    /// (origin at the canvas's top-left, y growing downward).
    static func contentBounds(for blocks: [NoteBlock], padding: CGFloat = CanvasExport.padding) -> NSRect {
        guard let first = blocks.first else {
            return NSRect(x: 0, y: 0, width: 900, height: 600)
        }
        var union = NSRect(x: first.position.x, y: first.position.y,
                           width: first.size.width, height: first.size.height)
        for block in blocks.dropFirst() {
            union = union.union(NSRect(x: block.position.x, y: block.position.y,
                                       width: block.size.width, height: block.size.height))
        }
        // A zero-sized board would divide by zero when fitting it to paper.
        if union.width < 1 || union.height < 1 {
            union.size = NSSize(width: max(1, union.width), height: max(1, union.height))
        }
        return union.insetBy(dx: -padding, dy: -padding)
    }

    /// How much to shrink the board so it fits the sheet. Never enlarges: a
    /// three-card canvas printed at 100% is the size its author chose.
    static func scale(forContent content: NSSize, in page: NSSize) -> CGFloat {
        guard content.width > 0, content.height > 0, page.width > 0, page.height > 0 else { return 1 }
        return min(1, min(page.width / content.width, page.height / content.height))
    }

    /// How a board is cut into sheets at 100%.
    ///
    /// Tiles are page-sized and read left to right, top to bottom, the same
    /// order the cards read in. The last column and row are cropped to what is
    /// left of the board, so an 8 pt overhang does not waste a whole sheet.
    struct Pagination: Equatable {
        let columns: Int
        let rows: Int
        let boardSize: NSSize
        let stepX: CGFloat
        let stepY: CGFloat

        var pageCount: Int { max(1, columns * rows) }

        /// Top-left corner of a tile in board coordinates. 0-based.
        func boardOrigin(page: Int) -> NSPoint {
            guard columns > 0, rows > 0 else { return .zero }
            let index = min(max(page, 0), pageCount - 1)
            let column = index % columns
            let row = index / columns
            return NSPoint(x: CGFloat(column) * stepX, y: CGFloat(row) * stepY)
        }
    }

    static func pagination(board: NSSize, page: NSSize,
                           overlap: CGFloat = CanvasExport.tileOverlap) -> Pagination {
        let boardWidth = max(1, board.width)
        let boardHeight = max(1, board.height)
        let pageWidth = max(1, page.width)
        let pageHeight = max(1, page.height)
        // Neighbouring tiles share `overlap`, so the stride is the page minus
        // the shared band. Keeping at least one point of stride means a page
        // narrower than the overlap still advances.
        let strideX = max(1, pageWidth - max(0, min(overlap, pageWidth - 1)))
        let strideY = max(1, pageHeight - max(0, min(overlap, pageHeight - 1)))
        let columns = max(1, Int(ceil((boardWidth - overlap) / strideX)))
        let rows = max(1, Int(ceil((boardHeight - overlap) / strideY)))
        return Pagination(columns: columns, rows: rows,
                          boardSize: NSSize(width: boardWidth, height: boardHeight),
                          stepX: strideX, stepY: strideY)
    }

    /// Cards in the order a person would read them: bands from the top of the
    /// board, left to right inside a band. Exact y values would interleave two
    /// cards that are visually side by side, so cards within a band-height of
    /// each other count as the same row.
    static func readingOrder(_ blocks: [NoteBlock]) -> [NoteBlock] {
        let bandHeight: CGFloat = 40
        return blocks.sorted { a, b in
            let bandA = Int((a.position.y / bandHeight).rounded())
            let bandB = Int((b.position.y / bandHeight).rounded())
            if bandA != bandB { return bandA < bandB }
            return a.position.x < b.position.x
        }
    }

    /// A canvas as text: the note's title, then each card's title and body in
    /// reading order. Empty cards carry nothing to export and are skipped.
    static func plainText(title: String, blocks: [NoteBlock]) -> String {
        var parts: [String] = [title]
        for block in readingOrder(blocks) {
            let cardTitle = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = block.body.trimmingCharacters(in: .whitespacesAndNewlines)
            if cardTitle.isEmpty && body.isEmpty { continue }
            parts.append([cardTitle, body].filter { !$0.isEmpty }.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n\n") + "\n"
    }

    /// The same text as Markdown, with cards as headings so a long canvas keeps
    /// its structure when pasted into a document.
    static func markdown(title: String, blocks: [NoteBlock]) -> String {
        var parts: [String] = ["# \(title)"]
        for block in readingOrder(blocks) {
            let cardTitle = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = block.body.trimmingCharacters(in: .whitespacesAndNewlines)
            if cardTitle.isEmpty && body.isEmpty { continue }
            parts.append(cardTitle.isEmpty ? body : "## \(cardTitle)\n\n\(body)".trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return parts.joined(separator: "\n\n") + "\n"
    }
}

/// Draws the board itself — connections under cards, each card's picture,
/// title, button and body — into any rectangle at any scale.
///
/// A single sheet centres it, a tiled sheet offsets it, and the preview window
/// draws it at 100% inside a scroll view. One renderer keeps all three honest.
final class CanvasBoardRenderer {
    let blocks: [NoteBlock]
    let connections: [NoteConnection]
    /// Bounding box of the cards plus padding, in canvas coordinates.
    let content: NSRect

    init(blocks: [NoteBlock], connections: [NoteConnection]) {
        self.blocks = blocks
        self.connections = connections
        self.content = CanvasExport.contentBounds(for: blocks)
    }

    var boardSize: NSSize { content.size }

    /// Draws the board so its top-left (`content.origin`) lands on `origin`.
    /// Cards outside the clip are skipped by the caller's clip, not here — a
    /// clipped card is still drawn, which keeps a seam honest.
    func draw(scale: CGFloat, origin: NSPoint) {
        guard scale > 0 else { return }
        drawConnections(scale: scale, origin: origin)
        for block in blocks {
            drawCard(block, scale: scale, origin: origin)
        }
    }

    /// Connections first, so cards sit on top of their own lines.
    private func drawConnections(scale: CGFloat, origin: NSPoint) {
        guard !connections.isEmpty else { return }
        var centers: [UUID: NSPoint] = [:]
        for block in blocks {
            centers[block.id] = NSPoint(x: origin.x + (block.position.x - content.minX) * scale + block.size.width * scale / 2,
                                        y: origin.y + (block.position.y - content.minY) * scale + block.size.height * scale / 2)
        }
        let path = NSBezierPath()
        for connection in connections {
            let start: NSPoint?
            let end: NSPoint?
            if let source = connection.sourceID, let destination = connection.destinationID,
               let a = centers[source], let b = centers[destination] {
                start = a
                end = b
            } else if let pointA = connection.startPoint, let pointB = connection.endPoint {
                start = NSPoint(x: origin.x + (pointA.x - content.minX) * scale,
                                y: origin.y + (pointA.y - content.minY) * scale)
                end = NSPoint(x: origin.x + (pointB.x - content.minX) * scale,
                              y: origin.y + (pointB.y - content.minY) * scale)
            } else {
                start = nil
                end = nil
            }
            guard let start, let end else { continue }
            path.move(to: start)
            path.line(to: end)
        }
        NSColor.black.withAlphaComponent(0.28).setStroke()
        path.lineWidth = max(0.75, 1.4 * scale)
        path.stroke()
    }

    private func drawCard(_ block: NoteBlock, scale: CGFloat, origin: NSPoint) {
        let rect = NSRect(x: origin.x + (block.position.x - content.minX) * scale,
                          y: origin.y + (block.position.y - content.minY) * scale,
                          width: max(1, block.size.width * scale),
                          height: max(1, block.size.height * scale))
        let radius = min(10, max(3, 10 * scale))

        let card = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSColor.white.setFill()
        card.fill()

        if let image = CanvasImageMedia.image(for: block) {
            draw(image, in: rect, radius: radius)
            // The screen keeps text legible with glass; paper has no glass.
            NSColor.white.withAlphaComponent(0.55).setFill()
            card.fill()
        }

        NSColor.black.withAlphaComponent(0.22).setStroke()
        card.lineWidth = 0.75
        card.stroke()

        let inset = max(5, 14 * scale)
        let titleFont = NSFont.systemFont(ofSize: max(5, 15 * scale), weight: .semibold)
        let bodyFont = NSFont.systemFont(ofSize: max(4.5, 13 * scale))
        let titleHeight = min(54, max(30, rect.height * 0.28)) * scale
        let titleRect = NSRect(x: rect.minX + inset, y: rect.minY + 12 * scale,
                               width: max(1, rect.width - inset * 2), height: max(1, titleHeight))
        drawText(block.text, in: titleRect, font: titleFont, color: .black)

        var bodyTop = titleRect.maxY + 4 * scale
        if let button = block.button {
            let pillHeight = max(12, 26 * scale)
            let pill = NSRect(x: rect.minX + inset, y: bodyTop,
                              width: max(1, rect.width - inset * 2), height: pillHeight)
            let pillPath = NSBezierPath(roundedRect: pill, xRadius: pillHeight / 2, yRadius: pillHeight / 2)
            NSColor.black.withAlphaComponent(0.06).setFill()
            pillPath.fill()
            NSColor.black.withAlphaComponent(0.25).setStroke()
            pillPath.lineWidth = 0.5
            pillPath.stroke()
            let label = NSAttributedString(string: button.title, attributes: [
                .font: NSFont.systemFont(ofSize: max(4.5, 11 * scale), weight: .medium),
                .foregroundColor: NSColor.black.withAlphaComponent(0.8)
            ])
            let labelSize = label.size()
            label.draw(at: NSPoint(x: pill.midX - labelSize.width / 2,
                                   y: pill.midY - labelSize.height / 2))
            bodyTop = pill.maxY + 6 * scale
        }

        let bodyRect = NSRect(x: rect.minX + inset, y: bodyTop,
                              width: max(1, rect.width - inset * 2),
                              height: max(1, rect.maxY - 12 * scale - bodyTop))
        drawText(block.body, in: bodyRect, font: bodyFont, color: NSColor.black.withAlphaComponent(0.82))
    }

    private func draw(_ image: NSImage, in rect: NSRect, radius: CGFloat) {
        guard image.size.width > 0, image.size.height > 0 else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
        let scale = max(rect.width / image.size.width, rect.height / image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        image.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                              width: size.width, height: size.height))
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawText(_ string: String, in rect: NSRect, font: NSFont, color: NSColor) {
        guard !string.isEmpty, rect.width > 1, rect.height > 1 else { return }
        let paragraph = NSMutableParagraphStyle()
        // Word wrapping, not a single truncated line: a card's body is the
        // reason it exists, and it has to be readable on paper.
        paragraph.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]
        NSAttributedString(string: string, attributes: attributes)
            .draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

/// One sheet of paper holding a whole canvas, or one tile of it.
///
/// Sized to the printable area it is given, so the same view serves "Export as
/// PDF" and "Print": the PDF write-out treats it as a single page, and the print
/// panel gets a page that already fits.
final class CanvasExportView: NSView {
    private let noteTitle: String
    private let renderer: CanvasBoardRenderer
    private let pageSize: NSSize
    private let layout: CanvasExport.Layout
    /// 0-based tile index. Only meaningful for `actualSize`.
    private let pageIndex: Int
    private let pagination: CanvasExport.Pagination?

    /// Space reserved for the header and for the page margins inside the view.
    private let sideInset: CGFloat = 36
    private let headerTop: CGFloat = 22
    private let contentTop: CGFloat = 66
    private let bottomInset: CGFloat = 26

    init(title: String, blocks: [NoteBlock], connections: [NoteConnection],
         pageSize: NSSize,
         layout: CanvasExport.Layout = .fitToPage,
         pageIndex: Int = 0) {
        self.noteTitle = title
        let renderer = CanvasBoardRenderer(blocks: blocks, connections: connections)
        self.renderer = renderer
        self.pageSize = pageSize
        self.layout = layout
        self.pageIndex = max(0, pageIndex)
        // Same insets as `contentArea`, computed before `super.init` so the
        // number of sheets is fixed for the life of the view.
        let area = NSSize(width: max(1, pageSize.width - 36 * 2),
                          height: max(1, pageSize.height - 66 - 26))
        self.pagination = layout == .actualSize
            ? CanvasExport.pagination(board: renderer.boardSize, page: area)
            : nil
        super.init(frame: NSRect(origin: .zero, size: pageSize))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(title:blocks:connections:pageSize:)") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    /// The rectangle the cards are drawn into, inside the page.
    private var contentArea: NSRect {
        NSRect(x: sideInset, y: contentTop,
               width: max(1, pageSize.width - sideInset * 2),
               height: max(1, pageSize.height - contentTop - bottomInset))
    }

    /// How many sheets this export needs: one when fitted, more when the board
    /// is printed at the size it was drawn.
    var pageCount: Int { pagination?.pageCount ?? 1 }

    /// Fit of the board on this sheet. Exposed so the export path and tests can
    /// agree on how a canvas lands on paper. Actual size is always 1:1.
    var drawingScale: CGFloat {
        switch layout {
        case .fitToPage:
            return CanvasExport.scale(forContent: renderer.boardSize, in: contentArea.size)
        case .actualSize:
            return 1
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        drawHeader()
        let scale = drawingScale
        let area = contentArea
        let board = NSSize(width: renderer.boardSize.width * scale,
                           height: renderer.boardSize.height * scale)
        let origin: NSPoint
        if let pagination, layout == .actualSize {
            let tile = pagination.boardOrigin(page: pageIndex)
            origin = NSPoint(x: area.minX - tile.x, y: area.minY - tile.y)
        } else {
            origin = NSPoint(x: area.midX - board.width / 2,
                             y: area.minY + max(0, (area.height - board.height) / 2))
        }
        // A tile must not paint over its neighbour's header or margin.
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: area).addClip()
        renderer.draw(scale: scale, origin: origin)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawHeader() {
        let title = noteTitle.isEmpty ? "Untitled Canvas" : noteTitle
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
            .foregroundColor: NSColor.black
        ]
        NSAttributedString(string: title, attributes: attributes)
            .draw(in: NSRect(x: sideInset, y: headerTop, width: pageSize.width - sideInset * 2, height: 24))

        var subtitle = "Canvas \u{00b7} \(renderer.blocks.count) \(renderer.blocks.count == 1 ? "card" : "cards")"
        if pageCount > 1 { subtitle += " \u{00b7} Page \(pageIndex + 1) of \(pageCount)" }
        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9),
            .foregroundColor: NSColor.black.withAlphaComponent(0.55)
        ]
        NSAttributedString(string: subtitle, attributes: subtitleAttributes)
            .draw(in: NSRect(x: sideInset, y: headerTop + 26, width: pageSize.width - sideInset * 2, height: 14))

        NSColor.black.withAlphaComponent(0.18).setFill()
        NSRect(x: sideInset, y: contentTop - 14, width: pageSize.width - sideInset * 2, height: 1).fill()
    }

    /// Vector PDF of the sheet, for File ▸ Export ▸ PDF… and for tests.
    func pdfData() -> Data {
        dataWithPDF(inside: bounds)
    }

    /// Raster copy, for File ▸ Export ▸ Image as PNG…
    ///
    /// The bitmap context this draws into is not flipped, unlike the view, so
    /// the image is rendered through a flipped `NSImage` handler: otherwise a
    /// card's title lands under its body and the header at the foot of the page.
    func pngData(pixelScale: CGFloat = 2) -> Data? {
        let target = NSSize(width: max(1, bounds.width * pixelScale),
                            height: max(1, bounds.height * pixelScale))
        let image = NSImage(size: target, flipped: true) { [self] _ in
            NSGraphicsContext.current?.cgContext.scaleBy(x: pixelScale, y: pixelScale)
            draw(bounds)
            return true
        }
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

/// The whole board at actual size, stacked as as many sheets as it needs.
///
/// AppKit paginates a tall view through `knowsPageRange`/`rectForPage`, which
/// is what makes "Print at Actual Size" send more than one page to the printer.
/// `pdfData()` writes the same pages through a PDF context, so the exported file
/// and the print job are the same document.
final class CanvasPagesView: NSView {
    private let pages: [CanvasExportView]
    let pageSize: NSSize

    init(title: String, blocks: [NoteBlock], connections: [NoteConnection],
         pageSize: NSSize) {
        self.pageSize = pageSize
        let first = CanvasExportView(title: title, blocks: blocks, connections: connections,
                                     pageSize: pageSize, layout: .actualSize)
        let count = first.pageCount
        self.pages = (0..<count).map { index in
            index == 0
                ? first
                : CanvasExportView(title: title, blocks: blocks, connections: connections,
                                   pageSize: pageSize, layout: .actualSize, pageIndex: index)
        }
        super.init(frame: NSRect(x: 0, y: 0,
                                 width: pageSize.width,
                                 height: pageSize.height * CGFloat(max(1, count))))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(title:blocks:connections:pageSize:)") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    var pageCount: Int { pages.count }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: pages.count)
        return true
    }

    /// 1-based, as AppKit asks. Page 1 is the top sheet.
    override func rectForPage(_ page: Int) -> NSRect {
        NSRect(x: 0, y: CGFloat(max(0, page - 1)) * pageSize.height,
               width: pageSize.width, height: pageSize.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        for (index, page) in pages.enumerated() {
            let rect = rectForPage(index + 1)
            guard rect.intersects(dirtyRect) else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.translateBy(x: rect.minX, y: rect.minY)
            page.draw(page.bounds)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    /// Multi-page vector PDF, one sheet per tile.
    func pdfData() -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return Data() }
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }
        for page in pages {
            context.beginPDFPage(nil)
            // CGPDFContext starts bottom-left; flipping here gives the page view
            // the top-down space it draws in.
            context.saveGState()
            context.translateBy(x: 0, y: pageSize.height)
            context.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            page.draw(page.bounds)
            NSGraphicsContext.restoreGraphicsState()
            context.restoreGState()
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
