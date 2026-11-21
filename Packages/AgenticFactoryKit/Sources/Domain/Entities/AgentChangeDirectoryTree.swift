// ABOUTME: Domain/Entities/AgentChangeDirectoryTree.swift
// ROLE: Группировка изменённых файлов по директориям и иерархическое компактное префиксное дерево папок.
// BOUNDARIES: Запрещены рендеринг UI-компонентов и алгоритмы вычисления файлового диффа.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Группа изменённых файлов, объединённых общей папкой рабочей области.
package struct AgentChangeDirectoryGroup: Identifiable, Sendable, Equatable, Hashable, Codable {
    package var id: String {
        directoryPath
    }

    package let directoryPath: String
    package let files: [AgentChangedFileItem]

    /// Отображаемый заголовок папки в инспекторе.
    package var displayTitle: String {
        guard directoryPath == InspectorFileSyntaxTokens.rootDirectoryFallback else {
            return directoryPath
        }
        return Self.resolveRootDirectoryDisplayTitle(from: files)
    }

    /// Извлекает имя корневой папки из путей файлов либо возвращает точку.
    package static func resolveRootDirectoryDisplayTitle(from files: [AgentChangedFileItem]) -> String {
        if let rootPath = files.lazy.compactMap(\.workspaceRootPath).first(where: { !$0.isEmpty }) {
            let folderName = (rootPath as NSString).lastPathComponent
            if !folderName.isEmpty,
               folderName != String(InspectorFileSyntaxTokens.pathSeparatorCharacter),
               folderName != InspectorFileSyntaxTokens.rootDirectoryFallback {
                return folderName
            }
        }
        return InspectorFileSyntaxTokens.rootDirectoryFallback
    }

    package var totalAddedLines: Int {
        files.reduce(0) { $0 + $1.addedLines }
    }

    package var totalDeletedLines: Int {
        files.reduce(0) { $0 + $1.deletedLines }
    }

    package init(
        directoryPath: String,
        files: [AgentChangedFileItem]
    ) {
        self.directoryPath = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        self.files = files
    }
}

/// Иерархический узел компактного префиксного дерева папок с изменёнными файлами.
package struct AgentChangeDirectoryTreeNode: Identifiable, Sendable, Equatable, Hashable, Codable {
    package var id: String {
        directoryPath
    }

    package let directoryPath: String
    package let displayTitle: String
    package let children: [AgentChangeDirectoryTreeNode]
    package let files: [AgentChangedFileItem]

    package var totalAddedLines: Int {
        files.reduce(0) { $0 + $1.addedLines } + children.reduce(0) { $0 + $1.totalAddedLines }
    }

    package var totalDeletedLines: Int {
        files.reduce(0) { $0 + $1.deletedLines } + children.reduce(0) { $0 + $1.totalDeletedLines }
    }

    package var totalFileCount: Int {
        files.count + children.reduce(0) { $0 + $1.totalFileCount }
    }

    package init(
        directoryPath: String,
        displayTitle: String,
        children: [AgentChangeDirectoryTreeNode] = [],
        files: [AgentChangedFileItem] = []
    ) {
        self.directoryPath = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        self.displayTitle = displayTitle
        self.children = children
        self.files = files
    }

    /// Строит компактное префиксное дерево директорий, схлопывая промежуточные одиночные папки.
    package static func buildTree(from files: [AgentChangedFileItem]) -> [AgentChangeDirectoryTreeNode] {
        guard !files.isEmpty else {
            return []
        }

        let separator = String(InspectorFileSyntaxTokens.pathSeparatorCharacter)
        let trieRoot = TrieDirectoryNode(segment: "", fullDirectoryPath: "")
        var rootFiles: [AgentChangedFileItem] = []

        for file in files {
            guard file.directoryPath != InspectorFileSyntaxTokens.rootDirectoryFallback else {
                rootFiles.append(file)
                continue
            }

            let segments = file.directoryPath
                .split(separator: InspectorFileSyntaxTokens.pathSeparatorCharacter, omittingEmptySubsequences: true)
                .map(String.init)
            guard !segments.isEmpty else {
                rootFiles.append(file)
                continue
            }

            var current = trieRoot
            var accumulatedPath = ""
            for segment in segments {
                accumulatedPath = accumulatedPath.isEmpty ? segment : "\(accumulatedPath)\(separator)\(segment)"
                current = current.child(for: segment, fullDirectoryPath: accumulatedPath)
            }
            current.directFiles.append(file)
        }

        let sortedTopKeys = trieRoot.childrenBySegment.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        let topLevelSubtrees = sortedTopKeys.compactMap { key in
            trieRoot.childrenBySegment[key].map(buildCompactedNode(from:))
        }

        guard !rootFiles.isEmpty else {
            return topLevelSubtrees
        }

        let sortedRootFiles = sortFilesInDirectory(rootFiles)
        let rootDisplayTitle = AgentChangeDirectoryGroup.resolveRootDirectoryDisplayTitle(from: files)
        return [
            AgentChangeDirectoryTreeNode(
                directoryPath: InspectorFileSyntaxTokens.rootDirectoryFallback,
                displayTitle: rootDisplayTitle,
                children: topLevelSubtrees,
                files: sortedRootFiles
            )
        ]
    }

    private static func buildCompactedNode(from startNode: TrieDirectoryNode) -> AgentChangeDirectoryTreeNode {
        let separator = String(InspectorFileSyntaxTokens.pathSeparatorCharacter)
        var current = startNode
        var compactedSegments = [startNode.segment]

        while current.directFiles.isEmpty,
              current.childrenBySegment.count == AgentChangeSyntaxTokens.singleChildCompactionCount,
              let singleChild = current.childrenBySegment.values.first {
            current = singleChild
            compactedSegments.append(singleChild.segment)
        }

        let sortedChildKeys = current.childrenBySegment.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        let childNodes = sortedChildKeys.compactMap { key in
            current.childrenBySegment[key].map(buildCompactedNode(from:))
        }
        let sortedFiles = sortFilesInDirectory(current.directFiles)

        return AgentChangeDirectoryTreeNode(
            directoryPath: current.fullDirectoryPath,
            displayTitle: compactedSegments.joined(separator: separator),
            children: childNodes,
            files: sortedFiles
        )
    }

    private static func sortFilesInDirectory(_ items: [AgentChangedFileItem]) -> [AgentChangedFileItem] {
        items.sorted { lhs, rhs in
            let comparison = lhs.fileName.localizedStandardCompare(rhs.fileName)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private final class TrieDirectoryNode {
        let segment: String
        let fullDirectoryPath: String
        var childrenBySegment: [String: TrieDirectoryNode] = [:]
        var directFiles: [AgentChangedFileItem] = []

        init(segment: String, fullDirectoryPath: String) {
            self.segment = segment
            self.fullDirectoryPath = fullDirectoryPath
        }

        func child(for segment: String, fullDirectoryPath: String) -> TrieDirectoryNode {
            if let existing = childrenBySegment[segment] {
                return existing
            }
            let created = TrieDirectoryNode(segment: segment, fullDirectoryPath: fullDirectoryPath)
            childrenBySegment[segment] = created
            return created
        }
    }
}
