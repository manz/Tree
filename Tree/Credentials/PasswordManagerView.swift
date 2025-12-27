//
//  PasswordManagerView.swift
//  Tree
//
//  Created by Claude on 25/12/2025.
//

import SwiftUI

struct PasswordManagerView: View {
    @State private var credentials: [CredentialManager.Credential] = []
    @State private var searchText: String = ""
    @State private var selectedCredential: CredentialManager.Credential?
    @State private var showDeleteConfirmation: Bool = false
    @State private var credentialToDelete: CredentialManager.Credential?

    private var filteredCredentials: [CredentialManager.Credential] {
        if searchText.isEmpty {
            return credentials
        }
        return credentials.filter {
            $0.host.localizedCaseInsensitiveContains(searchText) ||
            $0.username.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var groupedCredentials: [String: [CredentialManager.Credential]] {
        Dictionary(grouping: filteredCredentials) { $0.host }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "key.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                Text("Password Manager")
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                Text("\(credentials.count) saved")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()

            Divider()

            // Search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search passwords...", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(10)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal)
            .padding(.vertical, 8)

            // List
            if credentials.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "key.slash")
                        .font(.system(size: 48, weight: .ultraLight))
                        .foregroundStyle(.tertiary)
                    Text("No saved passwords")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text("Passwords you save will appear here")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            } else {
                List {
                    ForEach(groupedCredentials.keys.sorted(), id: \.self) { host in
                        Section(host) {
                            ForEach(groupedCredentials[host] ?? []) { credential in
                                CredentialRow(
                                    credential: credential,
                                    onCopyUsername: { copyToClipboard(credential.username) },
                                    onCopyPassword: { copyToClipboard(credential.password) },
                                    onDelete: {
                                        credentialToDelete = credential
                                        showDeleteConfirmation = true
                                    }
                                )
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(minWidth: 400, minHeight: 500)
        .onAppear {
            loadCredentials()
        }
        .alert("Delete Password?", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {
                credentialToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let cred = credentialToDelete {
                    deleteCredential(cred)
                }
                credentialToDelete = nil
            }
        } message: {
            if let cred = credentialToDelete {
                Text("Delete password for \(cred.username) on \(cred.host)?")
            }
        }
    }

    private func loadCredentials() {
        credentials = CredentialManager.shared.getAllCredentials()
    }

    private func deleteCredential(_ credential: CredentialManager.Credential) {
        do {
            try CredentialManager.shared.delete(credential)
            loadCredentials()
        } catch {
            print("[PasswordManager] Failed to delete: \(error)")
        }
    }

    private func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

struct CredentialRow: View {
    let credential: CredentialManager.Credential
    let onCopyUsername: () -> Void
    let onCopyPassword: () -> Void
    let onDelete: () -> Void

    @State private var showPassword: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "person.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Text(credential.username)
                    .font(.system(size: 13, weight: .medium))

                Spacer()

                Button(action: onCopyUsername) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .help("Copy username")
            }

            HStack {
                Image(systemName: "key.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                if showPassword {
                    Text(credential.password)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    Text(String(repeating: "•", count: min(credential.password.count, 12)))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(action: { showPassword.toggle() }) {
                    Image(systemName: showPassword ? "eye.slash" : "eye")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .help(showPassword ? "Hide password" : "Show password")

                Button(action: onCopyPassword) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .help("Copy password")
            }

            HStack {
                Text("Last used: \(credential.lastUsedAt.formatted(.relative(presentation: .named)))")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)

                Spacer()

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
                .help("Delete password")
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    PasswordManagerView()
}
