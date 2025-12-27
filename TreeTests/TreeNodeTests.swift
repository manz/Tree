//
//  TreeNodeTests.swift
//  TreeTests
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import Testing
import SwiftData
import Foundation
@testable import Tree

@Suite("TreeNode Model Tests")
struct TreeNodeTests {

    @Test("TreeNode initializes with correct default values")
    func testInitialization() async throws {
        let url = URL(string: "https://example.com")!
        let node = TreeNode(url: url, title: "Example")

        #expect(node.url == url)
        #expect(node.title == "Example")
        #expect(node.faviconData == nil)
        #expect(node.weight == 1)
        #expect(node.isPinned == false)
        #expect(node.parent == nil)
        #expect(node.children.isEmpty)
    }

    @Test("TreeNode can have parent-child relationships")
    func testParentChildRelationship() async throws {
        let container = try ModelContainer(
            for: TreeNode.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)

        let parentURL = URL(string: "https://parent.com")!
        let childURL = URL(string: "https://child.com")!

        let parent = TreeNode(url: parentURL, title: "Parent")
        let child = TreeNode(url: childURL, title: "Child")

        context.insert(parent)
        context.insert(child)

        child.parent = parent
        parent.children.append(child)

        try context.save()

        #expect(child.parent?.nodeId == parent.nodeId)
        #expect(parent.children.count == 1)
        #expect(parent.children.first?.nodeId == child.nodeId)
    }

    @Test("TreeNode cascade deletes children when parent is deleted")
    func testCascadeDelete() async throws {
        let container = try ModelContainer(
            for: TreeNode.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)

        let parent = TreeNode(url: URL(string: "https://parent.com")!, title: "Parent")
        let child1 = TreeNode(url: URL(string: "https://child1.com")!, title: "Child 1")
        let child2 = TreeNode(url: URL(string: "https://child2.com")!, title: "Child 2")
        let grandchild = TreeNode(url: URL(string: "https://grandchild.com")!, title: "Grandchild")

        context.insert(parent)
        context.insert(child1)
        context.insert(child2)
        context.insert(grandchild)

        child1.parent = parent
        child2.parent = parent
        grandchild.parent = child1

        parent.children = [child1, child2]
        child1.children = [grandchild]

        try context.save()

        // Count all nodes before delete
        let beforeDescriptor = FetchDescriptor<TreeNode>()
        let beforeCount = try context.fetchCount(beforeDescriptor)
        #expect(beforeCount == 4)

        // Delete parent - should cascade to all children
        context.delete(parent)
        try context.save()

        // All nodes should be deleted due to cascade
        let afterCount = try context.fetchCount(beforeDescriptor)
        #expect(afterCount == 0)
    }

    @Test("TreeNode weight affects search ranking")
    func testSearchRanking() async throws {
        let node1 = TreeNode(url: URL(string: "https://example1.com")!, title: "Test 1")
        node1.weight = 5
        node1.isPinned = false

        let node2 = TreeNode(url: URL(string: "https://example2.com")!, title: "Test 2")
        node2.weight = 2
        node2.isPinned = true

        // Ranking formula: (weight * 2) + (isPinned ? 100 : 0)
        let rank1 = node1.searchRank
        let rank2 = node2.searchRank

        #expect(rank1 == 10) // 5 * 2 + 0
        #expect(rank2 == 104) // 2 * 2 + 100
        #expect(rank2 > rank1) // Pinned items should rank higher
    }

    @Test("TreeNode root nodes have no parent")
    func testRootNodes() async throws {
        let container = try ModelContainer(
            for: TreeNode.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)

        let root1 = TreeNode(url: URL(string: "https://root1.com")!, title: "Root 1")
        let root2 = TreeNode(url: URL(string: "https://root2.com")!, title: "Root 2")
        let child = TreeNode(url: URL(string: "https://child.com")!, title: "Child")

        context.insert(root1)
        context.insert(root2)
        context.insert(child)

        child.parent = root1
        root1.children.append(child)

        try context.save()

        #expect(root1.isRoot == true)
        #expect(root2.isRoot == true)
        #expect(child.isRoot == false)
    }

    @Test("TreeNode can increment weight for visit tracking")
    func testWeightIncrement() async throws {
        let node = TreeNode(url: URL(string: "https://example.com")!, title: "Test")

        #expect(node.weight == 1)

        node.incrementWeight()
        #expect(node.weight == 2)

        node.incrementWeight()
        node.incrementWeight()
        #expect(node.weight == 4)
    }

    @Test("TreeNode fuzzy matches title and URL")
    func testFuzzyMatching() async throws {
        let node = TreeNode(
            url: URL(string: "https://developer.apple.com/swift")!,
            title: "Swift Programming Language"
        )

        #expect(node.matches(query: "swift") == true)
        #expect(node.matches(query: "programming") == true)
        #expect(node.matches(query: "apple") == true)
        #expect(node.matches(query: "developer") == true)
        #expect(node.matches(query: "python") == false)
        #expect(node.matches(query: "") == true) // Empty query matches all
    }

    @Test("TreeNode session grouping via root")
    func testSessionGrouping() async throws {
        let container = try ModelContainer(
            for: TreeNode.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)

        // Create a tree: root -> child -> grandchild
        let root = TreeNode(url: URL(string: "https://session.com")!, title: "Session Root")
        let child = TreeNode(url: URL(string: "https://child.com")!, title: "Child")
        let grandchild = TreeNode(url: URL(string: "https://grandchild.com")!, title: "Grandchild")

        context.insert(root)
        context.insert(child)
        context.insert(grandchild)

        child.parent = root
        grandchild.parent = child
        root.children.append(child)
        child.children.append(grandchild)

        try context.save()

        // All nodes in the tree should belong to the same session (root)
        #expect(root.sessionRoot.nodeId == root.nodeId)
        #expect(child.sessionRoot.nodeId == root.nodeId)
        #expect(grandchild.sessionRoot.nodeId == root.nodeId)
    }
}
