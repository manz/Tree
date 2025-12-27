//
//  WebViewManagerTests.swift
//  TreeTests
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import Testing
import WebKit
import Foundation
@testable import Tree

@Suite("WebViewManager Tests")
struct WebViewManagerTests {

    @Test("WebViewManager creates WebView for node")
    @MainActor
    func testWebViewCreation() async throws {
        let manager = WebViewManager()
        let nodeId = UUID()
        let url = URL(string: "https://example.com")!

        let webView = manager.webView(for: nodeId, url: url)

        #expect(webView != nil)
        #expect(manager.activeWebViews.keys.contains(nodeId))
    }

    @Test("WebViewManager reuses existing WebView")
    @MainActor
    func testWebViewReuse() async throws {
        let manager = WebViewManager()
        let nodeId = UUID()
        let url = URL(string: "https://example.com")!

        let webView1 = manager.webView(for: nodeId, url: url)
        let webView2 = manager.webView(for: nodeId, url: url)

        #expect(webView1 === webView2)
    }

    @Test("WebViewManager limits active WebViews to maxActive")
    @MainActor
    func testMaxActiveLimit() async throws {
        let manager = WebViewManager(maxActive: 2)

        let id1 = UUID()
        let id2 = UUID()
        let id3 = UUID()
        let url = URL(string: "https://example.com")!

        _ = manager.webView(for: id1, url: url)
        _ = manager.webView(for: id2, url: url)

        #expect(manager.activeWebViews.count == 2)

        // Accessing third should evict the least recently used
        _ = manager.webView(for: id3, url: url)

        #expect(manager.activeWebViews.count == 2)
        #expect(manager.activeWebViews.keys.contains(id3))
    }

    @Test("WebViewManager deallocates WebView")
    @MainActor
    func testWebViewDeallocation() async throws {
        let manager = WebViewManager()
        let nodeId = UUID()
        let url = URL(string: "https://example.com")!

        _ = manager.webView(for: nodeId, url: url)
        #expect(manager.activeWebViews.keys.contains(nodeId))

        manager.deallocate(nodeId)
        #expect(!manager.activeWebViews.keys.contains(nodeId))
    }

    @Test("WebViewManager protects visible nodes from eviction")
    @MainActor
    func testVisibilityMarking() async throws {
        let manager = WebViewManager(maxActive: 2)
        let id1 = UUID()
        let id2 = UUID()
        let id3 = UUID()
        let url = URL(string: "https://example.com")!

        // Create first two webviews
        _ = manager.webView(for: id1, url: url)
        _ = manager.webView(for: id2, url: url)

        #expect(manager.activeWebViews.count == 2)

        // Mark id1 as visible to protect it from eviction
        manager.markVisible([id1])

        // Create third webview - should evict id2, not id1
        _ = manager.webView(for: id3, url: url)

        #expect(manager.activeWebViews.count == 2)
        #expect(manager.activeWebViews.keys.contains(id1))
        #expect(manager.activeWebViews.keys.contains(id3))
        #expect(!manager.activeWebViews.keys.contains(id2))
    }
}
