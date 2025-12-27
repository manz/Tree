//
//  BrowserWindow.swift
//  Tree
//
//  Wrapper that provides window context to WKWebExtension
//

import Foundation
import WebKit
import AppKit

@MainActor
final class BrowserWindow: NSObject, WKWebExtensionWindow {
    private var tabs: [BrowserTab] = []
    var activeTabId: UUID?

    override init() {
        super.init()
    }

    // MARK: - Tab Management (internal)

    func addTab(_ tab: BrowserTab) {
        if !tabs.contains(where: { $0.nodeId == tab.nodeId }) {
            tabs.append(tab)
        }
    }

    func removeTab(nodeId: UUID) {
        tabs.removeAll { $0.nodeId == nodeId }
    }

    func getTab(nodeId: UUID) -> BrowserTab? {
        tabs.first { $0.nodeId == nodeId }
    }

    func setActiveTab(_ nodeId: UUID?) {
        activeTabId = nodeId
    }

    // MARK: - WKWebExtensionWindow Protocol

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] {
        tabs
    }

    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? {
        guard let activeId = activeTabId else { return tabs.first }
        return tabs.first { $0.nodeId == activeId }
    }

    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType {
        .normal
    }

    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState {
        guard let window = NSApplication.shared.mainWindow else { return .normal }

        if window.styleMask.contains(.fullScreen) {
            return .fullscreen
        } else if window.isMiniaturized {
            return .minimized
        } else if window.isZoomed {
            return .maximized
        }
        return .normal
    }

    func frame(for context: WKWebExtensionContext) -> CGRect {
        NSApplication.shared.mainWindow?.frame ?? .zero
    }

    func screenFrame(for context: WKWebExtensionContext) -> CGRect {
        NSApplication.shared.mainWindow?.screen?.frame ?? NSScreen.main?.frame ?? .zero
    }

    func isPrivate(for context: WKWebExtensionContext) -> Bool {
        false // We don't support private browsing yet
    }

    func focus(for context: WKWebExtensionContext) async throws {
        NSApplication.shared.mainWindow?.makeKeyAndOrderFront(nil)
    }

    func close(for context: WKWebExtensionContext) async throws {
        NSApplication.shared.mainWindow?.close()
    }
}
