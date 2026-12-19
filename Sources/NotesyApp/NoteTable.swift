import AppKit

/// Real rich-text tables for the note editor.
///
/// A table is a run of paragraphs carrying `NSTextTableBlock` paragraph styles
/// that all point at one `NSTextTable`. AppKit then draws the grid, lets the
/// member type inside each cell and walks cell-to-cell with Tab. The plain
/// note body still records the cell text (so search and exports keep working);
/// the table geometry is archived as optional RTF on the note.
@MainActor
enum NoteTable {
    static let defaultColumns = 3
    static let defaultRows = 3
    static let minColumns = 1
    static let maxColumns = 12
    static let minRows = 2
    static let maxRows = 20

    struct Size: Equatable {
        let columns: Int
        let rows: Int
    }

    struct Insertion {
        let attributed: NSAttributedString
        /// Offset into `attributed` where the caret belongs: the first cell
        /// below the header row.
        let caretOffset: Int
    }

    /// Keeps a requested size inside the range the table picker offers, so a
    /// mistyped number can never build a giant grid.
    static func clamped(columns: Int, rows: Int) -> Size {
        Size(columns: min(max(columns, minColumns), maxColumns),
             rows: min(max(rows, minRows), maxRows))
    }

    static func insertion(columns: Int = defaultColumns, rows: Int = defaultRows) -> Insertion {
        let size = clamped(columns: columns, rows: rows)
        let columns = size.columns
        let rows = size.rows
        let table = NSTextTable()
        table.numberOfColumns = columns
        table.layoutAlgorithm = .automaticLayoutAlgorithm
        table.collapsesBorders = true
        table.hidesEmptyCells = false
        table.setValue(100, type: .percentageValueType, for: .width)
        table.backgroundColor = nil

        let result = NSMutableAttributedString()
        var caretOffset = 0
        let bodyFont = NSFont.systemFont(ofSize: 13)
        let headerFont = NSFont.systemFont(ofSize: 13, weight: .semibold)

        for row in 0..<rows {
            for column in 0..<columns {
                if row == 1 && column == 0 {
                    caretOffset = result.length
                }
                let block = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1,
                                             startingColumn: column, columnSpan: 1)
                block.setWidth(7, type: .absoluteValueType, for: .padding)
                block.setWidth(0.75, type: .absoluteValueType, for: .border)
                block.setBorderColor(.separatorColor)
                block.verticalAlignment = .top
                block.backgroundColor = row == 0 ? NSColor.labelColor.withAlphaComponent(0.06) : nil

                let paragraph = NSMutableParagraphStyle()
                paragraph.textBlocks = [block]
                paragraph.paragraphSpacing = 0

                let text = (row == 0 ? "Column \(column + 1)" : "") + "\n"
                let attributes: [NSAttributedString.Key: Any] = [
                    .paragraphStyle: paragraph,
                    .font: row == 0 ? headerFont : bodyFont,
                    .foregroundColor: NSColor.labelColor
                ]
                result.append(NSAttributedString(string: text, attributes: attributes))
            }
        }

        // A normal empty paragraph after the grid so the member can keep
        // typing below the table without landing in the last cell.
        let tail = NSMutableParagraphStyle()
        tail.paragraphSpacing = 0
        result.append(NSAttributedString(string: "\n", attributes: [
            .paragraphStyle: tail,
            .font: NSFont.systemFont(ofSize: 15),
            .foregroundColor: NSColor.labelColor
        ]))
        return Insertion(attributed: result, caretOffset: caretOffset)
    }

    /// True when any paragraph in `storage` belongs to a text table.
    static func containsTable(in storage: NSTextStorage) -> Bool {
        guard storage.length > 0 else { return false }
        var found = false
        storage.enumerateAttribute(.paragraphStyle,
                                   in: NSRange(location: 0, length: storage.length),
                                   options: []) { value, _, stop in
            guard let paragraph = value as? NSParagraphStyle else { return }
            if paragraph.textBlocks.contains(where: { $0 is NSTextTableBlock }) {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    /// RTF for a note that holds a table, or nil for plain notes so their
    /// stored payload stays exactly as small as it was before tables existed.
    static func archivedRTF(from storage: NSTextStorage) -> Data? {
        guard containsTable(in: storage) else { return nil }
        return rtf(from: storage)
    }

    /// Archives whatever is in the editor as RTF (used when the note already
    /// carries a table and its cells are being edited).
    static func rtf(from storage: NSTextStorage) -> Data? {
        guard storage.length > 0 else { return nil }
        return try? storage.data(from: NSRange(location: 0, length: storage.length),
                                 documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    /// Restores an archived rich body. Returns nil if the archive is not
    /// readable so the caller can fall back to the plain body.
    static func attributed(fromRTF data: Data) -> NSAttributedString? {
        try? NSAttributedString(data: data,
                                options: [.documentType: NSAttributedString.DocumentType.rtf],
                                documentAttributes: nil)
    }
}
