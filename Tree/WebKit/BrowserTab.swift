//
//  BrowserTab.swift
//  Tree
//
//  Wrapper that bridges TreeNode + WKWebView to WKWebExtensionTab protocol
//

import Foundation
import WebKit

@MainActor
final class BrowserTab: NSObject, WKWebExtensionTab {
    let nodeId: UUID
    private weak var webView: WKWebView?
    private weak var parentWindow: BrowserWindow?

    init(nodeId: UUID, webView: WKWebView, window: BrowserWindow?) {
        self.nodeId = nodeId
        self.webView = webView
        self.parentWindow = window
        super.init()
    }

    // MARK: - WKWebExtensionTab Required Methods

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        parentWindow
    }

    func webView(for context: WKWebExtensionContext) -> WKWebView? {
        webView
    }

    func url(for context: WKWebExtensionContext) -> URL? {
        webView?.url
    }

    func title(for context: WKWebExtensionContext) -> String? {
        webView?.title
    }

    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool {
        !(webView?.isLoading ?? true)
    }

    // MARK: - Tab State

    func isPinned(for context: WKWebExtensionContext) -> Bool {
        false // We don't support pinned tabs yet
    }

    func isMuted(for context: WKWebExtensionContext) -> Bool {
        false
    }

    func isPlayingAudio(for context: WKWebExtensionContext) -> Bool {
        false
    }

    func size(for context: WKWebExtensionContext) -> CGSize {
        webView?.bounds.size ?? .zero
    }

    func zoomFactor(for context: WKWebExtensionContext) -> Double {
        Double(webView?.pageZoom ?? 1.0)
    }

    // MARK: - Navigation

    func reload(fromOrigin: Bool, for context: WKWebExtensionContext) async throws {
        if fromOrigin {
            webView?.reloadFromOrigin()
        } else {
            webView?.reload()
        }
    }

    func goBack(for context: WKWebExtensionContext) async throws {
        webView?.goBack()
    }

    func goForward(for context: WKWebExtensionContext) async throws {
        webView?.goForward()
    }

    // MARK: - Tab Management

    func activate(for context: WKWebExtensionContext) async throws {
        // Tab activation is handled by NavigationState
        // We'd need to post a notification or callback to make this work
    }

    func isSelected(for context: WKWebExtensionContext) -> Bool {
        // Check if this is the active tab
        parentWindow?.activeTabId == nodeId
    }

    // MARK: - Permissions

    func shouldGrantPermissionsOnUserGesture(for context: WKWebExtensionContext) -> Bool {
        true
    }
}
