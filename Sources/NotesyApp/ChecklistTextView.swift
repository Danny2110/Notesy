import AppKit

/// A text view where clicking the box of a checklist item toggles it.
///
/// The fastest way to tick something should be the obvious one: click the box.
/// The change goes through `shouldChangeText(in:replacementString:)` and
/// `didChangeText()`, so ⌘Z undoes it and the note saves like any other edit.
final class ChecklistTextView: NSTextView {
    /// Called when a click lands on a `[[Note title]]` link.
    var onOpenNoteLink: ((String) -> Void)?
    /// Toggles the box that covers `character`, returning whether one was hit.
    /// Shared by the click handler and the offscreen test seam.
    @discardableResult
    func toggleChecklist(atCharacter character: Int) -> Bool {
        guard isEditable,
              let toggle = Checklist.toggle(in: string, at: character),
              shouldChangeText(in: toggle.range, replacementString: toggle.replacement) else { return false }
        let selection = selectedRange
        textStorage?.replaceCharacters(in: toggle.range, with: toggle.replacement)
        didChangeText()
        // Keep the caret where it was, shifted only if the box was before it.
        if selection.location > toggle.range.location {
            let shift = toggle.replacement.utf16.count - toggle.range.length
            setSelectedRange(NSRange(location: max(0, selection.location + shift), length: selection.length))
        }
        return true
    }

    override func mouseDown(with event: NSEvent) {
        if toggleIfClickHitBox(event) { return }
        if openLinkIfClickHitOne(event) { return }
        super.mouseDown(with: event)
    }

    /// `layoutManager` bounds are in text-container space, not view space. The
    /// editor uses a 48pt left inset, so comparing a raw view point against a
    /// glyph rect missed every checkbox and link by the inset.
    private func containerPoint(for event: NSEvent) -> CGPoint {
        let viewPoint = convert(event.locationInWindow, from: nil)
        return CGPoint(x: viewPoint.x - textContainerOrigin.x,
                       y: viewPoint.y - textContainerOrigin.y)
    }

    /// True when the click landed inside a wikilink, which opens that note.
    private func openLinkIfClickHitOne(_ event: NSEvent) -> Bool {
        guard let layoutManager, let textContainer else { return false }
        let point = containerPoint(for: event)
        let glyphIndex = layoutManager.glyphIndex(for: point, in: textContainer)
        let bounds = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1),
                                                in: textContainer)
        guard bounds.contains(point) else { return false }
        let character = layoutManager.characterIndexForGlyph(at: glyphIndex)
        guard let title = NoteLinks.title(at: character, in: string) else { return false }
        onOpenNoteLink?(title)
        return true
    }

    /// True when the click landed on the box glyph itself, not merely on the
    /// line: dragging a selection across a checklist must not tick it.
    private func toggleIfClickHitBox(_ event: NSEvent) -> Bool {
        guard isEditable, let layoutManager, let textContainer else { return false }
        let point = containerPoint(for: event)
        let glyphIndex = layoutManager.glyphIndex(for: point, in: textContainer)
        let bounds = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1),
                                                in: textContainer)
        guard bounds.contains(point) else { return false }
        let character = layoutManager.characterIndexForGlyph(at: glyphIndex)
        return toggleChecklist(atCharacter: character)
    }
}
