//
//  WebViewStateManager.swift
//  Tree
//

import Foundation
import WebKit

/// Manages persistence of WKWebView browsing state (history, scroll position, etc.)
/// States are stored as files in Application Support/WebViewStates/
@MainActor
final class WebViewStateManager {
    static let shared = WebViewStateManager()

    private let statesDirectory: URL

    private init() {
        // Create states directory in Application Support
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        statesDirectory = appSupport.appendingPathComponent("WebViewStates", isDirectory: true)

        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(at: statesDirectory, withIntermediateDirectories: true)
    }

    private func stateFileURL(for nodeId: UUID) -> URL {
        statesDirectory.appendingPathComponent("\(nodeId.uuidString).state")
    }

    // MARK: - Save State

    /// Saves the current browsing state of a WebView
    func saveState(of webView: WKWebView, for nodeId: UUID) {
        guard let state = webView.interactionState else {
            print("[WebViewStateManager] No interaction state to save for \(nodeId)")
            return
        }

        do {
            // Archive the interaction state
            let data = try NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: false)
            let fileURL = stateFileURL(for: nodeId)
            try data.write(to: fileURL, options: .atomic)
            print("[WebViewStateManager] Saved state for \(nodeId) (\(data.count) bytes)")
        } catch {
            print("[WebViewStateManager] Failed to save state for \(nodeId): \(error)")
        }
    }

    /// Saves states for all active WebViews
    func saveAllStates(from webViews: [UUID: WKWebView]) {
        for (nodeId, webView) in webViews {
            saveState(of: webView, for: nodeId)
        }
        print("[WebViewStateManager] Saved \(webViews.count) WebView states")
    }

    // MARK: - Restore State

    /// Restores browsing state to a WebView if available
    /// Returns true if state was restored
    @discardableResult
    func restoreState(to webView: WKWebView, for nodeId: UUID) -> Bool {
        let fileURL = stateFileURL(for: nodeId)

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return false
        }

        do {
            let data = try Data(contentsOf: fileURL)
            guard let state = try NSKeyedUnarchiver.unarchivedObject(ofClasses: [
                NSArray.self, NSDictionary.self, NSString.self, NSNumber.self, NSData.self, NSURL.self, NSDate.self
            ], from: data) else {
                print("[WebViewStateManager] Failed to unarchive state for \(nodeId)")
                return false
            }

            webView.interactionState = state
            print("[WebViewStateManager] Restored state for \(nodeId)")
            return true
        } catch {
            print("[WebViewStateManager] Failed to restore state for \(nodeId): \(error)")
            // Delete corrupted state file
            try? FileManager.default.removeItem(at: fileURL)
            return false
        }
    }

    // MARK: - Cleanup

    /// Deletes saved state for a node
    func deleteState(for nodeId: UUID) {
        let fileURL = stateFileURL(for: nodeId)
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Cleans up orphaned state files that don't have corresponding nodes
    func cleanupOrphanedStates(validNodeIds: Set<UUID>) {
        guard let files = try? FileManager.default.contentsOfDirectory(at: statesDirectory, includingPropertiesForKeys: nil) else {
            return
        }

        for file in files where file.pathExtension == "state" {
            let uuidString = file.deletingPathExtension().lastPathComponent
            if let nodeId = UUID(uuidString: uuidString), !validNodeIds.contains(nodeId) {
                try? FileManager.default.removeItem(at: file)
                print("[WebViewStateManager] Cleaned up orphaned state: \(uuidString)")
            }
        }
    }
}
