import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
#if canImport(Security)
import Security
#endif

/// 剪贴板本地 AES-256-GCM 静态加解密保险库（钥匙串按需懒加载，明文向后兼容透传）
public final class OmniClipboardCryptoVault: @unchecked Sendable {
    public static let stringCipherPrefix = "enc:v1:"
    public static let blobCipherMagic = Data("OMNIENC1".utf8)

    private static let keychainService = "com.torus.clipboard.vault"
    private static let keychainAccount = "aes256-gcm-v1"

    private let lock = NSLock()
    #if canImport(CryptoKit)
    private var cachedKey: SymmetricKey?
    private let injectedKey: SymmetricKey?

    public init(injectedKey: SymmetricKey? = nil) {
        self.injectedKey = injectedKey
        self.cachedKey = injectedKey
    }
    #else
    public init() {}
    #endif

    public static func isEncryptedString(_ value: String) -> Bool {
        value.hasPrefix(stringCipherPrefix)
    }

    public static func isEncryptedData(_ data: Data) -> Bool {
        data.starts(with: blobCipherMagic)
    }

    public func encryptString(_ plain: String) -> String {
        guard !plain.isEmpty, !Self.isEncryptedString(plain) else { return plain }
        guard let sealed = encryptData(Data(plain.utf8)) else { return plain }
        // 跳过 8 字节 blob 魔数头以使用更紧凑的字符串前缀
        let rawCombined = sealed.dropFirst(Self.blobCipherMagic.count)
        return Self.stringCipherPrefix + Data(rawCombined).base64EncodedString()
    }

    public func decryptString(_ stored: String) -> String {
        guard Self.isEncryptedString(stored) else { return stored }
        let b64 = String(stored.dropFirst(Self.stringCipherPrefix.count))
        guard let combined = Data(base64Encoded: b64) else { return stored }
        var wrapped = Self.blobCipherMagic
        wrapped.append(combined)
        guard let plainData = decryptData(wrapped),
              let decoded = String(data: plainData, encoding: .utf8) else {
            return stored
        }
        return decoded
    }

    public func encryptData(_ plain: Data) -> Data? {
        guard !plain.isEmpty else { return plain }
        if Self.isEncryptedData(plain) { return plain }
        #if canImport(CryptoKit)
        guard let key = resolveOrCreateKey() else { return nil }
        do {
            let box = try AES.GCM.seal(plain, using: key)
            guard let combined = box.combined else { return nil }
            var output = Data(capacity: Self.blobCipherMagic.count + combined.count)
            output.append(Self.blobCipherMagic)
            output.append(combined)
            return output
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    public func decryptData(_ stored: Data) -> Data? {
        guard Self.isEncryptedData(stored) else { return stored }
        #if canImport(CryptoKit)
        guard let key = resolveOrCreateKey() else { return nil }
        let combined = stored.dropFirst(Self.blobCipherMagic.count)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key)
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    #if canImport(CryptoKit)
    private func resolveOrCreateKey() -> SymmetricKey? {
        lock.lock()
        defer { lock.unlock() }
        if let cachedKey { return cachedKey }
        if let injectedKey {
            cachedKey = injectedKey
            return injectedKey
        }
        #if canImport(Security) && os(macOS)
        if let existingData = loadKeyDataFromKeychain(), existingData.count == 32 {
            let key = SymmetricKey(data: existingData)
            cachedKey = key
            return key
        }
        let fresh = SymmetricKey(size: .bits256)
        let rawData = fresh.withUnsafeBytes { Data($0) }
        if saveKeyDataToKeychain(rawData) {
            cachedKey = fresh
            return fresh
        }
        return nil
        #else
        return nil
        #endif
    }

    #if canImport(Security) && os(macOS)
    private func loadKeyDataFromKeychain() -> Data? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.keychainService,
            kSecAttrAccount: Self.keychainAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    private func saveKeyDataToKeychain(_ data: Data) -> Bool {
        let baseQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.keychainService,
            kSecAttrAccount: Self.keychainAccount
        ]
        SecItemDelete(baseQuery as CFDictionary)
        var addQuery = baseQuery
        addQuery[kSecValueData] = data
        addQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        return status == errSecSuccess
    }
    #endif
    #endif
}
