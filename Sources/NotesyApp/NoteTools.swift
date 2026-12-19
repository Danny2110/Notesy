import Foundation

/// Inline tags: `#budget` anywhere in a title or body, at a word boundary.
///
/// Deliberately derived rather than stored. A stored copy is one more field that
/// can disagree with the text, and the text is what the member actually typed.
enum NoteTags {
    /// `#` not preceded by a letter, digit or underscore (so `C#` and `a#b` are
    /// not tags), followed by up to 32 letters, digits, `-` or `_`.
    private static let pattern = try! NSRegularExpression(
        pattern: "(?<![\\p{L}\\p{N}_])#([\\p{L}\\p{N}_-]{1,32})"
    )

    static func tags(in text: String) -> [String] {
        guard text.contains("#") else { return [] }
        let haystack = text as NSString
        var seen = Set<String>()
        var result: [String] = []
        for match in pattern.matches(in: text, range: NSRange(location: 0, length: haystack.length)) {
            guard match.numberOfRanges > 1, match.range(at: 1).location != NSNotFound else { continue }
            let tag = haystack.substring(with: match.range(at: 1)).lowercased()
            // `iMac #1` and `step #2` are numbering, not tags: a tag needs a
            // letter in it.
            guard tag.contains(where: { $0.isLetter }), seen.insert(tag).inserted else { continue }
            result.append(tag)
        }
        return result
    }

    /// Every tag in the library, most used first, then alphabetical. Trashed
    /// notes are excluded: their tags should not keep a sidebar row alive.
    static func counts(in notes: [WorkspaceNote]) -> [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for note in notes where !note.isTrashed {
            for tag in Set(note.visibleTags) {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.tag < $1.tag : $0.count > $1.count }
    }
}

extension WorkspaceNote {
    /// Tags typed into the title and the body, deduplicated and lowercased.
    var allTags: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tag in NoteTags.tags(in: title) + NoteTags.tags(in: body) {
            if seen.insert(tag).inserted { result.append(tag) }
        }
        return result
    }

    /// Tags the UI is allowed to reveal. A locked note keeps its body sealed, so
    /// hashtags hidden inside it must not show up in the sidebar or a filter.
    var visibleTags: [String] {
        isLocked ? NoteTags.tags(in: title) : allTags
    }
}

/// Trash keeps a note for a month. Long enough to notice a mistake, short
/// enough that the file does not grow forever.
enum TrashRetention {
    static let days = 30

    static func isExpired(_ note: WorkspaceNote, now: Date = Date()) -> Bool {
        guard note.isTrashed, let deleted = note.deletedAt else { return false }
        return now.timeIntervalSince(deleted) >= TimeInterval(days) * 86_400
    }

    /// Notes that have been in the Trash longer than `days`.
    static func expired(in notes: [WorkspaceNote], now: Date = Date()) -> [WorkspaceNote] {
        notes.filter { isExpired($0, now: now) }
    }
}

/// What the search field is asking for: free text, a tag, or both.
struct NoteQuery: Equatable {
    var text: String = ""
    var tag: String?
    /// `in:folder` — the folder a note must live in (prefix match).
    var folder: String?
    /// `is:locked` / `is:unlocked`.
    var locked: Bool?
    /// `has:drawing` — a drawing note or a sketch.
    var hasDrawing = false
    /// `is:canvas` — a canvas note.
    var isCanvas = false

    var isEmpty: Bool {
        text.isEmpty && tag == nil && folder == nil && locked == nil && !hasDrawing && !isCanvas
    }
}

