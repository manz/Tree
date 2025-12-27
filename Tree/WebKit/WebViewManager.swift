//
//  WebViewManager.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import Foundation
import WebKit
import Observation

@MainActor
@Observable
final class WebViewManager {
    private(set) var activeWebViews: [UUID: WKWebView] = [:]
    private var accessOrder: [UUID] = []
    private var visibleNodes: Set<UUID> = []
    private let maxActive: Int
    private let stateManager = WebViewStateManager.shared

    init(maxActive: Int = 4) {
        self.maxActive = maxActive
    }

    func webView(for nodeId: UUID, url: URL) -> WKWebView {
        if let existing = activeWebViews[nodeId] {
            updateAccessOrder(nodeId)
            return existing
        }

        evictIfNeeded()

        // Use extension's configuration for webkit-extension:// URLs
        let configuration: WKWebViewConfiguration
        if WebExtensionManager.shared.isExtensionURL(url),
           let extConfig = WebExtensionManager.shared.extensionWebViewConfiguration() {
            configuration = extConfig
            print("[WebViewManager] Using extension configuration for: \(url)")
        } else {
            configuration = createStandardConfiguration()
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.width, .height]
        webView.allowsBackForwardNavigationGestures = true
        webView.isInspectable = true
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

        // Try to restore previous state, otherwise load the URL
        if !stateManager.restoreState(to: webView, for: nodeId) {
            webView.load(URLRequest(url: url))
        }

        activeWebViews[nodeId] = webView
        accessOrder.append(nodeId)

        // Register tab with extension system
        WebExtensionManager.shared.registerTab(nodeId: nodeId, webView: webView)

        return webView
    }

    /// Creates standard WebView configuration for regular web pages
    private func createStandardConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false

        // Enable developer extras (adds "Inspect Element" to right-click menu)
        configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")

        // Enable text interaction for AutoFill support
        configuration.preferences.isTextInteractionEnabled = true

        // Enable AutoFill by setting up websiteDataStore properly
        configuration.websiteDataStore = .default()

        // Apply web extension controller (Ghostery for ad blocking)
        configuration.webExtensionController = WebExtensionManager.shared.controller

        // Add password field focus detection script for AutoFill triggering
        let autoFillScript = WKUserScript(
            source: AutoFillHelper.focusDetectionScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
        )
        configuration.userContentController.addUserScript(autoFillScript)

        return configuration
    }

    /// Creates a WebView, waiting for Ghostery extension to be ready first
    func webViewAsync(for nodeId: UUID, url: URL) async -> WKWebView {
        if let existing = activeWebViews[nodeId] {
            updateAccessOrder(nodeId)
            return existing
        }

        // Wait for Ghostery extension to be ready
        await WebExtensionManager.shared.loadGhostery()

        evictIfNeeded()

        // Use extension's configuration for webkit-extension:// URLs
        let configuration: WKWebViewConfiguration
        if WebExtensionManager.shared.isExtensionURL(url),
           let extConfig = WebExtensionManager.shared.extensionWebViewConfiguration() {
            configuration = extConfig
            print("[WebViewManager] Using extension configuration for: \(url)")
        } else {
            configuration = createStandardConfiguration()
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.width, .height]
        webView.allowsBackForwardNavigationGestures = true
        webView.isInspectable = true
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

        // Try to restore previous state, otherwise load the URL
        if !stateManager.restoreState(to: webView, for: nodeId) {
            webView.load(URLRequest(url: url))
        }

        activeWebViews[nodeId] = webView
        accessOrder.append(nodeId)

        // Register tab with extension system
        WebExtensionManager.shared.registerTab(nodeId: nodeId, webView: webView)

        return webView
    }

    /// Saves state for a specific WebView
    func saveState(for nodeId: UUID) {
        guard let webView = activeWebViews[nodeId] else { return }
        stateManager.saveState(of: webView, for: nodeId)
    }

    /// Saves state for all active WebViews
    func saveAllStates() {
        stateManager.saveAllStates(from: activeWebViews)
    }

    func deallocate(_ nodeId: UUID) {
        // Save state before removing the WebView
        if let webView = activeWebViews[nodeId] {
            stateManager.saveState(of: webView, for: nodeId)
        }

        // Unregister from extension system
        WebExtensionManager.shared.unregisterTab(nodeId: nodeId)

        activeWebViews.removeValue(forKey: nodeId)
        accessOrder.removeAll { $0 == nodeId }
        visibleNodes.remove(nodeId)
    }

    /// Permanently removes a node and its saved state
    func remove(_ nodeId: UUID) {
        // Unregister from extension system
        WebExtensionManager.shared.unregisterTab(nodeId: nodeId)

        activeWebViews.removeValue(forKey: nodeId)
        accessOrder.removeAll { $0 == nodeId }
        visibleNodes.remove(nodeId)
        stateManager.deleteState(for: nodeId)
    }

    func markVisible(_ nodeIds: [UUID]) {
        visibleNodes = Set(nodeIds)
        for nodeId in nodeIds {
            updateAccessOrder(nodeId)
        }
    }

    private func updateAccessOrder(_ nodeId: UUID) {
        accessOrder.removeAll { $0 == nodeId }
        accessOrder.append(nodeId)
    }

    private func evictIfNeeded() {
        while activeWebViews.count >= maxActive {
            // Find the least recently used that isn't visible
            if let toEvict = accessOrder.first(where: { !visibleNodes.contains($0) }) {
                deallocate(toEvict)
            } else if let toEvict = accessOrder.first {
                // If all are visible, evict the oldest anyway
                deallocate(toEvict)
            } else {
                break
            }
        }
    }
}
