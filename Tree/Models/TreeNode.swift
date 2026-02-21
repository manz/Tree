//
//  TreeNode.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import Foundation
import SwiftData

@Model
final class TreeNode {
    #Unique<TreeNode>([\.nodeId])

    var nodeId: UUID
    var url: URL
    var title: String
    var faviconData: Data?
    var timestamp: Date
    var lastUsedAt: Date = Date()
    var weight: Int
    var isPinned: Bool
    var sortOrder: Int = 0

    @Relationship(inverse: \TreeNode.children)
    var parent: TreeNode?

    @Relationship(deleteRule: .cascade)
    var children: [TreeNode]

    init(
        url: URL,
        title: String,
        faviconData: Data? = nil,
        timestamp: Date = Date(),
        weight: Int = 1,
        isPinned: Bool = false,
        sortOrder: Int = 0
    ) {
        self.nodeId = UUID()
        self.url = url
        self.title = title
        self.faviconData = faviconData
        self.timestamp = timestamp
        self.lastUsedAt = timestamp
        self.weight = weight
        self.isPinned = isPinned
        self.sortOrder = sortOrder
        self.parent = nil
        self.children = []
    }

    /// True if this is a session root (no parent)
    var isSessionRoot: Bool {
        parent == nil
    }

    /// Walks up to find the session root
    var sessionRoot: TreeNode {
        var current = self
        while let p = current.parent {
            current = p
        }
        return current
    }

    var searchRank: Int {
        (weight * 2) + (isPinned ? 100 : 0)
    }

    func incrementWeight() {
        weight += 1
        lastUsedAt = Date()
        // Also update the session root's lastUsedAt for sidebar sorting
        if let root = parent {
            var current = root
            while let p = current.parent {
                current = p
            }
            current.lastUsedAt = Date()
        }
    }

    func matches(query: String) -> Bool {
        guard !query.isEmpty else { return true }
        let lowercasedQuery = query.lowercased()
        return title.lowercased().contains(lowercasedQuery) ||
               url.absoluteString.lowercased().contains(lowercasedQuery)
    }

    func addChild(_ child: TreeNode) {
        child.parent = self
        children.append(child)
    }
}
