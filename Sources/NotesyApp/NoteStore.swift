import CryptoKit
import Foundation

/// What a write did, so the UI can tell the member instead of failing silently.
enum StoreSaveResult: Equatable {
    /// The library was written.
    case written
    /// The bytes were identical to the last write; the file was left alone.
    case unchanged
    /// The write failed; the file on disk is untouched. The string is shown.
    case failed(String)
    /// The file on disk holds notes newer than memory, so it was not replaced.
    case newerOnDisk
}

/// Encrypted note store.
///
/// The workspace's `Notes.json` is replaced by `Notes.nty` — a file type that
/// exists only in Notesy. Every store is wrapped in an envelope that carries
/// a 256-bit key and every drawing asset a note references, so one file is a
/// complete backup of a library.
///
/// Two encryption modes:
/// - **machine** (default) — the key is a random 256-bit key in this Mac's
///   `StoreKeyFile`. It never leaves the machine, so the file only opens on the
///   Mac that wrote it.
/// - **password** — the key is derived from a password with PBKDF2-HMAC-SHA256.
///   The salt is stored in the envelope, so the same password decrypts the file
///   on any Mac. This is what makes an exported `.nty` importable on another
///   Notesy setup.
///
/// Backward compatibility: an unencrypted `Notes.json` still loads, so a
/// pre-encryption store migrates in place and is then written out encrypted.
@MainActor
final class NoteStore {
    static let shared = NoteStore()

    private let fileManager = FileManager.default

    /// Identity of the file this process last read or wrote. Used to notice
    /// that something else — another Mac through iCloud, usually — replaced it.
    private struct DiskStamp: Equatable {
        let modified: Date
        let size: Int
    }

    /// Sorted keys make a given library encode to the same bytes every time,
    /// which is what lets an unchanged save be skipped. Without it, Swift's
    /// dictionary-backed JSON ordering varies per encoder instance.
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private var observedStamp: DiskStamp?
    /// SHA-256 of the last payload written, to skip identical rewrites.
    private var lastSavedFingerprint: String?

    // MARK: - URLs

    var storeURL: URL {
        // Test/debug seam: point a run at a copy of a library so an end-to-end
        // save can be exercised without touching the real one.
        if let override = ProcessInfo.processInfo.environment["CANVASNOTES_STORE_DIR"] {
            let directory = URL(fileURLWithPath: override, isDirectory: true)
            try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory.appendingPathComponent(LibraryConflicts.storeName)
        }
        let icloudBase = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/Notesy", isDirectory: true)
        let localBase = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notesy", isDirectory: true)
        let useURL = fileManager.fileExists(atPath: icloudBase.path) ? icloudBase : localBase
        try? fileManager.createDirectory(at: useURL, withIntermediateDirectories: true)
        return useURL.appendingPathComponent(LibraryConflicts.storeName)
    }

    /// Where daily snapshots of the encrypted file are kept. Deliberately
    /// outside the iCloud folder: these are this Mac's safety net, not a second
    /// thing to sync.
    var backupsURL: URL {
        backupsOverride ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notesy/Backups", isDirectory: true)
    }

    /// Test seam: point snapshots at a temporary folder.
    var backupsOverride: URL?

    private var legacyURLs: [URL] {
        [
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/Notesy/Notes.json"),
            fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Notesy/Notes.json"),
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Documents/CanvasNotes/Notes.json"),
            fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("CanvasNotes/Notes.json"),
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/CanvasNotes/Notes.json")
        ]
    }

    // MARK: - Load

    /// True when `Notes.nty` exists with a valid envelope but its key could not
    /// be read. The workspace treats that as read-only: seeding starter notes
    /// and saving would overwrite a library we simply could not open.
    private(set) var storeIsLocked = false

    /// True when the key for a machine-mode store is still sitting in the login
    /// keychain from a build that stored it there. The UI offers a one-time
    /// migration; it is never run on the launch path.
    var canAdoptKeychainKey: Bool {
        storeIsLocked && StoreKeyFile.load() == nil
    }

