//
//  SidebarView.swift
//  Tree
//
//  Created by Emmanuel Peralta on 24/12/2025.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SidebarView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<TreeNode> { $0.parent == nil })
    private var sessionRoots: [TreeNode]

    @Bindable var navigationState: NavigationState

    /// Sorted nodes: pinned first, then by lastUsedAt (most recent first)
    private var sortedNodes: [TreeNode] {
        sessionRoots.sorted { a, b in
            // Pinned items always come first
            if a.isPinned != b.isPinned {
                return a.isPinned
            }
            // Then sort by lastUsedAt (most recent first)
            return a.lastUsedAt > b.lastUsedAt
        }
    }

    var body: some View {
        List(selection: Binding(
            get: { navigationState.primaryNode?.nodeId },
            set: { id in
                if let id, let node = findNode(by: id) {
                    navigationState.select(node)
                }
            }
        )) {
            ForEach(sortedNodes, id: \.nodeId) { rootNode in
                TreeNodeRow(
                    node: rootNode,
                    findNodeById: findNode,
                    navigationState: navigationState,
                    onDelete: { deleteNode($0) },
                    onReparent: { child, newParent in reparentNode(child, to: newParent) }
                )
            }
            .onDelete(perform: deleteRootNodes)
        }
        .listStyle(.sidebar)
        .frame(minWidth: 220)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: createNewSession) {
                    Label("New Session", systemImage: "plus")
                }
                .help("New Session")
            }
        }
        .contextMenu {
            Button("New Session", action: createNewSession)
        }
    }

    private func createNewSession() {
        let node = TreeNode(
            url: URL(string: "https://www.apple.com")!,
            title: "New Tab"
        )
        modelContext.insert(node)
        navigationState.select(node)
    }

    private func deleteRootNodes(at offsets: IndexSet) {
        for index in offsets {
            let node = sortedNodes[index]
            // Clean up WebView state before deleting
            deleteNodeStatesRecursively(node)
            modelContext.delete(node)
        }
    }

    private func deleteNode(_ node: TreeNode) {
        if navigationState.primaryNode?.nodeId == node.nodeId {
            navigationState.closePrimary()
        }
        if navigationState.secondaryNode?.nodeId == node.nodeId {
            navigationState.closeSecondary()
        }
        // Clean up WebView state for this node and all children
        deleteNodeStatesRecursively(node)
        modelContext.delete(node)
    }

    private func reparentNode(_ child: TreeNode, to newParent: TreeNode?) {
        // Remove from old parent
        if let oldParent = child.parent {
            oldParent.children.removeAll { $0.nodeId == child.nodeId }
        }

        // Add to new parent
        child.parent = newParent
        if let newParent = newParent {
            newParent.children.append(child)
        }
    }

    private func deleteNodeStatesRecursively(_ node: TreeNode) {
        navigationState.removeWebViewAndState(for: node.nodeId)
        for child in node.children {
            deleteNodeStatesRecursively(child)
        }
    }

    private func findNode(by id: UUID) -> TreeNode? {
        for root in sessionRoots {
            if let found = searchNode(id: id, in: root) {
                return found
            }
        }
        return nil
    }

    private func searchNode(id: UUID, in node: TreeNode) -> TreeNode? {
        if node.nodeId == id { return node }
        for child in node.children {
            if let found = searchNode(id: id, in: child) { return found }
        }
        return nil
    }
}

struct TreeNodeRow: View {
    @Environment(\.modelContext) private var modelContext
    let node: TreeNode
    let findNodeById: (UUID) -> TreeNode?
    @Bindable var navigationState: NavigationState
    let onDelete: (TreeNode) -> Void
    let onReparent: (TreeNode, TreeNode?) -> Void  // child, newParent (nil = root)

    @State private var isExpanded: Bool = true
    @State private var isTargeted: Bool = false

    var body: some View {
        if node.children.isEmpty {
            // No children - just show the label without disclosure
            nodeContent
                .onDrag {
                    NSItemProvider(object: node.nodeId.uuidString as NSString)
                }
                .onDrop(of: [.plainText], isTargeted: $isTargeted) { providers in
                    handleDrop(providers: providers)
                }
        } else {
            // Has children - show expandable disclosure group
            DisclosureGroup(isExpanded: $isExpanded) {
                ForEach(node.children, id: \.nodeId) { child in
                    TreeNodeRow(
                        node: child,
                        findNodeById: findNodeById,
                        navigationState: navigationState,
                        onDelete: onDelete,
                        onReparent: onReparent
                    )
                }
            } label: {
                nodeContent
                    .onDrag {
                        NSItemProvider(object: node.nodeId.uuidString as NSString)
                    }
                    .onDrop(of: [.plainText], isTargeted: $isTargeted) { providers in
                        handleDrop(providers: providers)
                    }
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first,
              provider.canLoadObject(ofClass: NSString.self) else {
            return false
        }

        let targetNodeId = node.nodeId
        _ = provider.loadObject(ofClass: NSString.self) { item, _ in
            guard let droppedIdString = item as? String,
                  let droppedId = UUID(uuidString: droppedIdString) else {
                return
            }

            // Don't drop on itself
            if droppedId == targetNodeId { return }

            // Don't drop parent onto its own child (would create cycle)
            if isDescendant(of: droppedId) { return }

            // Capture node reference before async to avoid threading issues
            let targetNode = node
            DispatchQueue.main.async { [findNodeById, onReparent] in
                if let draggedNode = findNodeById(droppedId) {
                    onReparent(draggedNode, targetNode)
                }
            }
        }
        return true
    }

    private func isDescendant(of ancestorId: UUID) -> Bool {
        var current: TreeNode? = node.parent
        while let parent = current {
            if parent.nodeId == ancestorId { return true }
            current = parent.parent
        }
        return false
    }


    @ViewBuilder
    private var nodeContent: some View {
        NodeLabel(node: node, navigationState: navigationState)
            .background(isTargeted ? Color.accentColor.opacity(0.2) : Color.clear)
            .cornerRadius(4)
            .contextMenu {
                Button("Open in Primary") {
                    navigationState.select(node)
                }

                if navigationState.primaryNode != nil {
                    Button("Open in Secondary") {
                        navigationState.secondaryNode = node
                    }
                }

                Divider()

                Button(node.isPinned ? "Unpin" : "Pin") {
                    node.isPinned.toggle()
                }

                Divider()

                Button("Delete", role: .destructive) {
                    onDelete(node)
                }
            }
    }
}

struct NodeLabel: View {
    let node: TreeNode
    @Bindable var navigationState: NavigationState

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if let faviconData = node.faviconData,
               let nsImage = NSImage(data: faviconData) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                Image(systemName: "globe")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }

            HStack(spacing: 4) {
                if node.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(.orange)
                }

                Text(node.title)
                    .lineLimit(1)
                    .font(.system(size: 13))
            }

            Spacer()

            if !node.children.isEmpty {
                Text("\(node.children.count)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.15))
                    .clipShape(Capsule())
            }
        }
        .frame(minHeight: 24)
        .contentShape(Rectangle())
        .onTapGesture {
            navigationState.select(node)
        }
    }
}

#Preview {
    SidebarView(navigationState: NavigationState())
        .modelContainer(for: TreeNode.self, inMemory: true)
}
