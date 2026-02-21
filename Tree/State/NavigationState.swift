//
//  NavigationState.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import Foundation
import SwiftData
import Observation
import WebKit

@MainActor
@Observable
final class NavigationState {
    var primaryNode: TreeNode?
    var secondaryNode: TreeNode?
    var isSearchVisible: Bool = false
    var searchQuery: String = ""
    var contextualRoot: TreeNode?

    private let webViewManager: WebViewManager
    private static let lastPrimaryKey = "lastPrimaryNodeId"
    private static let lastSecondaryKey = "lastSecondaryNodeId"
    private static let contextualRootKey = "contextualRootNodeId"

    init(webViewManager: WebViewManager? = nil) {
        self.webViewManager = webViewManager ?? WebViewManager(maxActive: 2)
    }

    /// Restores the last session from UserDefaults
    func restoreLastSession(from nodes: [TreeNode]) {
        let defaults = UserDefaults.standard
        let primaryIdString = defaults.string(forKey: Self.lastPrimaryKey)
        let secondaryIdString = defaults.string(forKey: Self.lastSecondaryKey)
        let contextualRootIdString = defaults.string(forKey: Self.contextualRootKey)

        print("[NavigationState] Restoring session - saved primary: \(primaryIdString ?? "nil"), secondary: \(secondaryIdString ?? "nil"), contextualRoot: \(contextualRootIdString ?? "nil")")
        print("[NavigationState] Available nodes: \(nodes.map { $0.nodeId.uuidString })")

        if let primaryIdString,
           let primaryId = UUID(uuidString: primaryIdString),
           let node = nodes.first(where: { $0.nodeId == primaryId }) {
            primaryNode = node
            print("[NavigationState] Restored primary: \(node.title)")
        }

        if let secondaryIdString,
           let secondaryId = UUID(uuidString: secondaryIdString),
           let node = nodes.first(where: { $0.nodeId == secondaryId }) {
            secondaryNode = node
            print("[NavigationState] Restored secondary: \(node.title)")
        }

        if let contextualRootIdString,
           let contextualRootId = UUID(uuidString: contextualRootIdString),
           let node = nodes.first(where: { $0.nodeId == contextualRootId }) {
            contextualRoot = node
            print("[NavigationState] Restored contextualRoot: \(node.title)")
        }

        updateWebViewVisibility()

        // Notify extension system of active tab
        if let primary = primaryNode {
            WebExtensionManager.shared.activateTab(nodeId: primary.nodeId)
        }
    }

    private func saveLastSession() {
        let defaults = UserDefaults.standard
        defaults.set(primaryNode?.nodeId.uuidString, forKey: Self.lastPrimaryKey)
        defaults.set(secondaryNode?.nodeId.uuidString, forKey: Self.lastSecondaryKey)
        defaults.set(contextualRoot?.nodeId.uuidString, forKey: Self.contextualRootKey)
        print("[NavigationState] Saved session - primary: \(primaryNode?.nodeId.uuidString ?? "nil"), secondary: \(secondaryNode?.nodeId.uuidString ?? "nil"), contextualRoot: \(contextualRoot?.nodeId.uuidString ?? "nil")")
    }

    var visibleNodeIds: [UUID] {
        [primaryNode?.nodeId, secondaryNode?.nodeId].compactMap { $0 }
    }

    func select(_ node: TreeNode) {
        if primaryNode?.nodeId == node.nodeId {
            return  // Already primary
        }

        if secondaryNode?.nodeId == node.nodeId {
            // Selecting secondary - make it primary, close secondary
            primaryNode = secondaryNode
            secondaryNode = nil
            updateWebViewVisibility()
            saveLastSession()
            // Notify extension system of tab activation
            WebExtensionManager.shared.activateTab(nodeId: node.nodeId)
            return
        }

        // Selecting from sidebar - single view, no split
        primaryNode = node
        secondaryNode = nil

        node.incrementWeight()
        updateWebViewVisibility()
        saveLastSession()
        // Notify extension system of tab activation
        WebExtensionManager.shared.activateTab(nodeId: node.nodeId)
    }

    func selectFromBranch(_ child: TreeNode) {
        // When branching (Cmd+Click), parent shifts to secondary, child becomes primary
        // This keeps the same session tree in split view
        secondaryNode = primaryNode
        primaryNode = child

        child.incrementWeight()
        updateWebViewVisibility()
        saveLastSession()
        // Notify extension system of tab activation
        WebExtensionManager.shared.activateTab(nodeId: child.nodeId)
    }

    func closePrimary() {
        primaryNode = secondaryNode
        secondaryNode = nil
        updateWebViewVisibility()
        saveLastSession()
    }

    func closeSecondary() {
        secondaryNode = nil
        updateWebViewVisibility()
        saveLastSession()
    }

    func swap() {
        let temp = primaryNode
        primaryNode = secondaryNode
        secondaryNode = temp
        updateWebViewVisibility()
        saveLastSession()
    }

    func showSearch() {
        isSearchVisible = true
        searchQuery = ""
    }

    func hideSearch() {
        isSearchVisible = false
        searchQuery = ""
    }

    // MARK: - Focus Mode

    func focusOn(_ node: TreeNode) {
        contextualRoot = node
        saveLastSession()
    }

    func clearFocus() {
        contextualRoot = nil
        saveLastSession()
    }

    func focusOnParent() {
        contextualRoot = contextualRoot?.parent
        saveLastSession()
    }

    /// Returns breadcrumb path from true root to contextual root
    func focusBreadcrumbs() -> [TreeNode] {
        guard let root = contextualRoot else { return [] }
        var path: [TreeNode] = []
        var current: TreeNode? = root
        while let node = current {
            path.insert(node, at: 0)
            current = node.parent
        }
        return path
    }

    func getWebView(for node: TreeNode) -> WKWebView {
        webViewManager.webView(for: node.nodeId, url: node.url)
    }

    /// Saves the current browsing state of all active WebViews
    func saveAllWebViewStates() {
        webViewManager.saveAllStates()
    }

    /// Removes a node's WebView and its saved state (call when deleting a node)
    func removeWebViewAndState(for nodeId: UUID) {
        webViewManager.remove(nodeId)
    }

    private func updateWebViewVisibility() {
        webViewManager.markVisible(visibleNodeIds)
    }
}
