//
//  SearchTests.swift
//  TreeTests
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import Testing
import SwiftData
import Foundation
@testable import Tree

@Suite("Search Functionality Tests")
struct SearchTests {

    @Test("Search ranks results by weight and pin status")
    func testSearchRanking() async throws {
        let container = try ModelContainer(
            for: TreeNode.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)

        let node1 = TreeNode(url: URL(string: "https://apple.com")!, title: "Apple Developer")
        node1.weight = 5
        node1.isPinned = false

        let node2 = TreeNode(url: URL(string: "https://apple.com/swift")!, title: "Apple Swift")
        node2.weight = 2
        node2.isPinned = true

        let node3 = TreeNode(url: URL(string: "https://apple.com/xcode")!, title: "Apple Xcode")
        node3.weight = 10
        node3.isPinned = false

        context.insert(node1)
        context.insert(node2)
        context.insert(node3)
        try context.save()

        let nodes = [node1, node2, node3]
        let filtered = nodes
            .filter { $0.matches(query: "apple") }
            .sorted { $0.searchRank > $1.searchRank }

        // node2 is pinned: 2*2 + 100 = 104
        // node3 has highest weight: 10*2 + 0 = 20
        // node1: 5*2 + 0 = 10
        #expect(filtered[0].nodeId == node2.nodeId)
        #expect(filtered[1].nodeId == node3.nodeId)
        #expect(filtered[2].nodeId == node1.nodeId)
    }

    @Test("Search filters by query")
    func testSearchFiltering() async throws {
        let node1 = TreeNode(url: URL(string: "https://github.com")!, title: "GitHub")
        let node2 = TreeNode(url: URL(string: "https://gitlab.com")!, title: "GitLab")
        let node3 = TreeNode(url: URL(string: "https://bitbucket.com")!, title: "Bitbucket")

        let nodes = [node1, node2, node3]

        let gitResults = nodes.filter { $0.matches(query: "git") }
        #expect(gitResults.count == 2)
        #expect(gitResults.contains { $0.nodeId == node1.nodeId })
        #expect(gitResults.contains { $0.nodeId == node2.nodeId })

        let bucketResults = nodes.filter { $0.matches(query: "bucket") }
        #expect(bucketResults.count == 1)
        #expect(bucketResults[0].nodeId == node3.nodeId)
    }

    @Test("Empty search returns all results")
    func testEmptySearch() async throws {
        let node1 = TreeNode(url: URL(string: "https://example1.com")!, title: "Example 1")
        let node2 = TreeNode(url: URL(string: "https://example2.com")!, title: "Example 2")

        let nodes = [node1, node2]
        let results = nodes.filter { $0.matches(query: "") }

        #expect(results.count == 2)
    }

    @Test("Search is case insensitive")
    func testCaseInsensitiveSearch() async throws {
        let node = TreeNode(url: URL(string: "https://Apple.com")!, title: "APPLE Developer")

        #expect(node.matches(query: "apple") == true)
        #expect(node.matches(query: "APPLE") == true)
        #expect(node.matches(query: "Apple") == true)
        #expect(node.matches(query: "developer") == true)
    }
}