enum NoteSearch {
    /// `#budget rent` means "tagged budget, mentioning rent". The last tag
    /// wins, so a half-typed tag does not hide results.
    static func parse(_ raw: String) -> NoteQuery {
        var words: [String] = []
        var tag: String?
        var folder: String?
        var locked: Bool?
        var hasDrawing = false
        var isCanvas = false
        for token in raw.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }) {
            if token.hasPrefix("#"), token.count > 1 {
                tag = String(token.dropFirst()).lowercased()
            } else if token.hasPrefix("in:"), token.count > 3 {
                folder = String(token.dropFirst(3))
            } else if token == "is:locked" {
                locked = true
            } else if token == "is:unlocked" {
                locked = false
            } else if token == "has:drawing" {
                hasDrawing = true
            } else if token == "is:canvas" {
                isCanvas = true
            } else {
                words.append(String(token))
            }
        }
        return NoteQuery(text: words.joined(separator: " "), tag: tag, folder: folder,
                         locked: locked, hasDrawing: hasDrawing, isCanvas: isCanvas)
    }

    /// Matches title, body, tags, canvas cards and attachment names. Searching
    /// only title and body meant a note's own tag could not find it.
    static func matches(_ note: WorkspaceNote, query: NoteQuery) -> Bool {
        if let tag = query.tag, !note.visibleTags.contains(tag) { return false }
        if let folder = query.folder,
           !(note.folder.localizedCaseInsensitiveCompare(folder) == .orderedSame
             || note.folder.lowercased().hasPrefix(folder.lowercased() + "/")) { return false }
        if let locked = query.locked, note.isLocked != locked { return false }
        if query.hasDrawing, !note.isDrawing { return false }
        if query.isCanvas, !note.isCanvas { return false }
        guard !query.text.isEmpty else { return true }
        let needle = query.text
        if note.title.localizedCaseInsensitiveContains(needle) { return true }
        // A locked note is a title and a lock card on screen; searching its
        // hidden body would tell the searcher what is inside it.
        if note.isLocked { return false }
        if note.body.localizedCaseInsensitiveContains(needle) { return true }
        for block in note.canvasBlocks {
            if block.text.localizedCaseInsensitiveContains(needle) { return true }
            if block.body.localizedCaseInsensitiveContains(needle) { return true }
        }
        for attachment in note.attachments where attachment.fileName.localizedCaseInsensitiveContains(needle) {
            return true
        }
        for tag in note.visibleTags where tag.localizedCaseInsensitiveContains(needle) {
            return true
        }
        return false
    }
}

/// Names for duplicated notes.
enum NoteDuplication {
    /// ` copy`, ` copy 2`, ` copy 3` at the very end of a name.
    private static let copySuffix = try! NSRegularExpression(pattern: " copy(?: [0-9]+)?$")

    /// `Budget` → `Budget copy`, then `Budget copy 2`, `Budget copy 3`…
    ///
    /// A copy of a copy restarts from the original name, so pasting a note you
    /// just duplicated gives `Budget copy 2` rather than `Budget copy copy`.
    static func title(for original: String, existing: [String]) -> String {
        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = baseName(trimmed).isEmpty ? "Untitled" : baseName(trimmed)
        let first = "\(base) copy"
        guard existing.contains(first) else { return first }
        var index = 2
        while existing.contains("\(base) copy \(index)") { index += 1 }
        return "\(base) copy \(index)"
    }

