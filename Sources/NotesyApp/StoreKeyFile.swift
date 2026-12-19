import CryptoKit
import Foundation

/// Storage for the key that opens this Mac's `.nty` library.
///
/// It lives in a 0600 file instead of the login keychain on purpose. A keychain
/// item carries an ACL tied to the app's code identity, and every rebuild of an
/// ad-hoc-signed build breaks that identity. macOS then asks for approval from
/// `SecItemCopyMatching`, through a SecurityAgent dialog. Raised on the launch
/// path — before a window exists, or while the display is locked — that dialog
/// never appears and the call parks the main thread for minutes, which the user
/// sees as "application not responding" with no window.
///
/// A file keeps the security property that matters: it is local to this Mac and
/// is never written into iCloud Drive, so the `.nty` that syncs there stays
/// unreadable without this machine's key.
enum StoreKeyFile {
    /// `~/Library/Application Support/Notesy/store.key`, created on demand.
    static let url: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let directory = support.appendingPathComponent("Notesy", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        return directory.appendingPathComponent("store.key")
    }()

    /// The key on disk, or `nil` when this Mac has never stored one.
    static func load() -> SymmetricKey? {
        guard let data = try? Data(contentsOf: url), data.count == 32 else { return nil }
        return SymmetricKey(data: data)
    }

    /// Persists a key with owner-only permissions. Fails silently: callers treat
    /// a failed write as "still locked" and never save over the library.
    @discardableResult
    static func save(_ key: SymmetricKey) -> Bool {
        let data = key.withUnsafeBytes { Data($0) }
        return FileManager.default.createFile(
            atPath: url.path,
            contents: data,
            attributes: [.posixPermissions: 0o600]
        )
    }
}
