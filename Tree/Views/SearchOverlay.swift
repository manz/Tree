//
//  SearchOverlay.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import SwiftUI
import SwiftData

struct SearchOverlay: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var allNodes: [TreeNode]
    @Bindable var navigationState: NavigationState

    @State private var selectedIndex: Int = 0
    @State private var filteredResults: [TreeNode] = []
    @FocusState private var isSearchFieldFocused: Bool

    private func updateFilteredResults() {
        let query = navigationState.searchQuery
        if query.isEmpty {
            filteredResults = allNodes.sorted { $0.searchRank > $1.searchRank }
        } else {
            filteredResults = allNodes
                .filter { $0.matches(query: query) }
                .sorted { $0.searchRank > $1.searchRank }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search field
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField("Search pages...", text: $navigationState.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18))
                    .focused($isSearchFieldFocused)
                    .onSubmit {
                        selectCurrentItem()
                    }

                if !navigationState.searchQuery.isEmpty {
                    Button(action: { navigationState.searchQuery = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                Text("⌘⇧P")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider()
                .opacity(0.5)

            // Results
            if filteredResults.isEmpty && !navigationState.searchQuery.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.blue)

                    VStack(spacing: 4) {
                        Text("No results found")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Text("Press Return to open as new session")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }

                    // Preview what will open
                    HStack(spacing: 8) {
                        Image(systemName: looksLikeURL(navigationState.searchQuery) ? "globe" : "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)

                        Text(urlForQuery(navigationState.searchQuery).host ?? navigationState.searchQuery)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else if filteredResults.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.tertiary)

                    Text("Type to search or enter URL")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(filteredResults.enumerated()), id: \.offset) { index, node in
                                SearchResultRow(
                                    node: node,
                                    isSelected: index == selectedIndex
                                )
                                .id(index)
                                .onTapGesture {
                                    navigationState.select(node)
                                    navigationState.hideSearch()
                                }
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 8)
                    }
                    .frame(maxHeight: DesignTokens.Dimensions.searchOverlayMaxHeight)
                    .onChange(of: selectedIndex) { _, newValue in
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(newValue, anchor: .center)
                        }
                    }
                }
            }

            // Footer with keyboard hints
            if !filteredResults.isEmpty {
                Divider()
                    .opacity(0.5)

                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        KeyboardHint(symbol: "arrow.up")
                        KeyboardHint(symbol: "arrow.down")
                        Text("Navigate")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }

                    HStack(spacing: 4) {
                        KeyboardHint(symbol: "return")
                        Text("Open")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }

                    HStack(spacing: 4) {
                        KeyboardHint(text: "esc")
                        Text("Close")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()

                    Text("\(filteredResults.count) results")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .frame(width: DesignTokens.Dimensions.searchOverlayWidth)
        .background(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.25), radius: 30, y: 10)
        .onAppear {
            isSearchFieldFocused = true
            selectedIndex = 0
            updateFilteredResults()
        }
        .onChange(of: navigationState.searchQuery) { _, _ in
            selectedIndex = 0
            updateFilteredResults()
        }
        .onChange(of: allNodes) { _, _ in
            // Re-filter when underlying data changes
            updateFilteredResults()
        }
        .onKeyPress(.upArrow) {
            if selectedIndex > 0 {
                selectedIndex -= 1
            }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if selectedIndex < filteredResults.count - 1 {
                selectedIndex += 1
            }
            return .handled
        }
        .onKeyPress(.escape) {
            navigationState.hideSearch()
            return .handled
        }
    }

    private func selectCurrentItem() {
        if filteredResults.isEmpty {
            // No results - create new session from query
            openNewSession()
        } else if selectedIndex < filteredResults.count {
            let node = filteredResults[selectedIndex]
            navigationState.select(node)
            navigationState.hideSearch()
        }
    }

    private func openNewSession() {
        let query = navigationState.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        let url = urlForQuery(query)
        let node = TreeNode(url: url, title: looksLikeURL(query) ? url.host ?? "New Tab" : "Search: \(query)")

        if let parent = navigationState.contextualRoot {
            node.sortOrder = parent.children.count
            parent.addChild(node)
        }

        modelContext.insert(node)
        navigationState.select(node)
        navigationState.hideSearch()
    }

    private func looksLikeURL(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // Has scheme
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return true
        }
        // Looks like domain (contains dot, no spaces)
        if trimmed.contains(".") && !trimmed.contains(" ") {
            return true
        }
        return false
    }

    private func urlForQuery(_ query: String) -> URL {
        var urlString = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if looksLikeURL(urlString) {
            // Add https:// if no scheme
            if !urlString.contains("://") {
                urlString = "https://\(urlString)"
            }
            if let url = URL(string: urlString) {
                return url
            }
        }

        // Treat as search query
        return AppConstants.searchURL(for: urlString)
    }
}

struct SearchResultRow: View {
    let node: TreeNode
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            // Favicon
            if let faviconData = node.faviconData,
               let nsImage = NSImage(data: faviconData) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            } else {
                Image(systemName: "globe")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }

            // Title and URL
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if node.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                    }

                    Text(node.title)
                        .font(.system(size: 14))
                        .lineLimit(1)
                }

                Text(node.url.absoluteString)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            // Weight indicator
            if node.weight > 1 {
                Text("\(node.weight)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(Capsule())
            }

            // Tree indicator
            if !node.children.isEmpty {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
    }
}

struct KeyboardHint: View {
    var symbol: String?
    var text: String?

    var body: some View {
        Group {
            if let symbol {
                Image(systemName: symbol)
            } else if let text {
                Text(text)
            }
        }
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(minWidth: 20, minHeight: 18)
        .padding(.horizontal, 4)
        .background(Color.secondary.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

#Preview {
    ZStack {
        Color.black.opacity(0.3)
        SearchOverlay(navigationState: NavigationState())
    }
    .modelContainer(for: TreeNode.self, inMemory: true)
}
