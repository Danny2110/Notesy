import Foundation

/// Rules that keep one encrypted file safe when there is more than one copy of
/// it: daily snapshots, merging a second library in, and refusing to write over
/// a file that changed elsewhere.
///
/// Everything here is pure — names and decisions, no disk access — so the rules
/// can be tested without touching a real library.
enum LibraryBackup {
    /// Folder name inside Application Support where snapshots are kept.
    static let folderName = "Backups"
    static let filePrefix = "Notesy-"
    static let fileSuffix = ".nty"

    /// How many daily snapshots to keep. At ~1.5 MB each this is a few
    /// megabytes for a week of history.
    static let limit = 7

    /// `Notesy-2026-11-15.nty` — one snapshot per calendar day.
    static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return String(format: "%@%04d-%02d-%02d%@", filePrefix, year, month, day, fileSuffix)
    }

    /// True for `Notesy-YYYY-MM-DD.nty` only. One-off backups made before an
    /// import are named differently and must not use up the daily slots.
    static func isDailySnapshot(_ name: String) -> Bool {
        guard name.hasPrefix(filePrefix), name.hasSuffix(fileSuffix) else { return false }
        let middle = name.dropFirst(filePrefix.count).dropLast(fileSuffix.count)
        let parts = middle.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return false }
        return middle.allSatisfy { $0.isNumber || $0 == "-" }
    }

    /// Snapshot names, newest first.
    static func sorted(_ names: [String]) -> [String] {
        names.filter(isDailySnapshot).sorted(by: >)
    }

    /// Names to delete so at most `limit` snapshots remain, newest kept.
    static func namesToRemove(_ names: [String], limit: Int = limit) -> [String] {
        guard limit > 0 else { return sorted(names) }
        return Array(sorted(names).dropFirst(limit))
    }
}

/// Two libraries, one library: adding a second copy without losing either side.
enum LibraryMerge {
    /// The newest modification date anywhere in a set of notes.
    static func newestModified(in notes: [WorkspaceNote]) -> Date? {
        notes.map(\.modified).max()
    }

    /// Notes are matched by identity. When both sides have a note, the newer
    /// edit wins; notes that exist on one side only are kept. Folders are
    /// unioned in order, local first.
    static func merge(local: SavedNotes, incoming: SavedNotes) -> SavedNotes {
        var byID: [UUID: WorkspaceNote] = [:]
        for note in local.notes {
            byID[note.id] = note
        }
        for note in incoming.notes {
            if let existing = byID[note.id] {
                if note.modified > existing.modified {
                    byID[note.id] = note
                }
            } else {
                byID[note.id] = note
            }
        }
        // Preserve local order, then append incoming notes the local library
        // never had, so a merge doesn't reshuffle the list.
        var ordered: [WorkspaceNote] = local.notes.map { byID[$0.id] ?? $0 }
        let localIDs = Set(local.notes.map(\.id))
        for note in incoming.notes where !localIDs.contains(note.id) {
            if let merged = byID[note.id] {
                ordered.append(merged)
            }
        }
        var folders = local.folders
        for folder in incoming.folders where !folders.contains(folder) {
            folders.append(folder)
        }
        // Saved searches are library-level shortcuts, not per-note data, so a
        // merge unions them rather than letting one side overwrite the other.
        // Two searches with the same name are the same shortcut under a
        // different identity, so the name is what decides uniqueness.
        var searches = local.savedSearches
        for search in incoming.savedSearches where !searches.contains(where: { $0.name == search.name }) {
            searches.append(search)
        }
        return SavedNotes(notes: ordered, folders: folders, savedSearches: searches)
    }
}

/// iCloud leaves a second file behind when two Macs write at once. Those copies
/// used to be invisible; these rules make them findable.
enum LibraryConflicts {
    /// The live library's file name.
    static let storeName = "Notes.nty"

    /// Any other `.nty` in the library folder is a candidate. iCloud names its
    /// conflicted copies "Notes 2.nty", "Notes (Daniel's conflicted copy).nty",
    /// or similar, so matching the extension is the reliable test.
    static func isCopy(fileName: String) -> Bool {
        guard fileName.lowercased().hasSuffix(".nty") else { return false }
        guard !fileName.hasPrefix(".") else { return false }
        return fileName.caseInsensitiveCompare(storeName) != .orderedSame
    }
}

/// Whether a save may replace the file that is on disk.
enum SaveGuard {
    enum Decision: Equatable {
        /// Nothing about the library changed; skip the write and its upload.
        case unchanged
        /// Writing is safe.
        case write
        /// The file changed elsewhere and holds newer notes than memory does.
        /// Overwriting it would throw those notes away.
        case diskIsNewer
    }

    /// `contentChanged` compares the exact payload about to be written with the
    /// last payload this process wrote. `diskNewest` is the newest note
    /// modification date found in the file currently on disk.
    static func decide(contentChanged: Bool, diskNewest: Date?, localNewest: Date?) -> Decision {
        if !contentChanged { return .unchanged }
        guard let diskNewest else { return .write }
        guard let localNewest else { return .diskIsNewer }
        return diskNewest > localNewest ? .diskIsNewer : .write
    }
}
