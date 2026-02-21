//
//  TreeApp.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import SwiftUI
import SwiftData

@main
struct TreeApp: App {
    @State private var isExtensionReady = false

    init() {
        // Enable WebKit Developer Extras (right-click Inspect Element)
        UserDefaults.standard.set(true, forKey: "WebKitDeveloperExtras")

        // Disable macOS automatic window tabbing (we have our own tab system)
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            TreeNode.self,
        ])

        // Use explicit store location for better control
        let storeURL = URL.applicationSupportDirectory.appending(path: "Tree.store")
        let modelConfiguration = ModelConfiguration(schema: schema, url: storeURL)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            // Log error but DON'T delete data - user might be able to recover
            print("[TreeApp] ⚠️ Database error: \(error)")
            print("[TreeApp] Store location: \(storeURL.path)")
            print("[TreeApp] Starting with in-memory database to prevent data loss.")
            print("[TreeApp] Your data is still at the path above - you may be able to recover it.")

            // Fall back to in-memory so app still works
            let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: schema, configurations: [memoryConfig])
            } catch {
                fatalError("Could not create even in-memory ModelContainer: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            if isExtensionReady {
                BrowserView()
            } else {
                LoadingView()
                    .task {
                        await WebExtensionManager.shared.loadGhostery()
                        isExtensionReady = true
                    }
            }
        }
        .modelContainer(sharedModelContainer)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Tab") {
                    NotificationCenter.default.post(name: .newTab, object: nil)
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("New Window") {
                    NotificationCenter.default.post(name: .newWindow, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Divider()

                Button("Close Tab") {
                    NotificationCenter.default.post(name: .closeTab, object: nil)
                }
                .keyboardShortcut("w", modifiers: .command)

                Button("Prune Tab") {
                    NotificationCenter.default.post(name: .pruneTab, object: nil)
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])
            }

            CommandGroup(after: .sidebar) {
                Button("Toggle Sidebar") {
                    NotificationCenter.default.post(name: .toggleSidebar, object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .control])

                Divider()

                Button("Open Location...") {
                    NotificationCenter.default.post(name: .showSearch, object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            }

            CommandGroup(after: .toolbar) {
                Button("Reload Page") {
                    NotificationCenter.default.post(name: .reloadPage, object: nil)
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                Button("Go to Parent") {
                    NotificationCenter.default.post(name: .goToParent, object: nil)
                }
                .keyboardShortcut(.upArrow, modifiers: [.command, .shift])

                Button("Go to First Child") {
                    NotificationCenter.default.post(name: .goToChild, object: nil)
                }
                .keyboardShortcut(.downArrow, modifiers: [.command, .shift])

                Button("Go to Previous Sibling") {
                    NotificationCenter.default.post(name: .goToPreviousSibling, object: nil)
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .shift])

                Button("Go to Next Sibling") {
                    NotificationCenter.default.post(name: .goToNextSibling, object: nil)
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .shift])

                Divider()

                Button("Focus on Selection") {
                    NotificationCenter.default.post(name: .focusHere, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button("Exit Focus Mode") {
                    NotificationCenter.default.post(name: .unfocus, object: nil)
                }
                .keyboardShortcut(.escape, modifiers: .command)
            }

        }

        // Password Manager window
        Window("Password Manager", id: "password-manager") {
            PasswordManagerView()
        }
        .keyboardShortcut(",", modifiers: [.command, .shift])
        .defaultSize(width: 500, height: 600)
    }
}

struct LoadingView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Loading Ghostery...")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }
}

extension Notification.Name {
    static let newTab = Notification.Name("newTab")
    static let newWindow = Notification.Name("newWindow")
    static let closeTab = Notification.Name("closeTab")
    static let pruneTab = Notification.Name("pruneTab")
    static let reloadPage = Notification.Name("reloadPage")
    static let showSearch = Notification.Name("showSearch")
    static let toggleSidebar = Notification.Name("toggleSidebar")
    static let goToParent = Notification.Name("goToParent")
    static let goToChild = Notification.Name("goToChild")
    static let goToPreviousSibling = Notification.Name("goToPreviousSibling")
    static let goToNextSibling = Notification.Name("goToNextSibling")
    static let focusHere = Notification.Name("focusHere")
    static let unfocus = Notification.Name("unfocus")
}
