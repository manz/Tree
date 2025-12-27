//
//  CredentialManager.swift
//  Tree
//
//  Created by Claude on 25/12/2025.
//

import Foundation
import Security

/// Manages credentials stored in the local Keychain
@MainActor
final class CredentialManager {
    static let shared = CredentialManager()

    private let servicePrefix = "net.ringum.Tree"

    private init() {}

    // MARK: - Credential Model

    struct Credential: Identifiable, Codable {
        let id: UUID
        let host: String
        let username: String
        let password: String
        let createdAt: Date
        var lastUsedAt: Date

        init(host: String, username: String, password: String) {
            self.id = UUID()
            self.host = host
            self.username = username
            self.password = password
            self.createdAt = Date()
            self.lastUsedAt = Date()
        }
    }

    // MARK: - Public API

    /// Saves a credential to the Keychain
    func save(host: String, username: String, password: String) throws {
        let credential = Credential(host: host, username: username, password: password)
        print("[CredentialManager] Attempting to save credential for \(host), user: \(username)")
        try saveToKeychain(credential)
        print("[CredentialManager] Successfully saved credential for \(host)")

        // Verify it was saved
        let saved = credentials(for: host)
        print("[CredentialManager] Verification: found \(saved.count) credentials for \(host)")
    }

    /// Gets all credentials for a host
    func credentials(for host: String) -> [Credential] {
        let all = getAllCredentials()
        let filtered = all.filter { $0.host == host }
        print("[CredentialManager] Looking for host '\(host)' - found \(filtered.count) of \(all.count) total")
        if !all.isEmpty {
            print("[CredentialManager] Stored hosts: \(all.map { $0.host })")
        }
        return filtered
    }

    /// Gets all stored credentials
    func getAllCredentials() -> [Credential] {
        do {
            return try loadAllFromKeychain()
        } catch {
            print("[CredentialManager] Failed to load credentials: \(error)")
            return []
        }
    }

    /// Updates the last used date for a credential
    func markUsed(_ credential: Credential) {
        var updated = credential
        updated.lastUsedAt = Date()
        try? updateInKeychain(updated)
    }

    /// Deletes a credential
    func delete(_ credential: Credential) throws {
        try deleteFromKeychain(credential)
        print("[CredentialManager] Deleted credential for \(credential.host)")
    }

    /// Deletes all credentials for a host
    func deleteAll(for host: String) throws {
        let creds = credentials(for: host)
        for cred in creds {
            try deleteFromKeychain(cred)
        }
    }

    // MARK: - Keychain Operations

    private var keychainService: String {
        "\(servicePrefix).credentials"
    }

    private func saveToKeychain(_ credential: Credential) throws {
        let data = try JSONEncoder().encode(credential)

        // Query for finding/deleting existing item
        let searchQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: credential.id.uuidString
        ]

        // Delete existing if any
        SecItemDelete(searchQuery as CFDictionary)

        // Full query for adding
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: credential.id.uuidString,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status != errSecSuccess {
            print("[CredentialManager] Keychain save failed with status: \(status) (\(SecCopyErrorMessageString(status, nil) ?? "unknown" as CFString))")
            throw KeychainError.saveFailed(status)
        }
    }

    private func updateInKeychain(_ credential: Credential) throws {
        let data = try JSONEncoder().encode(credential)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: credential.id.uuidString
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        guard status == errSecSuccess else {
            throw KeychainError.updateFailed(status)
        }
    }

    private func loadAllFromKeychain() throws -> [Credential] {
        // First, get all account names
        let listQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]

        var listResult: AnyObject?
        let listStatus = SecItemCopyMatching(listQuery as CFDictionary, &listResult)

        if listStatus == errSecItemNotFound {
            print("[CredentialManager] No credentials found in keychain")
            return []
        }

        if listStatus != errSecSuccess {
            print("[CredentialManager] Keychain list failed with status: \(listStatus) (\(SecCopyErrorMessageString(listStatus, nil) ?? "unknown" as CFString))")
            throw KeychainError.loadFailed(listStatus)
        }

        guard let items = listResult as? [[String: Any]] else {
            print("[CredentialManager] Keychain returned unexpected type: \(type(of: listResult))")
            return []
        }

        print("[CredentialManager] Found \(items.count) items in keychain")

        // Now fetch each item's data individually
        var credentials: [Credential] = []
        let decoder = JSONDecoder()

        for item in items {
            guard let account = item[kSecAttrAccount as String] as? String else { continue }

            let dataQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true
            ]

            var dataResult: AnyObject?
            let dataStatus = SecItemCopyMatching(dataQuery as CFDictionary, &dataResult)

            if dataStatus == errSecSuccess,
               let data = dataResult as? Data,
               let credential = try? decoder.decode(Credential.self, from: data) {
                credentials.append(credential)
            }
        }

        return credentials.sorted { $0.lastUsedAt > $1.lastUsedAt }
    }

    private func deleteFromKeychain(_ credential: Credential) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: credential.id.uuidString
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.deleteFailed(status)
        }
    }

    // MARK: - Errors

    enum KeychainError: LocalizedError {
        case saveFailed(OSStatus)
        case updateFailed(OSStatus)
        case loadFailed(OSStatus)
        case deleteFailed(OSStatus)

        var errorDescription: String? {
            switch self {
            case .saveFailed(let status):
                return "Failed to save credential: \(status)"
            case .updateFailed(let status):
                return "Failed to update credential: \(status)"
            case .loadFailed(let status):
                return "Failed to load credentials: \(status)"
            case .deleteFailed(let status):
                return "Failed to delete credential: \(status)"
            }
        }
    }
}