    /// Returns the decoded store, or `nil` if nothing is readable.
    func load() -> SavedNotes? {
        storeIsLocked = false
        if let data = try? Data(contentsOf: storeURL),
           let envelope = try? JSONDecoder().decode(NoteEnvelope.self, from: data) {
            if let saved = decode(envelope) {
                observedStamp = stamp()
                // One snapshot a day, taken from the bytes that just opened, so
                // a bad edit tomorrow has yesterday to fall back on.
                backupDaily(data: data)
                // The drawings travel inside the file; take them before anything
                // reads a drawing, so the cache can be empty or missing.
                DrawingMedia.adopt(envelope.assets)
                // Remember exactly what a save of this library would write, so
                // quitting without edits does not rewrite (and re-upload) it.
                if let encoded = try? Self.encoder.encode(saved) {
                    lastSavedFingerprint = Self.fingerprint(plaintext: encoded,
                                                            assets: DrawingMedia.assets(for: saved))
                    Self.debugLog("load", fingerprint: lastSavedFingerprint, notes: saved.notes.count)
                }
                return saved
            }
            // The encrypted store is here but this Mac cannot open it. Never
            // fall through to an old JSON copy: that migration path once let a
            // later save replace the real library with the migration text.
            storeIsLocked = true
            return nil
        }
        // No encrypted store yet, so an unencrypted Notes.json still migrates
        // in place on first launch.
        for legacy in legacyURLs {
            if let data = try? Data(contentsOf: legacy),
               let saved = try? JSONDecoder().decode(SavedNotes.self, from: data) {
                return saved
            }
        }
        return nil
    }

    /// Loads a store from an arbitrary `.nty` file, prompting for a password
    /// when the envelope is password-protected.
    func load(from url: URL, password: String? = nil) -> SavedNotes? {
        guard let (saved, envelope) = inspect(url: url, password: password) else { return nil }
        DrawingMedia.adopt(envelope.assets)
        return saved
    }

    /// Reads a `.nty` without touching the live library, the drawing cache, or
    /// the backup folder. Used to look at conflict copies and at files opened
    /// from Finder before deciding what to do with them.
    func inspect(url: URL, password: String? = nil) -> (saved: SavedNotes, envelope: NoteEnvelope)? {
        guard let data = try? Data(contentsOf: url),
              let envelope = try? JSONDecoder().decode(NoteEnvelope.self, from: data),
              let saved = decode(envelope, password: password) else { return nil }
        return (saved, envelope)
    }

