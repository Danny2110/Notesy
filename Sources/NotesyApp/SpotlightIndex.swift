import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

/// Note titles and snippets in Spotlight.
///
/// Local only: the index lives on this Mac, nothing leaves it. Each result
/// carries `notesy://note/<id>`, so choosing it opens the note in the app.
@MainActor
enum SpotlightIndex {
    private static let domain = "com.notesy.app.notes"
    /// Reindexing 300 notes on every keystroke would be wasteful; the debounced
    /// save path calls this, and this waits before speaking to Spotlight again.
    private static var lastIndexed = Date.distantPast
    private static let minimumInterval: TimeInterval = 20

    static func update(notes: [WorkspaceNote], force: Bool = false) {
        let now = Date()
        guard force || now.timeIntervalSince(lastIndexed) > minimumInterval else { return }
        lastIndexed = now

        let items = notes.filter { !$0.isTrashed }.map(item(for:))
        let index = CSSearchableIndex.default()
        // Delete first so a note removed from the library (or trashed) stops
        // appearing, rather than lingering as a dead result.
        let debug = ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_SPOTLIGHT"] != nil
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { deleteError in
            CSSearchableIndex.default().indexSearchableItems(items) { error in
                guard debug else { return }
                let message = "spotlight: \(items.count) items, index error: "
                    + (error?.localizedDescription ?? "none")
                    + ", delete error: " + (deleteError?.localizedDescription ?? "none") + "\n"
                FileHandle.standardError.write(Data(message.utf8))
            }
        }
    }

    /// Debug-only: asks Spotlight for what it actually holds, which is the only
    /// proof that indexing worked. `mdfind` cannot see app-contributed items.
    static func reportIndexedCount(completion: @escaping (Int) -> Void) {
        let query = CSSearchQuery(queryString: "kMDItemDomainIdentifier == \"\(domain)\"", attributes: nil)
        var count = 0
        // Always report, even when CoreSpotlight silently returns nothing.
        query.foundItemsHandler = { items in count += items.count }
        query.completionHandler = { _ in completion(count) }
        query.start()
    }

    private static func item(for note: WorkspaceNote) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = note.title.isEmpty ? "Untitled" : note.title
        if note.isLocked {
            // A locked note's body must not become a Spotlight snippet: the
            // search index is readable without unlocking anything.
            attributes.contentDescription = "Locked note"
            attributes.keywords = NoteTags.tags(in: note.title)
        } else {
            attributes.contentDescription = String(note.body.prefix(300))
            attributes.textContent = note.body
            attributes.keywords = note.allTags
        }
        attributes.contentCreationDate = note.modified
        attributes.contentModificationDate = note.modified
        let item = CSSearchableItem(uniqueIdentifier: "note-\(note.id.uuidString)",
                                    domainIdentifier: domain,
                                    attributeSet: attributes)
        attributes.contentURL = URL(string: "notesy://note/\(note.id.uuidString)")
        return item
    }
}
