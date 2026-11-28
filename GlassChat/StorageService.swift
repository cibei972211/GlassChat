import Foundation
import CryptoKit
import Security

/// 本地加密存储：AES-GCM 加密后写入 Application Support，密钥存 Keychain
final class StorageService {
    static let shared = StorageService()

    private let folder: URL
    private let key: SymmetricKey

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("GlassChatData", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        key = Self.loadOrCreateKey()
    }

    private func url(_ name: String) -> URL {
        folder.appendingPathComponent("\(name).enc")
    }

    func save<T: Encodable>(_ value: T, name: String) {
        do {
            let data = try JSONEncoder().encode(value)
            let box = try AES.GCM.seal(data, using: key)
            if let combined = box.combined {
                try combined.write(to: url(name), options: .atomic)
            }
        } catch {
            // 隐私模式/磁盘异常时静默降级，不影响前台使用
        }
    }

    func load<T: Decodable>(_ type: T.Type, name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        guard let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        guard let plain = try? AES.GCM.open(box, using: key) else { return nil }
        return try? JSONDecoder().decode(type, from: plain)
    }

    func backupRawURL() -> URL { folder }

    // MARK: - Keychain 密钥管理

    private static let keyService = "com.glasschat.masterkey"

    private static func loadOrCreateKey() -> SymmetricKey {
        if let data = readKey() {
            return SymmetricKey(data: data)
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, 32, &bytes)
        let data = Data(bytes)
        writeKey(data)
        return SymmetricKey(data: data)
    }

    private static func readKey() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keyService,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func writeKey(_ data: Data) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keyService
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        SecItemAdd(add as CFDictionary, nil)
    }
}
