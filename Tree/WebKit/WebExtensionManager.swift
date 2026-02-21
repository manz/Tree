//
//  WebExtensionManager.swift
//  Tree
//

import Foundation
import WebKit

/// Callback type for creating new tabs from extensions
/// Returns the node ID and WebView for the created tab
typealias CreateTabHandler = @MainActor (URL?, Bool) -> (UUID, WKWebView)?

@MainActor
@Observable
final class WebExtensionManager: NSObject, WKWebExtensionControllerDelegate {
    static let shared = WebExtensionManager()

    /// Use a persistent configuration so extension storage is saved
    let controller: WKWebExtensionController = {
        let config = WKWebExtensionController.Configuration.default()
        config.defaultWebsiteDataStore = .default()
        return WKWebExtensionController(configuration: config)
    }()

    private(set) var isLoaded = false
    private(set) var loadError: Error?
    private var ghosteryContext: WKWebExtensionContext?

    /// The main browser window for extension tab tracking
    let browserWindow = BrowserWindow()

    /// Callback to create a new tab - must be set by the app
    var createTabHandler: CreateTabHandler?

    /// Callback to check if a node is pinned
    var isPinnedCallback: IsPinnedCallback?

    /// Callback to activate a tab by nodeId
    var activateTabCallback: ActivateTabCallback?

    private override init() {
        super.init()
    }

    /// Stable identifier for Ghostery extension - ensures storage persists across launches
    private static let ghosteryIdentifier = "net.ringum.Tree.Ghostery"

    /// Loads the Ghostery extension from the bundled resources
    func loadGhostery() async {
        guard !isLoaded else { return }

        // Set delegate before loading extension
        controller.delegate = self

        do {
            // Load from bundled resources
            guard let resourceURL = Bundle.main.url(forResource: "GhosteryExtension", withExtension: nil) else {
                throw WebExtensionError.resourcesNotFound
            }

            // Create the extension from resources
            let webExtension = try await WKWebExtension(resourceBaseURL: resourceURL)

            // Create context with stable identifier for persistent storage
            let context = WKWebExtensionContext(for: webExtension)
            context.uniqueIdentifier = Self.ghosteryIdentifier

            // Grant permissions that Ghostery needs
            let permissions: [WKWebExtension.Permission] = [
                .activeTab, .tabs, .cookies, .webNavigation,
                .webRequest, .declarativeNetRequest, .declarativeNetRequestWithHostAccess,
                .scripting, .storage, .alarms
            ]
            for permission in permissions {
                context.setPermissionStatus(.grantedExplicitly, for: permission)
            }

            // Grant host permissions for all sites
            let allURLsPattern = try WKWebExtension.MatchPattern(string: "<all_urls>")
            context.setPermissionStatus(.grantedExplicitly, for: allURLsPattern)

            // Load the extension into the controller
            try controller.load(context)

            ghosteryContext = context
            isLoaded = true

            print("[WebExtensionManager] Ghostery loaded successfully")
            print("[WebExtensionManager] Extension base URL: \(context.baseURL)")
            print("[WebExtensionManager] Extension ID: \(context.uniqueIdentifier)")
        } catch {
            loadError = error
            print("[WebExtensionManager] Failed to load Ghostery: \(error)")
        }
    }

    // MARK: - Extension Configuration

    /// Returns true if the URL is an extension page URL
    func isExtensionURL(_ url: URL?) -> Bool {
        url?.scheme == "webkit-extension"
    }

    /// Get the WebView configuration for extension pages
    func extensionWebViewConfiguration() -> WKWebViewConfiguration? {
        ghosteryContext?.webViewConfiguration
    }

    // MARK: - Tab Management

    /// Register a new tab with the extension system
    func registerTab(nodeId: UUID, webView: WKWebView) {
        let tab = BrowserTab(
            nodeId: nodeId,
            webView: webView,
            window: browserWindow,
            isPinnedCallback: isPinnedCallback,
            activateCallback: activateTabCallback
        )
        browserWindow.addTab(tab)
        controller.didOpenTab(tab)
        print("[WebExtensionManager] Registered tab: \(nodeId)")
    }

