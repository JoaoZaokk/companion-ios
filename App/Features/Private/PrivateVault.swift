import Foundation
import CryptoKit
import LocalAuthentication

/// Encrypted, on-device vault for **private** conversations. Records are AES-GCM
/// encrypted with a 256-bit key kept in the Keychain (device-only, not synced);
/// **viewing** them is gated behind Face ID / passcode (LocalAuthentication).
///
/// Privacy model: data is encrypted at rest, and the private list only opens
/// after biometric auth. Saving (during a conversation) doesn't prompt — only
/// reading-to-view does. (Future hardening: biometry-gate the key itself.)
@MainActor
final class PrivateVault: ObservableObject {
    static let shared = PrivateVault()

    struct Record: Codable, Identifiable {
        var id: String
        var title: String
        var at: Date
        var lines: [Line]
        struct Line: Codable { var role: String; var text: String }
    }

    @Published private(set) var unlocked = false
    @Published private(set) var records: [Record] = []
    @Published var error: String?

    private let fileURL: URL
    private let key: SymmetricKey

    init() {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        fileURL = dir.appendingPathComponent("companion-private.bin")
        key = Self.loadOrCreateKey()
    }

    var biometricsAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    // MARK: - Lock / unlock (Face ID)

    func unlock() async -> Bool {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Usar senha"
        let reason = "Abrir suas conversas privadas"
        let ok: Bool = await withCheckedContinuation { cont in
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, err in
                if let err, !success { Task { @MainActor in self.error = err.localizedDescription } }
                cont.resume(returning: success)
            }
        }
        if ok { records = readAll(); unlocked = true }
        return ok
    }

    func lock() { unlocked = false; records = [] }

    // MARK: - CRUD (encrypted)

    /// Upsert a private record. Doesn't require an unlock (encrypting is silent).
    func save(_ rec: Record) {
        var all = readAll()
        all.removeAll { $0.id == rec.id }
        all.append(rec)
        all.sort { $0.at > $1.at }
        writeAll(all)
        if unlocked { records = all }
    }

    func delete(_ id: String) {
        var all = readAll()
        all.removeAll { $0.id == id }
        writeAll(all)
        records = all
    }

    func clear() { try? FileManager.default.removeItem(at: fileURL); records = [] }

    // MARK: - Crypto

    private func readAll() -> [Record] {
        guard let blob = try? Data(contentsOf: fileURL),
              let box = try? AES.GCM.SealedBox(combined: blob),
              let data = try? AES.GCM.open(box, using: key),
              let recs = try? JSONDecoder().decode([Record].self, from: data) else { return [] }
        return recs
    }

    private func writeAll(_ recs: [Record]) {
        guard let data = try? JSONEncoder().encode(recs),
              let sealed = try? AES.GCM.seal(data, using: key).combined else { return }
        try? sealed.write(to: fileURL, options: .completeFileProtection)
    }

    // MARK: - Key (Keychain, device-only)

    private static let keyService = "companion.vault.key"

    private static func loadOrCreateKey() -> SymmetricKey {
        if let data = keychainGet(keyService) { return SymmetricKey(data: data) }
        let key = SymmetricKey(size: .bits256)
        keychainSet(keyService, key.withUnsafeBytes { Data($0) })
        return key
    }

    private static func keychainGet(_ account: String) -> Data? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }

    private static func keychainSet(_ account: String, _ data: Data) {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
