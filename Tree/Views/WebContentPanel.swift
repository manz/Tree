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

    // Track which panel is active for the toolbar
    @State private var activePanelIsPrimary = true
    @State private var urlText: String = ""
    @State private var canGoBack: Bool = false
    @State private var canGoForward: Bool = false
    @State private var showBlockerPopover: Bool = false
    @FocusState private var isURLFieldFocused: Bool

    private var activeNode: TreeNode? {
        activePanelIsPrimary ? navigationState.primaryNode : navigationState.secondaryNode
    }

    private var activeWebView: WKWebView? {
        guard let node = activeNode else { return nil }
        return navigationState.getWebView(for: node)
    }

    var body: some View {
        HStack(spacing: 1) {
            if let primaryNode = navigationState.primaryNode {
                WebPanel(
                    node: primaryNode,
                    navigationState: navigationState,
                    isPrimary: true,
                    isActive: activePanelIsPrimary,
                    onActivate: { activePanelIsPrimary = true },
                    onURLChange: { url in
                        if activePanelIsPrimary {
                            urlText = url.absoluteString
                        }
                    },
                    onNavigationChange: { back, forward in
                        if activePanelIsPrimary {
                            canGoBack = back
                            canGoForward = forward
                        }
                    }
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
                    isPrimary: false,
                    isActive: !activePanelIsPrimary,
                    onActivate: { activePanelIsPrimary = false },
                    onURLChange: { url in
                        if !activePanelIsPrimary {
                            urlText = url.absoluteString
                        }
                    },
                    onNavigationChange: { back, forward in
                        if !activePanelIsPrimary {
                            canGoBack = back
                            canGoForward = forward
                        }
                    }
                )
                .id("secondary-\(secondaryNode.nodeId)")
                .frame(minWidth: 300)
            }
        }
        .onChange(of: activePanelIsPrimary) { _, _ in
            updateToolbarState()
        }
        .onChange(of: navigationState.primaryNode?.nodeId) { _, _ in
            // Reset to primary when primary changes
            activePanelIsPrimary = true
            updateToolbarState()
        }
        .onChange(of: navigationState.secondaryNode?.nodeId) { _, newId in
            // If secondary is closed, switch to primary
            if newId == nil {
                activePanelIsPrimary = true
            }
            updateToolbarState()
        }
        .onAppear {
            updateToolbarState()
        }
        .toolbar {
            if activeNode != nil {
                // Navigation buttons
                ToolbarItemGroup(placement: .navigation) {
                    Button {
                        activeWebView?.goBack()
                        updateNavigationStateDelayed()
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(!canGoBack)
                    .help("Back")

                    Button {
                        activeWebView?.goForward()
                        updateNavigationStateDelayed()
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(!canGoForward)
                    .help("Forward")

                    Button {
                        activeWebView?.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Reload")
                }

                // URL field in the center
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        // Panel indicator when split
                        if navigationState.secondaryNode != nil {
                            Text(activePanelIsPrimary ? "L" : "R")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 16, height: 16)
                                .background(Color.secondary.opacity(0.2))
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }

                        Image(systemName: activeNode?.url.scheme == "https" ? "lock.fill" : "globe")
                            .font(.system(size: 11))
                            .foregroundStyle(activeNode?.url.scheme == "https" ? .green : .secondary)

                        TextField("Enter URL or search", text: $urlText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .focused($isURLFieldFocused)
                            .onSubmit(navigateToURL)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .frame(minWidth: 200, maxWidth: 600)
                }

                // Trailing items
                ToolbarItemGroup(placement: .primaryAction) {
                    // Ghostery indicator
                    Button {
                        showBlockerPopover.toggle()
                    } label: {
                        Image(systemName: WebExtensionManager.shared.isLoaded ? "shield.fill" : "shield.slash")
                            .foregroundStyle(WebExtensionManager.shared.isLoaded ? .green : .secondary)
                    }
                    .help(WebExtensionManager.shared.isLoaded ? "Ghostery active" : "Ghostery not loaded")
                    .popover(isPresented: $showBlockerPopover, arrowEdge: .bottom) {
                        GhosteryPopover()
                    }

                    if navigationState.secondaryNode != nil {
                        Button(action: navigationState.swap) {
                            Image(systemName: "arrow.left.arrow.right")
                        }
                        .help("Swap panels")
                    }

                    Button(action: closeActivePanel) {
                        Image(systemName: "xmark")
                    }
                    .help("Close panel")
                }
            }
        }
    }

    private func updateToolbarState() {
        if let node = activeNode {
            urlText = node.url.absoluteString
            canGoBack = activeWebView?.canGoBack ?? false
            canGoForward = activeWebView?.canGoForward ?? false
        }
    }

    private func updateNavigationStateDelayed() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            canGoBack = activeWebView?.canGoBack ?? false
            canGoForward = activeWebView?.canGoForward ?? false
        }
    }

    private func navigateToURL() {
        var urlString = urlText.trimmingCharacters(in: .whitespacesAndNewlines)

        if !urlString.contains("://") {
            if urlString.contains(".") {
                urlString = "https://\(urlString)"
            } else {
                urlString = "https://www.google.com/search?q=\(urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlString)"
            }
        }

        guard let url = URL(string: urlString) else { return }

        activeNode?.url = url
        activeWebView?.load(URLRequest(url: url))
        updateNavigationStateDelayed()
    }

    private func closeActivePanel() {
        if activePanelIsPrimary {
            navigationState.closePrimary()
        } else {
            navigationState.closeSecondary()
            activePanelIsPrimary = true
        }
    }
}

struct WebPanel: View {
    @Environment(\.modelContext) private var modelContext
    let node: TreeNode
    @Bindable var navigationState: NavigationState
    let isPrimary: Bool
    let isActive: Bool
    let onActivate: () -> Void
    let onURLChange: (URL) -> Void
    let onNavigationChange: (Bool, Bool) -> Void

    @State private var webView: WKWebView?
    @State private var pendingCredential: (host: String, username: String, password: String)?
    @State private var showSavePrompt: Bool = false
    @State private var hasLoginForm: Bool = false
    @State private var savedCredentials: [CredentialManager.Credential] = []

    var body: some View {
        VStack(spacing: 0) {
            if let wv = webView {
                WebKitView(
                    webView: wv,
                    onTitleChange: { [weak node] title in
                        node?.title = title
                    },
                    onURLChange: { [weak node] url in
                        if let url {
                            node?.url = url
                            onURLChange(url)
                        }
                    },
                    onCreateChild: { url in
                        createChildNode(url: url)
                    },
                    onFaviconChange: { [weak node] data in
                        node?.faviconData = data
                    },
                    onNavigationStateChange: { back, forward in
                        onNavigationChange(back, forward)
                    },
                    onCredentialsCaptured: { host, username, password in
                        handleCredentialsCaptured(host: host, username: username, password: password)
                    },
                    onLoginFormDetected: { host in
                        hasLoginForm = true
                        checkForSavedCredentials(host: host)
                    },
                    onBecameActive: {
                        onActivate()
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
        .background(Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            onActivate()
        }
        .task(id: node.nodeId) {
            webView = navigationState.getWebView(for: node)
        }
        .onReceive(NotificationCenter.default.publisher(for: .openWebInspector)) { _ in
            guard isActive, let wv = webView else { return }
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

    private func createChildNode(url: URL) {
        let child = TreeNode(url: url, title: "Loading...")
        child.parent = node
        node.children.append(child)
        modelContext.insert(child)

        navigationState.selectFromBranch(child)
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
