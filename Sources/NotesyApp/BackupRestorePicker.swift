import AppKit

/// The two popups inside the "Restore Note from Backup" alert: which daily
/// snapshot, and which note in it.
///
/// Snapshots are decrypted lazily and cached, so opening the alert costs one
/// decrypt and switching dates costs one more — never all seven.
@MainActor
final class BackupRestorePicker: NSObject {
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 92))
    private let datePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let notePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let detailLabel = NSTextField(labelWithString: "")
    private let folder: URL
    private var names: [String] = []
    private var cache: [String: (saved: SavedNotes, assets: [NoteAsset])] = [:]
    /// Notes that can be restored from the chosen snapshot, newest first.
    private(set) var notes: [WorkspaceNote] = []

    init(folder: URL, names: [String]) {
        self.folder = folder
        self.names = names
        super.init()
        build()
    }

    private func build() {
        let dateLabel = NSTextField(labelWithString: "Snapshot")
        dateLabel.frame = NSRect(x: 0, y: 66, width: 70, height: 18)
        datePopup.frame = NSRect(x: 74, y: 62, width: 386, height: 25)
        datePopup.target = self
        datePopup.action = #selector(dateChanged(_:))
        for name in names {
            datePopup.addItem(withTitle: name
                .replacingOccurrences(of: LibraryBackup.filePrefix, with: "")
                .replacingOccurrences(of: LibraryBackup.fileSuffix, with: ""))
        }

        let noteLabel = NSTextField(labelWithString: "Note")
        noteLabel.frame = NSRect(x: 0, y: 32, width: 70, height: 18)
        notePopup.frame = NSRect(x: 74, y: 28, width: 386, height: 25)

        detailLabel.frame = NSRect(x: 0, y: 2, width: 460, height: 18)
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingTail

        for subview in [dateLabel, datePopup, noteLabel, notePopup, detailLabel] {
            view.addSubview(subview)
        }
        reloadNotes()
    }

    var selectedDate: String {
        let raw = datePopup.titleOfSelectedItem ?? ""
        return raw.isEmpty ? "" : raw
    }

    var selectedNote: WorkspaceNote? {
        let index = notePopup.indexOfSelectedItem
        guard notes.indices.contains(index) else { return nil }
        return notes[index]
    }

    /// Asset bytes for the chosen snapshot, needed by drawing notes.
    var selectedAssets: [NoteAsset] {
        cache[selectedDate]?.assets ?? []
    }

    @objc private func dateChanged(_ sender: Any?) {
        reloadNotes()
    }

    private func reloadNotes() {
        notePopup.removeAllItems()
        notes = []
        guard let snapshot = snapshot(for: selectedDate) else {
            notePopup.addItem(withTitle: "Could not read this snapshot")
            notePopup.isEnabled = false
            detailLabel.stringValue = ""
            return
        }
        // Newest first: a restore is usually about something recent.
        notes = snapshot.saved.notes
            .filter { !$0.isTrashed }
            .sorted { $0.modified > $1.modified }
        for note in notes {
            let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
            notePopup.addItem(withTitle: title.isEmpty ? "Untitled" : title)
        }
        notePopup.isEnabled = !notes.isEmpty
        detailLabel.stringValue = notes.isEmpty
            ? "No notes in this snapshot."
            : "\(notes.count) notes. Restoring adds a copy and leaves your current note untouched."
    }

    private func snapshot(for date: String) -> (saved: SavedNotes, assets: [NoteAsset])? {
        if let cached = cache[date] { return cached }
        let name = LibraryBackup.filePrefix + date + LibraryBackup.fileSuffix
        guard names.contains(name),
              let inspected = NoteStore.shared.inspect(url: folder.appendingPathComponent(name)) else { return nil }
        let value = (inspected.saved, inspected.envelope.assets)
        cache[date] = value
        return value
    }
}
