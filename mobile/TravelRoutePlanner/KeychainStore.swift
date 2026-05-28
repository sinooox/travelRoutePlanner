import Foundation
import Security

struct StoredTokens: Sendable {
    var accessToken: String
    var refreshToken: String
}

final class KeychainStore: @unchecked Sendable {
    private let service: String

    init(service: String = "com.travelrouteplanner.TravelRoutePlanner.auth") {
        self.service = service
    }

    func loadTokens() -> StoredTokens? {
        guard let data = readData(account: "tokens"),
              let obj = try? JSONDecoder().decode(StoredTokens.self, from: data)
        else { return nil }
        return obj
    }

    func saveTokens(_ tokens: StoredTokens) throws {
        let data = try JSONEncoder().encode(tokens)
        try writeData(data, account: "tokens")
    }

    func clearTokens() {
        delete(account: "tokens")
    }

    private func readData(account: String) -> Data? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        query[kSecUseDataProtectionKeychain as String] = true

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return data
    }

    private func writeData(_ data: Data, account: String) throws {
        delete(account: account)
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        query[kSecUseDataProtectionKeychain as String] = true

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    private func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

extension StoredTokens: Codable {}