    /// Drops a trailing copy marker: `Budget copy 2` → `Budget`.
    static func baseName(_ name: String) -> String {
        let range = NSRange(location: 0, length: (name as NSString).length)
        guard let match = copySuffix.firstMatch(in: name, range: range) else { return name }
        return (name as NSString).replacingCharacters(in: match.range, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Checklist boxes as text.
///
/// The box is a character (`☐` when inserted from the toolbar, or the Markdown
/// `- [ ]` a member types or pastes), so the text is the state — no field to
/// drift, exactly like `#tags`.
enum Checklist {
    /// Where a click landed and what the box becomes.
    struct Toggle: Equatable {
        let range: NSRange
        let replacement: String
    }

    /// The box under `index`, or nil when the click missed a box.
    static func toggle(in text: String, at index: Int) -> Toggle? {
        let ns = text as NSString
        guard index >= 0, index < ns.length else { return nil }
        let lineRange = ns.lineRange(for: NSRange(location: index, length: 0))
        let line = ns.substring(with: lineRange)
        let indent = line.prefix { $0 == " " || $0 == "\t" }.count
        let start = lineRange.location + indent
        let body = String(line.dropFirst(indent))

        var marker: NSRange
        if body.hasPrefix("☐") || body.hasPrefix("☑") {
            marker = NSRange(location: start, length: 1)
        } else if let first = body.first, "-*+".contains(first),
                  body.dropFirst().hasPrefix(" [ ]") || body.dropFirst().hasPrefix(" [x]") || body.dropFirst().hasPrefix(" [X]") {
            marker = NSRange(location: start + 3, length: 1)
        } else {
            return nil
        }
        guard NSLocationInRange(index, marker) else { return nil }

        let replacement: String
        switch ns.substring(with: marker) {
        case "☐": replacement = "☑"
        case "☑": replacement = "☐"
        case " ": replacement = "x"
        case "x", "X": replacement = " "
        default: return nil
        }
        return Toggle(range: marker, replacement: replacement)
    }
}

/// Restoring one note out of a daily snapshot.
enum NoteRestore {
    /// `Budget` restored on `2026-11-15` becomes `Budget (restored 2026-11-15)`,
    /// with a number added only if that name is taken.
    static func title(for original: String, date: String, existing: [String]) -> String {
        let stem = original.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = stem.isEmpty ? "Untitled" : stem
        let first = "\(base) (restored \(date))"
        guard existing.contains(first) else { return first }
        var index = 2
        while existing.contains("\(first) \(index)") { index += 1 }
        return "\(first) \(index)"
    }
}

/// `[[Note title]]` links between notes.
///
/// Derived from the text like tags and checkboxes: typing the brackets is the
/// link, so nothing can point at a note that does not say so.
enum NoteLinks {
    private static let pattern = try! NSRegularExpression(pattern: "\\[\\[([^\\]\\n]{1,80})\\]\\]")

    /// Every range of a wikilink in `text`, with the title inside it.
    static func ranges(in text: String) -> [(range: NSRange, title: String)] {
        guard text.contains("[[") else { return [] }
        let ns = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            let title = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty else { return nil }
            return (match.range, title)
        }
    }

    /// The title of the link under `index`, if the click landed inside one.
    static func title(at index: Int, in text: String) -> String? {
        ranges(in: text).first { NSLocationInRange(index, $0.range) }?.title
    }

    /// Linked titles in one note, deduplicated, in reading order.
    static func titles(in text: String) -> [String] {
        var seen = Set<String>()
        return ranges(in: text).compactMap { entry in
            seen.insert(entry.title.lowercased()).inserted ? entry.title : nil
        }
    }

    /// Notes whose text links to `title`, excluding the note itself.
    static func backlinks(to title: String, in notes: [WorkspaceNote], excluding id: UUID?) -> [WorkspaceNote] {
        let needle = title.lowercased()
        return notes.filter { note in
            note.id != id && !note.isTrashed && !note.isLocked
                && titles(in: note.title + "\n" + note.body).contains { $0.lowercased() == needle }
        }
    }
}

/// Date headings in the note list: `Today`, `Yesterday`, `Previous 7 Days`,
/// then the month (and the year once it is no longer this one).
enum NoteDateGroup {
    static func title(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        // Compare against the injected `now`, not the wall clock: `isDateInToday`
        // reads the system date and silently disagreed with `now` in tests (and
        // across a midnight rollover while a list was on screen).
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 99
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        if days > 1, days < 7 { return "Previous 7 Days" }
        let month = date.formatted(.dateTime.month(.wide))
        let year = calendar.component(.year, from: date)
        let thisYear = calendar.component(.year, from: now)
        return year == thisYear ? month : "\(month) \(year)"
    }
}

/// Finding and replacing inside one note.
///
/// Plain substring matching on purpose: the body is text, so a regex engine
/// would be a second language to learn and to explain. Find reaches overlapping
/// matches (`aa` twice in `aaa`), because a second occurrence the panel cannot
/// reach looks broken. Replace-all deliberately does not overlap: two matches on
/// the same characters cannot both be replaced.
enum NoteFind {
    static func ranges(in text: String, query: String, caseSensitive: Bool) -> [NSRange] {
        matchingRanges(in: text, query: query, caseSensitive: caseSensitive, overlap: true)
    }

    /// Every match replaced in one pass. The count is what the status line
    /// reports, and the single resulting string is what makes ⌘Z undo the whole
    /// replace-all instead of one match at a time.
    static func replacingAll(in text: String, query: String, with replacement: String,
                             caseSensitive: Bool) -> (text: String, count: Int) {
        let matches = matchingRanges(in: text, query: query, caseSensitive: caseSensitive, overlap: false)
        guard !matches.isEmpty else { return (text, 0) }
        let mutable = NSMutableString(string: text)
        for range in matches.reversed() {
            mutable.replaceCharacters(in: range, with: replacement)
        }
        return (mutable as String, matches.count)
    }

    private static func matchingRanges(in text: String, query: String, caseSensitive: Bool,
                                       overlap: Bool) -> [NSRange] {
        guard !query.isEmpty, !text.isEmpty else { return [] }
        let ns = text as NSString
        let options: NSString.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var results: [NSRange] = []
        var from = 0
        while from < ns.length {
            let window = NSRange(location: from, length: ns.length - from)
            let found = ns.range(of: query, options: options, range: window)
            guard found.location != NSNotFound, found.length > 0 else { break }
            results.append(found)
            // One character forward for find, one whole match forward for
            // replace, so neither can loop on a zero-length step.
            from = found.location + (overlap ? 1 : max(1, found.length))
        }
        return results
    }
}

/// Headings in a note, for the outline.
///
/// The body is plain text, so "heading" means the shapes people already type:
/// `#`/`##` lines, a line underlined with `===` or `---`, and short ALL-CAPS
/// lines (which is exactly what the built-in templates use).
enum NoteOutline {
    struct Heading: Equatable {
        let level: Int
        let title: String
        let range: NSRange
    }

    static func headings(in text: String) -> [Heading] {
        let ns = text as NSString
        guard ns.length > 0 else { return [] }

        var lines: [(range: NSRange, body: String)] = []
        var index = 0
        while index < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: index, length: 0))
            let raw = ns.substring(with: lineRange).trimmingCharacters(in: .newlines)
            lines.append((lineRange, raw))
            index = lineRange.location + max(1, lineRange.length)
        }

