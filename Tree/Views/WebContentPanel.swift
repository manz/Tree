//
//  WebContentPanel.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import SwiftUI
import SwiftData
import WebKit

struct WebContentPanel: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var navigationState: NavigationState

    var body: some View {
        HStack(spacing: 1) {
            if let primaryNode = navigationState.primaryNode {
                WebPanel(
                    node: primaryNode,
                    navigationState: navigationState,
                    isPrimary: true
                )
                .id("primary-\(primaryNode.nodeId)")
                .frame(minWidth: 400)
            } else {
                EmptyStateView()
                    .frame(minWidth: 400)
            }

            if let secondaryNode = navigationState.secondaryNode {
                Divider()

                WebPanel(
                    node: secondaryNode,
                    navigationState: navigationState,
                    isPrimary: false
                )
                .id("secondary-\(secondaryNode.nodeId)")
                .frame(minWidth: 300)
            }
        }
    }
}

struct WebPanel: View {
    @Environment(\.modelContext) private var modelContext
    let node: TreeNode
    @Bindable var navigationState: NavigationState
    let isPrimary: Bool

    @State private var urlText: String = ""
    @State private var webView: WKWebView?
    @State private var canGoBack: Bool = false
    @State private var canGoForward: Bool = false
    @State private var pendingCredential: (host: String, username: String, password: String)?
    @State private var showSavePrompt: Bool = false
    @State private var hasLoginForm: Bool = false
    @State private var savedCredentials: [CredentialManager.Credential] = []
    @State private var showAutofillMenu: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            AddressBar(
                urlText: $urlText,
                node: node,
                isPrimary: isPrimary,
                onNavigate: navigateToURL,
                onClose: closePanel,
                onSwap: navigationState.swap,
                onGoBack: {
                    webView?.goBack()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(100))
                        updateNavigationState()
                    }
                },
                onGoForward: {
                    webView?.goForward()
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(100))
                        updateNavigationState()
                    }
                },
                onReload: { webView?.reload() },
                canGoBack: canGoBack,
                canGoForward: canGoForward,
                hasLoginForm: hasLoginForm,
                savedCredentials: savedCredentials,
                onAutofill: autofillCredential
            )

            Divider()
                .opacity(0.5)

            if let wv = webView {
                WebKitView(
                    webView: wv,
                    onTitleChange: { [weak node] title in
                        node?.title = title
                    },
                    onURLChange: { [weak node, weak wv] url in
                        if let url {
                            node?.url = url
                            Task { @MainActor in
                                urlText = url.absoluteString
                                canGoBack = wv?.canGoBack ?? false
                                canGoForward = wv?.canGoForward ?? false
                            }
                        }
                    },
                    onCreateChild: { url in
                        createChildNode(url: url)
                    },
                    onFaviconChange: { [weak node] data in
                        node?.faviconData = data
                    },
                    onNavigationStateChange: { back, forward in
                        canGoBack = back
                        canGoForward = forward
                    },
                    onCredentialsCaptured: { host, username, password in
                        handleCredentialsCaptured(host: host, username: username, password: password)
                    },
                    onLoginFormDetected: { host in
                        hasLoginForm = true
                        checkForSavedCredentials(host: host)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Save credential prompt
            if showSavePrompt, let cred = pendingCredential {
                SaveCredentialBar(
                    host: cred.host,
                    username: cred.username,
                    onSave: {
                        saveCredential(host: cred.host, username: cred.username, password: cred.password)
                        showSavePrompt = false
                        pendingCredential = nil
                    },
                    onDismiss: {
                        showSavePrompt = false
                        pendingCredential = nil
                    }
                )
            }
        }
        .background(.ultraThinMaterial)
        .task(id: node.nodeId) {
            urlText = node.url.absoluteString
            webView = navigationState.getWebView(for: node)
            updateNavigationState()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openWebInspector)) { _ in
            guard isPrimary, let wv = webView else { return }
            let inspectorSel = Selector(("_inspector"))
            guard wv.responds(to: inspectorSel),
                  let inspector = wv.perform(inspectorSel)?.takeUnretainedValue() else {
                print("[WebPanel] No _inspector")
                return
            }

            // Show first
            let showSel = Selector(("show"))
            if inspector.responds(to: showSel) {
                _ = inspector.perform(showSel)
            }

            // Then detach to separate window after a brief delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                let detachSel = Selector(("detach"))
                if inspector.responds(to: detachSel) {
                    print("[WebPanel] Calling detach")
                    _ = inspector.perform(detachSel)
                }
            }
        }
    }

    private func handleCredentialsCaptured(host: String, username: String, password: String) {
        // Check if we already have this credential
        let existing = CredentialManager.shared.credentials(for: host)
        if existing.contains(where: { $0.username == username && $0.password == password }) {
            return  // Already saved
        }

        pendingCredential = (host, username, password)
        showSavePrompt = true
    }

    private func saveCredential(host: String, username: String, password: String) {
        do {
            try CredentialManager.shared.save(host: host, username: username, password: password)
            checkForSavedCredentials(host: host)
        } catch {
            print("[WebPanel] Failed to save credential: \(error)")
        }
    }

    private func checkForSavedCredentials(host: String) {
        savedCredentials = CredentialManager.shared.credentials(for: host)
    }

    private func updateNavigationState() {
        canGoBack = webView?.canGoBack ?? false
        canGoForward = webView?.canGoForward ?? false
    }

    private func autofillCredential(_ credential: CredentialManager.Credential) {
        guard let wv = webView else { return }

        let script = LoginFormScript.autofill(username: credential.username, password: credential.password)
        wv.evaluateJavaScript(script) { result, error in
            if let error = error {
                print("[WebPanel] Autofill failed: \(error)")
            } else {
                CredentialManager.shared.markUsed(credential)
            }
        }
    }

    private func navigateToURL() {
        var urlString = urlText.trimmingCharacters(in: .whitespacesAndNewlines)

        // Add https:// if no scheme is present
        if !urlString.contains("://") {
            if urlString.contains(".") {
                urlString = "https://\(urlString)"
            } else {
                // Treat as search query
                urlString = "https://www.google.com/search?q=\(urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlString)"
            }
        }

        guard let url = URL(string: urlString) else { return }

        node.url = url
        webView?.load(URLRequest(url: url))

        // Update navigation state after a short delay to allow WebKit to update
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            updateNavigationState()
        }
    }

    private func closePanel() {
        // Save WebView state before closing
        if let wv = webView {
            WebViewStateManager.shared.saveState(of: wv, for: node.nodeId)
        }

        if isPrimary {
            navigationState.closePrimary()
        } else {
            navigationState.closeSecondary()
        }
    }

    private func createChildNode(url: URL) {
        let child = TreeNode(url: url, title: "Loading...")
        child.parent = node
        node.children.append(child)
        modelContext.insert(child)

        navigationState.selectFromBranch(child)
    }
}

