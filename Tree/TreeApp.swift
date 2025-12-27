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
    }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            TreeNode.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            // SwiftData automatically handles lightweight migrations (adding fields with defaults)
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            // Migration failed - this likely means the store was corrupted by a failed staged migration
            // User needs to manually delete: ~/Library/Application Support/default.store
            let storeURL = URL.applicationSupportDirectory.appending(path: "default.store")
            fatalError("""
                Could not create ModelContainer: \(error)

                The database may be corrupted from a failed migration.
                To fix, delete the store file at:
                \(storeURL.path)

                Then restart the app.
                """)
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
                .keyboardShortcut("k", modifiers: [.command, .shift])
            }

            CommandMenu("Develop") {
                Button("Open Web Inspector") {
                    NotificationCenter.default.post(name: .openWebInspector, object: nil)
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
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
    static let showSearch = Notification.Name("showSearch")
    static let openWebInspector = Notification.Name("openWebInspector")
    static let toggleSidebar = Notification.Name("toggleSidebar")
}
