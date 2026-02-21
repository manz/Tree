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
    @State private var savedCredentials: [CredentialManager.Credential] = []
    @State private var primaryWidth: CGFloat?  // nil = use 50% of available space
    @FocusState private var isURLFieldFocused: Bool

    private var activeNode: TreeNode? {
        activePanelIsPrimary ? navigationState.primaryNode : navigationState.secondaryNode
    }

    private var activeWebView: WKWebView? {
        guard let node = activeNode else { return nil }
        return navigationState.getWebView(for: node)
    }

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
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
                    .frame(
                        width: navigationState.secondaryNode != nil
                            ? (primaryWidth ?? geometry.size.width * 0.5)
                            : nil
                    )
                } else {
                    EmptyStateView()
                }

                if let secondaryNode = navigationState.secondaryNode {
                    // Draggable divider
                    ResizableDivider(
                        primaryWidth: $primaryWidth,
                        totalWidth: geometry.size.width
                    )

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
                }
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
        .onReceive(NotificationCenter.default.publisher(for: .reloadPage)) { _ in
            activeWebView?.reload()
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
                    .frame(width: DesignTokens.Dimensions.urlFieldWidth)
                }

                // Trailing items
                ToolbarItemGroup(placement: .primaryAction) {
                    // Autofill credentials
                    if !savedCredentials.isEmpty {
                        Menu {
                            ForEach(savedCredentials) { credential in
                                Button(action: { autofillCredential(credential) }) {
                                    Label(credential.username, systemImage: "person.fill")
                                }
                            }
                        } label: {
                            Image(systemName: "key.fill")
                                .foregroundStyle(.orange)
                        }
                        .help("Autofill password")
                    }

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
            // Check for saved credentials for this host
            if let host = node.url.host {
                savedCredentials = CredentialManager.shared.credentials(for: host)
            } else {
                savedCredentials = []
            }
        } else {
            savedCredentials = []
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

    private func autofillCredential(_ credential: CredentialManager.Credential) {
        guard let wv = activeWebView else { return }

        let script = """
        (function(username, password) {
            var inputs = document.querySelectorAll('input');
            for (var i = 0; i < inputs.length; i++) {
                var input = inputs[i];
                var type = (input.type || '').toLowerCase();
                var name = (input.name || '').toLowerCase();
                var id = (input.id || '').toLowerCase();

                if (type === 'email' || type === 'text' || name.includes('user') || name.includes('email') || name.includes('login') || id.includes('user') || id.includes('email') || id.includes('login')) {
                    input.value = username;
                    input.dispatchEvent(new Event('input', { bubbles: true }));
                }
                if (type === 'password') {
                    input.value = password;
                    input.dispatchEvent(new Event('input', { bubbles: true }));
                }
            }
        })
        """

        wv.callAsyncJavaScript(
            script,
            arguments: ["username": credential.username, "password": credential.password],
            in: nil,
            in: .page
        ) { result in
            if case .failure(let error) = result {
                print("[WebContentPanel] Autofill error: \(error)")
            }
        }
    }

}

// MARK: - Resizable Divider

struct ResizableDivider: View {
    @Binding var primaryWidth: CGFloat?
    let totalWidth: CGFloat

    @State private var dragStartWidth: CGFloat = 0

    private let dividerWidth: CGFloat = 8
    private let minWidth: CGFloat = 200  // Minimum for either panel

    private var currentPrimaryWidth: CGFloat {
        primaryWidth ?? (totalWidth * 0.5)
    }

    var body: some View {
        ZStack {
            // Background hit area
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.5))
                .frame(width: dividerWidth)

            // Visible handle
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.secondary.opacity(0.6))
                .frame(width: 4, height: 40)
        }
        .frame(width: dividerWidth)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartWidth == 0 {
                        dragStartWidth = currentPrimaryWidth
                    }

                    let newWidth = dragStartWidth + value.translation.width

                    // Simple clamp: keep both panels at least minWidth
                    let clampedWidth = max(minWidth, min(newWidth, totalWidth - dividerWidth - minWidth))
                    primaryWidth = clampedWidth
                }
                .onEnded { _ in
                    dragStartWidth = 0
                }
        )
        .onTapGesture(count: 2) {
            // Double-click to reset to 50/50
            withAnimation(.easeInOut(duration: 0.2)) {
                primaryWidth = nil
            }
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
                    onLoginFormDetected: { _ in },
                    onBecameActive: {
                        onActivate()
                    },
                    alwaysBranch: node.isPinned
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
        } catch {
            print("[WebPanel] Failed to save credential: \(error)")
        }
    }

    private func createChildNode(url: URL) {
        let child = TreeNode(url: url, title: "Loading...")
        child.parent = node
        node.children.append(child)
        modelContext.insert(child)

        if isPrimary {
            // Cmd+Click from primary → open in secondary
            navigationState.secondaryNode = child
        } else {
            // Cmd+Click from secondary → move secondary to primary, open new in secondary
            navigationState.primaryNode = navigationState.secondaryNode
            navigationState.secondaryNode = child
        }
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

            Text("Press ⌘⇧P to search")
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
