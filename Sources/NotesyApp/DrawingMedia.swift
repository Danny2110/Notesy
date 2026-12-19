import AppKit

/// Storage for drawing files.
///
/// The drawing bytes themselves belong to the library: every save embeds them
/// in `Notes.nty`, and a load puts them back. What lives on disk is only a
/// working cache in Application Support, so the iCloud folder holds one file
/// (`Notes.nty`) and deleting a stray `Media` folder cannot lose ink.
enum DrawingMedia {
    /// Working cache of drawing files for this Mac. Never synced: the bytes in
    /// `Notes.nty` are the copy that travels.
    static var drawingsDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = support.appendingPathComponent("Notesy/Media/drawings", isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
        return directory
    }

    /// Directory holding `Notes.json`. Only used to find drawings written by
    /// builds that kept them beside the store.
    static var notesDirectory: URL {
        let icloud = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/Notesy", isDirectory: true)
        if FileManager.default.fileExists(atPath: icloud.path) { return icloud }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notesy", isDirectory: true)
    }

    /// Where drawing files lived before the store embedded them.
    private static var legacyDrawingsDirectories: [URL] {
        var directories = [notesDirectory.appendingPathComponent("Media/drawings", isDirectory: true)]
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        directories.append(documents.appendingPathComponent("Notesy/Media/drawings", isDirectory: true))
        directories.append(FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/CanvasNotes/Media/drawings", isDirectory: true))
        return directories
    }

    /// Copies drawing files that a previous build left beside the store into the
    /// cache, so the first save after an update still embeds every drawing.
    static func migrateLegacyFiles() {
        let manager = FileManager.default
        let target = drawingsDirectory
        for legacy in legacyDrawingsDirectories where manager.fileExists(atPath: legacy.path) {
            guard let files = try? manager.contentsOfDirectory(
                at: legacy,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for file in files {
                let ext = file.pathExtension.lowercased()
                guard ext == "png" || ext == strokeExtension else { continue }
                let destination = target.appendingPathComponent(file.lastPathComponent)
                guard !manager.fileExists(atPath: destination.path) else { continue }
                try? manager.copyItem(at: file, to: destination)
            }
        }
    }

    // MARK: - Embedded copies

    /// Drawing bytes that came out of the store, keyed by file name. Reads go
    /// here first, so a deleted cache is invisible to the app.
    nonisolated(unsafe) private(set) static var embedded: [String: Data] = [:]

    /// Envelope entries built for the last save, reused until a drawing changes.
    nonisolated(unsafe) private static var cachedAssets: [NoteAsset]?

    /// Takes ownership of the drawings a store just decrypted, and makes sure
    /// the cache has them on disk for the code that reads files directly.
    static func adopt(_ assets: [NoteAsset]) {
        guard !assets.isEmpty else { return }
        for asset in assets {
            embedded[asset.name] = asset.data
            write(asset.data, to: asset.name)
        }
        // Rebuild the list on the next save: the store may be older than a
        // drawing this Mac wrote, and that file still has to be embedded.
        cachedAssets = nil
    }

    /// The assets a store should embed: every file its notes reference, read
    /// from the store's own copy first, then from the cache.
    static func assets(for saved: SavedNotes) -> [NoteAsset] {
        if let cachedAssets { return cachedAssets }
        var names = Set<String>()
        for note in saved.notes {
            for name in [note.drawingStrokeFile, note.drawingPreviewFile, note.drawingFile].compactMap({ $0 }) {
                names.insert(name)
            }
            // Canvas cards carry pictures too. They live in the same envelope,
            // so a `.nty` with a picture on a board is still one file.
            for name in note.canvasBlocks.compactMap(\.assetName) {
                names.insert(name)
            }
        }
        var assets: [NoteAsset] = []
        for name in names.sorted() {
            guard let bytes = data(for: name) else { continue }
            let kind = name.lowercased().hasSuffix("." + strokeExtension) ? "stroke" : "png"
            assets.append(NoteAsset(name: name, kind: kind, data: bytes))
        }
        cachedAssets = assets
        return assets
    }

    /// Invalidates the cached envelope entries after a drawing changes.
    static func drawingDidChange() {
        cachedAssets = nil
    }

    /// File bytes for a stored name: embedded copy first, cache second.
    static func data(for name: String) -> Data? {
        let file = (name as NSString).lastPathComponent
        if let data = embedded[file] { return data }
        return try? Data(contentsOf: drawingsDirectory.appendingPathComponent(file))
    }

    private static func write(_ data: Data, to name: String) {
        let file = (name as NSString).lastPathComponent
        let destination = drawingsDirectory.appendingPathComponent(file)
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        try? data.write(to: destination, options: .atomic)
    }

    /// Writes PNG bytes under the drawings directory and returns the final,
    /// sanitized file name (always ends in `.png`).
    @discardableResult
    static func storePNG(_ data: Data, name: String) throws -> String {
        let file = sanitizedName(name)
        let directory = drawingsDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent(file), options: .atomic)
        embedded[file] = data
        drawingDidChange()
        return file
    }

    /// Encodes an image as PNG and stores it, for drag/paste imports of art
    /// that arrived as an `NSImage` rather than bytes.
    @discardableResult
    static func storePNG(image: NSImage, name: String) throws -> String {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw StorageError.imageEncodingFailed
        }
        return try storePNG(png, name: name)
    }

