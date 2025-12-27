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
                    .navigationSplitViewColumnWidth(min: 220, ideal: 280, max: 400)
            } detail: {
                WebContentPanel(navigationState: navigationState)
            }
            .navigationSplitViewStyle(.balanced)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button(action: { navigationState.showSearch() }) {
                        Label("Search", systemImage: "magnifyingglass")
                    }
                    .keyboardShortcut("k", modifiers: [.command, .shift])
                    .help("Search pages (⌘K)")
                }
            }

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
        .onReceive(NotificationCenter.default.publisher(for: .closeTab)) { _ in
            // Save state before closing
            navigationState.saveAllWebViewStates()
            navigationState.closePrimary()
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
                    url: url ?? URL(string: "https://www.apple.com")!,
                    title: url?.host ?? "New Tab"
                )
                modelContext.insert(node)

                let webView = navigationState.getWebView(for: node)

                if shouldActivate {
                    navigationState.select(node)
                }

                return (node.nodeId, webView)
            }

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
            url: URL(string: "https://www.apple.com")!,
            title: "New Tab"
        )
        modelContext.insert(node)
        navigationState.select(node)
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