struct AddressBar: View {
    @Binding var urlText: String
    let node: TreeNode
    let isPrimary: Bool
    let onNavigate: () -> Void
    let onClose: () -> Void
    let onSwap: () -> Void
    let onGoBack: () -> Void
    let onGoForward: () -> Void
    let onReload: () -> Void
    var canGoBack: Bool = false
    var canGoForward: Bool = false
    var hasLoginForm: Bool = false
    var savedCredentials: [CredentialManager.Credential] = []
    var onAutofill: ((CredentialManager.Credential) -> Void)?

    @FocusState private var isURLFieldFocused: Bool
    @State private var showBlockerPopover: Bool = false
    @State private var showCredentialsPopover: Bool = false

    private var isGhosteryLoaded: Bool {
        WebExtensionManager.shared.isLoaded
    }

    var body: some View {
        HStack(spacing: 8) {
            // Navigation buttons
            HStack(spacing: 4) {
                Button(action: onGoBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(canGoBack ? .primary : .tertiary)
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .disabled(!canGoBack)

                Button(action: onGoForward) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(canGoForward ? .primary : .tertiary)
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .disabled(!canGoForward)

                Button(action: onReload) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
            }

            // URL field
            HStack(spacing: 6) {
                Image(systemName: node.url.scheme == "https" ? "lock.fill" : "globe")
                    .font(.system(size: 11))
                    .foregroundStyle(node.url.scheme == "https" ? .green : .secondary)

                TextField("Enter URL or search", text: $urlText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isURLFieldFocused)
                    .onSubmit(onNavigate)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            // Password autofill button (only show if login form detected and credentials exist)
            if hasLoginForm && !savedCredentials.isEmpty {
                Button(action: { showCredentialsPopover.toggle() }) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .help("Autofill password")
                .popover(isPresented: $showCredentialsPopover, arrowEdge: .bottom) {
                    CredentialsPopover(
                        credentials: savedCredentials,
                        onSelect: { cred in
                            onAutofill?(cred)
                            showCredentialsPopover = false
                        }
                    )
                }
            }

            // Ghostery indicator
            Button(action: { showBlockerPopover.toggle() }) {
                Image(systemName: isGhosteryLoaded ? "shield.fill" : "shield.slash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isGhosteryLoaded ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
            .help(isGhosteryLoaded ? "Ghostery active" : "Ghostery not loaded")
            .popover(isPresented: $showBlockerPopover, arrowEdge: .bottom) {
                GhosteryPopover()
            }

            // Panel controls
            HStack(spacing: 4) {
                if !isPrimary {
                    Button(action: onSwap) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .help("Swap panels")
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .help("Close panel")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

}

// MARK: - Credential UI Components

struct SaveCredentialBar: View {
    let host: String
    let username: String
    let onSave: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "key.fill")
                .font(.system(size: 14))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Save password for \(host)?")
                    .font(.system(size: 12, weight: .medium))
                Text(username)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Save") {
                onSave()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("Not now") {
                onDismiss()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.1))
    }
}

struct CredentialsPopover: View {
    let credentials: [CredentialManager.Credential]
    let onSelect: (CredentialManager.Credential) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved Passwords")
                .font(.headline)
                .padding(.bottom, 4)

            ForEach(credentials) { credential in
                Button(action: { onSelect(credential) }) {
                    HStack {
                        Image(systemName: "person.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)

                        Text(credential.username)
                            .font(.system(size: 13))

                        Spacer()

                        Text("Autofill")
                            .font(.system(size: 11))
                            .foregroundStyle(.blue)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .frame(minWidth: 200)
    }
}

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "tree")
                .font(.system(size: 64, weight: .ultraLight))
                .foregroundStyle(.tertiary)

            Text("Tree Browser")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("Select a page from the sidebar or create a new session")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)

            Text("Press ⌘K to search")
                .font(.caption)
                .foregroundStyle(.quaternary)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }
}

struct GhosteryPopover: View {
    private var manager: WebExtensionManager { WebExtensionManager.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: manager.isLoaded ? "shield.fill" : "shield.slash")
                    .font(.system(size: 20))
                    .foregroundStyle(manager.isLoaded ? .green : .secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Ghostery")
                        .font(.headline)
                    Text(manager.isLoaded ? "Active" : "Not loaded")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if let error = manager.loadError {
                Divider()

                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error.localizedDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            Text("Ghostery blocks ads, trackers, and annoyances to protect your privacy and speed up browsing.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 260)
    }
}

#Preview {
    WebContentPanel(navigationState: NavigationState())
        .modelContainer(for: TreeNode.self, inMemory: true)
}
