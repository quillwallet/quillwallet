import Foundation
import Security

enum KeychainHelper {
    private static let service = "com.local.macbarwallet"
    private static let account = "ethereum_private_key"

    /// 保存 64 位十六进制私钥到 macOS Keychain
    static func savePrivateKey(_ hexKey: String) -> Bool {
        let cleanHex = hexKey.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "0x", with: "")
            .lowercased()

        guard cleanHex.count == 64,
              let data = cleanHex.data(using: .utf8) else {
            return false
        }

        // 先删除旧记录，确保覆盖更新
        deletePrivateKey()

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            // 仅在当前 Mac 设备解锁状态下可访问，不随 iCloud 同步到云端
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }

    /// 从 Keychain 读取私钥
    static func loadPrivateKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let hexKey = String(data: data, encoding: .utf8) else {
            return nil
        }
        return hexKey
    }

    /// 删除已存储的私钥
    static func deletePrivateKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