        var headings: [Heading] = []
        for (offset, line) in lines.enumerated() {
            let trimmed = line.body.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }

            let hashes = trimmed.prefix { $0 == "#" }.count
            if hashes > 0, hashes <= 6 {
                let title = String(trimmed.dropFirst(hashes)).trimmingCharacters(in: .whitespaces)
                if !title.isEmpty {
                    headings.append(Heading(level: hashes, title: title, range: line.range))
                }
                continue
            }

            // A setext underline names the line above it, not itself.
            let isUnderline = trimmed.count >= 3 && trimmed.allSatisfy { $0 == "=" || $0 == "-" }
            if isUnderline, offset > 0 {
                let previous = lines[offset - 1]
                let title = previous.body.trimmingCharacters(in: .whitespaces)
                if !title.isEmpty, !headings.contains(where: { $0.range == previous.range }) {
                    headings.append(Heading(level: trimmed.first == "=" ? 1 : 2, title: title, range: previous.range))
                }
                continue
            }

            let isShouty = trimmed.count >= 3 && trimmed.count <= 60
                && trimmed.rangeOfCharacter(from: .letters) != nil
                && trimmed.rangeOfCharacter(from: .lowercaseLetters) == nil
            if isShouty {
                headings.append(Heading(level: 2, title: trimmed, range: line.range))
            }
        }
        return headings
    }
}
