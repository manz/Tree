//
//  BrowserView.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import SwiftUI
import SwiftData

struct BrowserView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var allNodes: [TreeNode]
    @State private var navigationState = NavigationState()
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var hasRestoredSession = false

    var body: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                SidebarView(navigationState: navigationState)
                    .navigationSplitViewColumnWidth(
                        min: DesignTokens.Dimensions.sidebarMinWidth,
                        ideal: DesignTokens.Dimensions.sidebarIdealWidth,
                        max: DesignTokens.Dimensions.sidebarMaxWidth
                    )
            } detail: {
                WebContentPanel(navigationState: navigationState)
            }
            .navigationSplitViewStyle(.balanced)

            // Search overlay
            if navigationState.isSearchVisible {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture {
                        navigationState.hideSearch()
                    }
                    .transition(.opacity)

                SearchOverlay(navigationState: navigationState)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.95).combined(with: .opacity),
                        removal: .scale(scale: 0.95).combined(with: .opacity)
                    ))
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: navigationState.isSearchVisible)
        .onReceive(NotificationCenter.default.publisher(for: .showSearch)) { _ in
            navigationState.showSearch()
        }
        .onReceive(NotificationCenter.default.publisher(for: .newTab)) { _ in
            createNewTab()
        }
        .onReceive(NotificationCenter.default.publisher(for: .newWindow)) { _ in
            // New window is handled by the system
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleSidebar)) { _ in
            withAnimation {
                columnVisibility = columnVisibility == .all ? .detailOnly : .all
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .closeTab)) { _ in
            // Save state before closing
            navigationState.saveAllWebViewStates()
            navigationState.closePrimary()
        }
        .onReceive(NotificationCenter.default.publisher(for: .pruneTab)) { _ in
            pruneCurrentNode()
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToParent)) { _ in
            if let parent = navigationState.primaryNode?.parent {
                navigationState.select(parent)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToChild)) { _ in
            if let firstChild = navigationState.primaryNode?.children.first {
                navigationState.select(firstChild)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToPreviousSibling)) { _ in
            navigateToSibling(direction: -1)
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToNextSibling)) { _ in
            navigateToSibling(direction: 1)
        }
        .focusedSceneValue(\.navigationState, navigationState)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                // Save WebView states when app goes to background
                navigationState.saveAllWebViewStates()
            }
        }
        .onAppear {
            // Restore last session
            if !hasRestoredSession && !allNodes.isEmpty {
                navigationState.restoreLastSession(from: allNodes)
                hasRestoredSession = true
            }

            // Set up extension tab creation handler
            WebExtensionManager.shared.createTabHandler = { [weak navigationState] url, shouldActivate in
                guard let navigationState else { return nil }
                let node = TreeNode(
                    url: url ?? AppConstants.defaultURL,
                    title: url?.host ?? "New Tab"
                )
                modelContext.insert(node)

                let webView = navigationState.getWebView(for: node)

                if shouldActivate {
                    navigationState.select(node)
                }

                return (node.nodeId, webView)
            }

            // Set up extension callbacks
            setupExtensionCallbacks()

            // Also save on app termination
            NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification,
                object: nil,
                queue: .main
            ) { [navigationState] _ in
                // We're on main queue, so this is safe
                MainActor.assumeIsolated {
                    navigationState.saveAllWebViewStates()
                }
            }
        }
        .onChange(of: allNodes) { _, newNodes in
            // Restore session once nodes are loaded
            if !hasRestoredSession && !newNodes.isEmpty {
                navigationState.restoreLastSession(from: newNodes)
                hasRestoredSession = true
            }
        }
    }

    private func createNewTab() {
        let node = TreeNode(
            url: AppConstants.defaultURL,
            title: "New Tab"
        )

        if let parent = navigationState.contextualRoot {
            node.sortOrder = parent.children.count
            parent.addChild(node)
        }

        modelContext.insert(node)
        navigationState.select(node)
    }

    private func pruneCurrentNode() {
        guard let node = navigationState.primaryNode else { return }

        // Clean up WebView state recursively
        pruneNodeStatesRecursively(node)

        // Close the panel
        navigationState.closePrimary()

        // Prune from model
        modelContext.delete(node)
    }

    private func pruneNodeStatesRecursively(_ node: TreeNode) {
        navigationState.removeWebViewAndState(for: node.nodeId)
        for child in node.children {
            pruneNodeStatesRecursively(child)
        }
    }

    private func navigateToSibling(direction: Int) {
        guard let node = navigationState.primaryNode else { return }

        let siblings: [TreeNode]
        if let parent = node.parent {
            siblings = parent.children
        } else {
            // Root level - get all root nodes
            siblings = allNodes.filter { $0.parent == nil }
        }

        guard let currentIndex = siblings.firstIndex(where: { $0.nodeId == node.nodeId }) else { return }

        let newIndex = currentIndex + direction
        if newIndex >= 0 && newIndex < siblings.count {
            navigationState.select(siblings[newIndex])
        }
    }

    private func setupExtensionCallbacks() {
        // Capture local copies to avoid type-checking issues with @Query
        let nodes = allNodes
        let navState = navigationState

        // Set up isPinned callback for extensions
        WebExtensionManager.shared.isPinnedCallback = { nodeId in
            nodes.first { $0.nodeId == nodeId }?.isPinned ?? false
        }

        // Set up activate callback for extensions
        WebExtensionManager.shared.activateTabCallback = { nodeId in
            if let node = nodes.first(where: { $0.nodeId == nodeId }) {
                navState.select(node)
            }
        }
    }
}

// MARK: - Focused Values

struct NavigationStateFocusedValueKey: FocusedValueKey {
    typealias Value = NavigationState
}

extension FocusedValues {
    var navigationState: NavigationState? {
        get { self[NavigationStateFocusedValueKey.self] }
        set { self[NavigationStateFocusedValueKey.self] = newValue }
    }
}

#Preview {
    BrowserView()
        .modelContainer(for: TreeNode.self, inMemory: true)
}