    // MARK: - Editable strokes

    /// Extension for a note's `PKDrawing` data, kept out of `Notes.json` so a
    /// handwriting blob never turns every keystroke into a multi-megabyte write.
    static let strokeExtension = "pkdrawing"

    /// Writes a note's `PKDrawing` data and returns the sidecar file name
    /// (`<uuid>.pkdrawing`), stable per note so repeated saves replace it.
    @discardableResult
    static func storeStrokeData(_ data: Data, noteID: UUID) throws -> String {
        let file = "\(noteID.uuidString.lowercased()).\(strokeExtension)"
        let directory = drawingsDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent(file), options: .atomic)
        embedded[file] = data
        drawingDidChange()
        return file
    }

    /// The stored stroke data for a sidecar file name, or nil when missing.
    static func strokeData(for name: String) -> Data? {
        guard name.lowercased().hasSuffix("." + strokeExtension) else { return nil }
        return data(for: name)
    }

    /// Deletes one stroke sidecar; a missing file is not an error.
    static func removeStrokeFile(_ name: String) {
        guard name.lowercased().hasSuffix("." + strokeExtension) else { return }
        let file = (name as NSString).lastPathComponent
        embedded[file] = nil
        drawingDidChange()
        try? FileManager.default.removeItem(at: drawingsDirectory.appendingPathComponent(file))
    }

    /// Deletes stroke sidecars no note references, mirroring `pruneOrphans`.
    @discardableResult
    static func pruneOrphanStrokes(keeping: Set<String>) -> [String] {
        let manager = FileManager.default
        let directory = drawingsDirectory
        guard let entries = try? manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let kept = Set(keeping.map { ($0 as NSString).lastPathComponent })
        var removed: [String] = []
        for entry in entries where entry.pathExtension.lowercased() == strokeExtension {
            let file = entry.lastPathComponent
            guard !kept.contains(file) else { continue }
            if (try? manager.removeItem(at: entry)) != nil { removed.append(file) }
        }
        return removed.sorted()
    }

    enum StorageError: LocalizedError {
        case imageEncodingFailed

        var errorDescription: String? {
            switch self {
            case .imageEncodingFailed:
                return "That image could not be converted to PNG."
            }
        }
    }

    /// Absolute URL for a stored file name. Keeps the file's own extension:
    /// coercing a `.pkdrawing` to `.png` used to make stroke assets unreadable.
    static func url(for name: String) -> URL {
        let file = (name as NSString).lastPathComponent
        guard !file.isEmpty, file != ".", file != ".." else {
            return drawingsDirectory.appendingPathComponent(sanitizedName(name))
        }
        return drawingsDirectory.appendingPathComponent(file)
    }

    /// Whether a drawing file is available, from the store or the cache.
    static func exists(_ name: String) -> Bool {
        data(for: name) != nil
    }

    /// Deletes a drawing file; a missing file is not an error.
    static func remove(_ name: String) {
        let file = (name as NSString).lastPathComponent
        embedded[file] = nil
        drawingDidChange()
        try? FileManager.default.removeItem(at: url(for: name))
    }

    /// The stored image, or nil when the bytes are gone or unreadable.
    static func image(for name: String) -> NSImage? {
        if let bytes = data(for: name) { return NSImage(data: bytes) }
        return NSImage(contentsOf: url(for: name))
    }

    /// Deletes PNG files in the drawings directory that no note references.
    /// Returns the removed file names. Safe when the directory is missing and
    /// ignores files that are not PNGs.
    @discardableResult
    static func pruneOrphans(keeping: Set<String>) -> [String] {
        let manager = FileManager.default
        let directory = drawingsDirectory
        guard let entries = try? manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let kept = Set(keeping.map(sanitizedName))
        var removed: [String] = []
        for entry in entries where entry.pathExtension.lowercased() == "png" {
            let file = entry.lastPathComponent
            guard !kept.contains(file) else { continue }
            if (try? manager.removeItem(at: entry)) != nil { removed.append(file) }
        }
        return removed.sorted()
    }

    /// Last path component, no path separators, forced `.png` extension.
    private static func sanitizedName(_ name: String) -> String {
        var base = (name as NSString).lastPathComponent
        base = base.replacingOccurrences(of: ":", with: "-")
        base = base.replacingOccurrences(of: "/", with: "-")
        base = base.replacingOccurrences(of: "\\", with: "-")
        base = base.replacingOccurrences(of: "\0", with: "")
        if base.lowercased().hasSuffix(".png") { base.removeLast(4) }
        base = base.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if base.isEmpty { base = "drawing" }
        return base + ".png"
    }
}
