//
//  TreeNodeMigration.swift
//  Tree
//
//  Created by Claude on 25/12/2025.
//

import Foundation
import SwiftData

// MARK: - Current Schema Version

/// Current schema - V1 includes lastUsedAt field
/// This is the baseline for all future migrations
enum TreeNodeSchemaV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [TreeNode.self]
    }
}

// MARK: - Migration Plan

enum TreeNodeMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [TreeNodeSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        // No migrations yet - V1 is the baseline
        []
    }
}

// MARK: - How to Add Future Migrations
/*
 When you need to change the schema:

 1. BEFORE changing TreeNode.swift, copy the current schema:

    enum TreeNodeSchemaV1: VersionedSchema {
        static var versionIdentifier = Schema.Version(1, 0, 0)
        static var models: [any PersistentModel.Type] { [TreeNodeV1.self] }

        @Model final class TreeNodeV1 {
            // Copy of current TreeNode fields
        }
    }

 2. Make your changes to TreeNode.swift

 3. Add new schema pointing to updated TreeNode:

    enum TreeNodeSchemaV2: VersionedSchema {
        static var versionIdentifier = Schema.Version(2, 0, 0)
        static var models: [any PersistentModel.Type] { [TreeNode.self] }
    }

 4. Add migration stage:

    static var schemas: [any VersionedSchema.Type] {
        [TreeNodeSchemaV1.self, TreeNodeSchemaV2.self]
    }

    static var stages: [MigrationStage] {
        [migrateV1toV2]
    }

    static let migrateV1toV2 = MigrationStage.lightweight(
        fromVersion: TreeNodeSchemaV1.self,
        toVersion: TreeNodeSchemaV2.self
    )

    // Or for complex migrations:
    static let migrateV1toV2 = MigrationStage.custom(
        fromVersion: TreeNodeSchemaV1.self,
        toVersion: TreeNodeSchemaV2.self,
        willMigrate: { context in },
        didMigrate: { context in
            // Transform data here
        }
    )
 */
