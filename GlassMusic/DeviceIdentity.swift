import UIKit
import Security
import CryptoKit

/// 设备专属 ID
/// iOS 不允许 App 读取真实 UDID（那需要苹果的设备证书接口），这里用系统能拿到的
/// `identifierForVendor`（本机对本厂商的唯一 UUID）作为种子，首次生成后写进钥匙串，
/// 之后卸载重装 / 覆盖安装都保持不变；极端情况下拿不到任何标识时退回随机 UUID。
/// 展示用短号 = 完整 ID 的 SHA-256 前 8 位（XXXX-XXXX），不直接暴露原始 UUID。
enum DeviceIdentity {
    private static let service = "com.liudubin.glassmusic.device"
    private static let account = "exclusiveDeviceID"

    /// 完整设备 ID（UUID 字符串），点「我的」页的 ID 可复制
    static let rawID: String = {
        if let saved = keychainRead(), !saved.isEmpty {
            return saved
        }
        let generated = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        keychainWrite(generated)
        return generated
    }()

    /// 展示用短号
    static let displayID: String = {
        let digest = SHA256.hash(data: Data(rawID.utf8))
        let hex = digest.map { String(format: "%02X", $0) }.joined()
        let start = hex.startIndex
        let first = hex[start..<hex.index(start, offsetBy: 4)]
        let second = hex[hex.index(start, offsetBy: 4)..<hex.index(start, offsetBy: 8)]
        return "\(first)-\(second)"
    }()

    // MARK: - 钥匙串

    private static func keychainRead() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }

    private static func keychainWrite(_ value: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