    /// Unregister a tab from the extension system
    func unregisterTab(nodeId: UUID, windowIsClosing: Bool = false) {
        guard let tab = browserWindow.getTab(nodeId: nodeId) else { return }
        controller.didCloseTab(tab, windowIsClosing: windowIsClosing)
        browserWindow.removeTab(nodeId: nodeId)
        print("[WebExtensionManager] Unregistered tab: \(nodeId)")
    }

    /// Set the active tab
    func activateTab(nodeId: UUID) {
        let previousTabId = browserWindow.activeTabId
        let previousTab = previousTabId.flatMap { browserWindow.getTab(nodeId: $0) }

        browserWindow.setActiveTab(nodeId)

        if let newTab = browserWindow.getTab(nodeId: nodeId) {
            controller.didActivateTab(newTab, previousActiveTab: previousTab)
            print("[WebExtensionManager] Activated tab: \(nodeId)")
        }
    }

    /// Unload all extensions
    func unloadAll() {
        if let context = ghosteryContext {
            try? controller.unload(context)
            ghosteryContext = nil
        }
        isLoaded = false
    }

    // MARK: - WKWebExtensionControllerDelegate

    nonisolated func webExtensionController(
        _ controller: WKWebExtensionController,
        openWindowsFor extensionContext: WKWebExtensionContext
    ) -> [any WKWebExtensionWindow] {
        MainActor.assumeIsolated {
            [browserWindow]
        }
    }

    nonisolated func webExtensionController(
        _ controller: WKWebExtensionController,
        focusedWindowFor extensionContext: WKWebExtensionContext
    ) -> (any WKWebExtensionWindow)? {
        MainActor.assumeIsolated {
            browserWindow
        }
    }

    /// URLs that should be silently ignored when the extension tries to open them
    /// Note: We allow onboarding to show once so the user can complete setup
    private static let blockedExtensionPages: [String] = [
        // Empty - allow all extension pages now that storage persists
    ]

    nonisolated func webExtensionController(
        _ controller: WKWebExtensionController,
        openNewTabUsing configuration: WKWebExtension.TabConfiguration,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (( any WKWebExtensionTab)?, (any Error)?) -> Void
    ) {
        Task { @MainActor in
            let url = configuration.url

            // Skip blocked extension pages (like onboarding)
            if let urlString = url?.absoluteString,
               Self.blockedExtensionPages.contains(where: { urlString.contains($0) }) {
                print("[WebExtensionManager] Skipping blocked extension page: \(urlString)")
                completionHandler(nil, nil)
                return
            }

            guard let handler = createTabHandler else {
                let error = NSError(
                    domain: "WebExtensionManager",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Tab creation not available"]
                )
                completionHandler(nil, error)
                return
            }

            let shouldActivate = configuration.shouldBeActive

            if let (nodeId, webView) = handler(url, shouldActivate) {
                // Create and register the tab
                let tab = BrowserTab(
                    nodeId: nodeId,
                    webView: webView,
                    window: browserWindow,
                    isPinnedCallback: self.isPinnedCallback,
                    activateCallback: self.activateTabCallback
                )
                browserWindow.addTab(tab)
                self.controller.didOpenTab(tab)

                if shouldActivate {
                    activateTab(nodeId: nodeId)
                }

                print("[WebExtensionManager] Extension created tab: \(nodeId) for URL: \(url?.absoluteString ?? "new tab")")
                completionHandler(tab, nil)
            } else {
                let error = NSError(
                    domain: "WebExtensionManager",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to create tab"]
                )
                completionHandler(nil, error)
            }
        }
    }
}

enum WebExtensionError: LocalizedError {
    case resourcesNotFound

    var errorDescription: String? {
        switch self {
        case .resourcesNotFound:
            return "Ghostery extension resources not found"
        }
    }
}
