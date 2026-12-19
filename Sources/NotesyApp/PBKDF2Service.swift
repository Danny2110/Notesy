import CryptoKit
import Foundation

/// Password-based key derivation: PBKDF2-HMAC-SHA256.
///
/// Implemented directly on CryptoKit's HMAC rather than the private
/// `CryptoKit.PBKDF2` module, which isn't available in every toolchain. The
/// result is the same algorithm with the same parameters: 100_000 iterations
/// and a 256-bit output.
///
/// The salt travels with the envelope, so the same password always decrypts
/// the same file on any Mac — which is what makes an exported `.nty`
/// importable on another Notesy setup.
struct PBKDF2Service {
    static let iterations = 100_000
    static let outputSize = 32 // SHA-256 output size, 256-bit key
    private static let hashLength = 32

    /// Derives a 256-bit key from a password and a salt.
    static func derive(password: String, salt: Data) -> SymmetricKey {
        let passwordData = Data(password.utf8)
        let blocks = (outputSize + hashLength - 1) / hashLength
        var derived = Data()

        for i in 1...blocks {
            var counter = UInt32(i).bigEndian
            var block = salt
            block.append(Data(bytes: &counter, count: 4))

            var u = hmac(key: passwordData, data: block)
            let first = u
            for _ in 2..<iterations {
                u = hmac(key: passwordData, data: u)
                for j in 0..<u.count { u[j] ^= first[j] }
            }
            derived.append(u)
        }

        return SymmetricKey(data: derived.prefix(outputSize))
    }

    private static func hmac(key: Data, data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
    }
}