import CryptoKit
import Foundation

/// Password-based envelope for the encrypted note store.
///
/// Two modes, chosen at save time:
/// - **machine** — the key is the Mac's hardware-backed keychain key. The
///   file only opens on the Mac that wrote it.
/// - **password** — the key is derived from a password with PBKDF2-HMAC-SHA256
///   (100_000 iterations, 256-bit output). The salt is stored in the envelope,
///   so the same password decrypts the file on any Mac. This is what makes an
///   exported `.nty` importable on another Notesy setup.
///
/// The envelope also carries every drawing asset a note references, so a
/// single `.nty` is a complete, self-contained backup of a note or a whole
/// library — no separate Media folder to lose.
struct NoteEnvelope: Codable {
    let version: Int
    let mode: EncryptionMode
    let salt: Data
    let iv: Data
    let tag: Data
    let ciphertext: Data
    let assets: [NoteAsset]
}

enum EncryptionMode: String, Codable {
    case machine
    case password
}

/// One embedded asset: a drawing's PNG or stroke sidecar, named so the note
/// can reference it by name after import.
struct NoteAsset: Codable {
    let name: String
    let kind: String
    let data: Data
}