    /// The envelope header of a file, without decrypting it. Tells the caller
    /// whether a password is needed before showing a prompt.
    func envelope(at url: URL) -> NoteEnvelope? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(NoteEnvelope.self, from: data)
    }

    /// `.nty` files in the library folder that are not the live library.
    func conflictCopyURLs() -> [URL] {
        let folder = storeURL.deletingLastPathComponent()
        guard let entries = try? fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return entries
            .filter { LibraryConflicts.isCopy(fileName: $0.lastPathComponent) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    // MARK: - Backups

    /// Copies the store into `backupsURL` once per calendar day, keeping the
    /// newest `LibraryBackup.limit` files.
    @discardableResult
    func backupDaily(data: Data? = nil) -> URL? {
        let name = LibraryBackup.fileName(for: Date())
        let destination = backupsURL.appendingPathComponent(name)
        if fileManager.fileExists(atPath: destination.path) { return destination }
        let bytes: Data
        if let data {
            bytes = data
        } else if let read = try? Data(contentsOf: storeURL) {
            bytes = read
        } else {
            return nil
        }
        do {
            try fileManager.createDirectory(
                at: backupsURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try bytes.write(to: destination, options: .atomic)
            pruneBackups()
            return destination
        } catch {
            return nil
        }
    }

    /// Copies the store right now, even if today's snapshot already exists.
    /// Used before an import or a merge replaces the library.
    @discardableResult
    func backupNow(reason: String) -> URL? {
        guard let data = try? Data(contentsOf: storeURL) else { return nil }
        let safeReason = reason.replacingOccurrences(of: "/", with: "-")
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let destination = backupsURL.appendingPathComponent("Notesy-\(safeReason)-\(stamp).nty")
        do {
            try fileManager.createDirectory(at: backupsURL, withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
            return destination
        } catch {
            return nil
        }
    }

    private func pruneBackups() {
        guard let names = try? fileManager.contentsOfDirectory(atPath: backupsURL.path) else { return }
        for name in LibraryBackup.namesToRemove(names) {
            try? fileManager.removeItem(at: backupsURL.appendingPathComponent(name))
        }
    }

    // MARK: - Machine key

    /// The key to encrypt with. Reuses this Mac's key, and only creates one when
    /// no encrypted store exists yet. An existing library is never re-keyed:
    /// that would leave its notes unreadable.
    private func machineKeyForWriting() -> SymmetricKey? {
        if let existing = StoreKeyFile.load() { return existing }
        guard !storeFileExists else { return nil }
        let generated = SymmetricKey(size: .bits256)
        guard StoreKeyFile.save(generated) else { return nil }
        return generated
    }

    /// True when an encrypted store is already on disk. A save must never mint a
    /// new key while one is: the new key would replace the only key that opens
    /// the existing notes, which is silent data loss.
    private var storeFileExists: Bool {
        fileManager.fileExists(atPath: storeURL.path)
    }

    /// Copies the key from the login keychain into `StoreKeyFile`, but only if
    /// it actually opens the store on disk. Runs off the main thread because the
    /// keychain may raise an approval dialog, and calls back on the main queue.
    func adoptKeychainKey(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            // Prefer the silent read: an older build may already have granted
            // this Mac access, in which case no dialog appears at all.
            let key = KeychainService.readWithoutInteraction() ?? KeychainService.readWithInteraction()
            DispatchQueue.main.async { [weak self] in
                guard let self, let key else { completion(false); return }
                guard self.keyOpensStore(key) else { completion(false); return }
                completion(StoreKeyFile.save(key))
            }
        }
    }

    /// True when `key` decrypts the machine-mode store currently on disk.
    private func keyOpensStore(_ key: SymmetricKey) -> Bool {
        guard let data = try? Data(contentsOf: storeURL),
              let envelope = try? JSONDecoder().decode(NoteEnvelope.self, from: data),
              envelope.mode == .machine,
              let nonce = try? AES.GCM.Nonce(data: envelope.iv),
              let sealed = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: envelope.ciphertext, tag: envelope.tag) else {
            return false
        }
        return (try? AES.GCM.open(sealed, using: key)) != nil
    }

    // MARK: - Save

    /// Writes the store encrypted in machine mode (the default).
    @discardableResult
    func save(_ saved: SavedNotes) -> StoreSaveResult {
        save(saved, mode: .machine, password: nil)
    }

    /// Writes the store encrypted in the requested mode. `password` is required
    /// when `mode` is `.password`.
    ///
    /// A write is skipped when the payload is byte-identical to the last one
    /// (so typing and undoing doesn't re-upload 1.5 MB), and refused when the
    /// file on disk has newer notes than memory does (so a second Mac's work is
    /// never silently replaced). `force` is the explicit override for the
    /// second case.
    @discardableResult
    func save(_ saved: SavedNotes, mode: EncryptionMode, password: String?, force: Bool = false) -> StoreSaveResult {
        // Writing a machine-mode store only has one safe key: the one that
        // already exists. Without it, generating a fresh key would re-encrypt
        // the file over its own past and make the old notes unreachable.
        if mode == .machine, StoreKeyFile.load() == nil, storeFileExists {
            return .failed("The key that opens this library is missing.")
        }
        guard let encoded = try? Self.encoder.encode(saved) else {
            return .failed("The library could not be encoded.")
        }
        let assets = DrawingMedia.assets(for: saved)
        let fingerprint = Self.fingerprint(plaintext: encoded, assets: assets)
        let contentChanged = force || fingerprint != lastSavedFingerprint
        Self.debugLog("save", fingerprint: fingerprint, notes: saved.notes.count, changed: contentChanged, previous: lastSavedFingerprint)

        var diskNewest: Date?
        if !force, contentChanged, storeFileExists, stamp() != observedStamp,
           let disk = inspect(url: storeURL)?.saved {
            diskNewest = LibraryMerge.newestModified(in: disk.notes)
        }

        switch SaveGuard.decide(
            contentChanged: contentChanged,
            diskNewest: diskNewest,
            localNewest: LibraryMerge.newestModified(in: saved.notes)
        ) {
        case .unchanged:
            return .unchanged
        case .diskIsNewer:
            return .newerOnDisk
        case .write:
            break
        }

        guard let envelope = encrypt(encoded, mode: mode, password: password, assets: assets) else {
            return .failed("The library could not be encrypted.")
        }
        guard let data = try? Self.encoder.encode(envelope) else {
            return .failed("The library could not be encoded.")
        }
        do {
            try data.write(to: storeURL, options: .atomic)
        } catch {
            return .failed(error.localizedDescription)
        }
        lastSavedFingerprint = fingerprint
        observedStamp = stamp()
        return .written
    }

    /// Exports the store to a chosen URL. The caller supplies the mode and
    /// password; assets are embedded so the file is self-contained.
    func export(_ saved: SavedNotes, to url: URL, mode: EncryptionMode, password: String?) -> Bool {
        guard let encoded = try? Self.encoder.encode(saved) else { return false }
        let assets = DrawingMedia.assets(for: saved)
        guard let envelope = encrypt(encoded, mode: mode, password: password, assets: assets) else { return false }
        guard let data = try? Self.encoder.encode(envelope) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Deletes the encrypted store (used by tests and by the reset path).
    func deleteStore() {
        try? fileManager.removeItem(at: storeURL)
    }

    // MARK: - Envelope encryption

    private func encrypt(_ plaintext: Data, mode: EncryptionMode, password: String?, assets: [NoteAsset] = []) -> NoteEnvelope? {
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        let key: SymmetricKey
        switch mode {
        case .machine:
            // A first run has no key yet; mint one only while no library file
            // exists, which machineKeyForWriting enforces.
            guard let machineKey = StoreKeyFile.load() ?? machineKeyForWriting() else { return nil }
            key = machineKey
        case .password:
            guard let password, !password.isEmpty else { return nil }
            key = PBKDF2Service.derive(password: password, salt: salt)
        }
        let sealed = try? AES.GCM.seal(plaintext, using: key)
        guard let sealed else { return nil }
        return NoteEnvelope(
            version: 1,
            mode: mode,
            salt: salt,
            iv: sealed.nonce.withUnsafeBytes { Data($0) },
            tag: sealed.tag,
            ciphertext: sealed.ciphertext,
            assets: assets
        )
    }

    /// Builds an envelope that embeds every drawing asset the notes reference,
    /// so the file is self-contained.
    func encryptWithAssets(_ saved: SavedNotes, mode: EncryptionMode, password: String?) -> NoteEnvelope? {
        guard let encoded = try? Self.encoder.encode(saved) else { return nil }
        return encrypt(encoded, mode: mode, password: password, assets: DrawingMedia.assets(for: saved))
    }

    /// Writes an envelope to a URL, returning false on failure.
    func writeEnvelope(_ envelope: NoteEnvelope, to url: URL) -> Bool {
        guard let data = try? Self.encoder.encode(envelope) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Takes the drawings out of an imported envelope: they become the live
    /// copies this library embeds and the files the editor reads.
    func restoreAssets(_ assets: [NoteAsset]) {
        DrawingMedia.adopt(assets)
    }

    private func decode(_ envelope: NoteEnvelope, password: String? = nil) -> SavedNotes? {
        guard envelope.version == 1 else { return nil }
        let key: SymmetricKey
        switch envelope.mode {
        case .machine:
            // No key means no key. Minting one here would write a key that
            // cannot open this envelope and hide the real problem.
            guard let machineKey = StoreKeyFile.load() else { return nil }
            key = machineKey
        case .password:
            guard let password, !password.isEmpty else { return nil }
            key = PBKDF2Service.derive(password: password, salt: envelope.salt)
        }
        guard let nonce = try? AES.GCM.Nonce(data: envelope.iv) else { return nil }
        guard let sealed = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: envelope.ciphertext, tag: envelope.tag) else { return nil }
        guard let plaintext = try? AES.GCM.open(sealed, using: key) else { return nil }
        return try? JSONDecoder().decode(SavedNotes.self, from: plaintext)
    }

    // MARK: - Helpers

    /// A fingerprint of everything a write would put in the file: the notes
    /// plus the drawing bytes. Equal fingerprints mean the file already says
    /// exactly this.
    private static func fingerprint(plaintext: Data, assets: [NoteAsset]) -> String {
        var hasher = SHA256()
        // The encoder already writes sorted keys, so the plaintext is a
        // canonical form: two identical libraries hash identically without a
        // second parse-and-re-serialize pass per save.
        hasher.update(data: plaintext)
        for asset in assets.sorted(by: { $0.name < $1.name }) {
            hasher.update(data: Data(asset.name.utf8))
            hasher.update(data: Data(asset.kind.utf8))
            hasher.update(data: asset.data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Opt-in tracing: CANVASNOTES_DEBUG_STORE=1 makes a terminal run explain
    /// why a write happened or was skipped.
    private static func debugLog(_ phase: String, fingerprint: String?, notes: Int, changed: Bool? = nil, previous: String? = nil) {
        guard ProcessInfo.processInfo.environment["CANVASNOTES_DEBUG_STORE"] != nil else { return }
        let current = fingerprint.map { String($0.prefix(10)) } ?? "nil"
        let before = previous.map { String($0.prefix(10)) } ?? "nil"
        NSLog("Notesy store %@: notes=%d fingerprint=%@ previous=%@ changed=%@",
              phase, notes, current, before, changed.map(String.init) ?? "-")
    }

    private func stamp() -> DiskStamp? {
        guard let values = try? storeURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
              let modified = values.contentModificationDate,
              let size = values.fileSize else { return nil }
        return DiskStamp(modified: modified, size: size)
    }
}

/// The whole library as one value, the shape the store reads and writes.
struct SavedNotes: Codable {
    var notes: [WorkspaceNote]
    var folders: [String]
    /// Queries pinned as sidebar rows, so a search is one click away and the
    /// spelling of its operators is not re-typed every time.
    var savedSearches: [SavedSearch] = []

    private enum CodingKeys: String, CodingKey {
        case notes, folders, savedSearches
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        notes = try values.decode([WorkspaceNote].self, forKey: .notes)
        folders = try values.decode([String].self, forKey: .folders)
        // A library written before saved searches existed has no key at all,
        // which is the same as an empty list — so an old file still opens.
        savedSearches = try values.decodeIfPresent([SavedSearch].self, forKey: .savedSearches) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(notes, forKey: .notes)
        try container.encode(folders, forKey: .folders)
        try container.encode(savedSearches, forKey: .savedSearches)
    }

    init(notes: [WorkspaceNote], folders: [String], savedSearches: [SavedSearch] = []) {
        self.notes = notes
        self.folders = folders
        self.savedSearches = savedSearches
    }
}

/// A query the member pinned to the sidebar: the raw text plus a name.
///
/// The query text is stored verbatim, so a saved search keeps working even when
/// the operator vocabulary grows — it is just a string the search field runs.
struct SavedSearch: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var name: String
    var query: String

    init(id: UUID = UUID(), name: String, query: String) {
        self.id = id
        self.name = name
        self.query = query
    }

    /// The first line of the query, for a short label in a menu.
    var shortQuery: String {
        query.split(whereSeparator: { $0 == " " || $0 == "\n" }).first.map(String.init) ?? query
    }
}
