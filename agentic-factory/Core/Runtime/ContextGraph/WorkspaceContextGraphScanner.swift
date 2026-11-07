//
//  WorkspaceContextGraphScanner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph
//  Главный сканер онтологии .context/: сборка In-Memory ContextGraphSnapshot, AST-анализ и валидация (AC-1..AC-8 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Главный сканер графа контекста рабочей области в оперативную память (`AC-1`, `AC-3`, `AC-8`).
nonisolated public struct WorkspaceContextGraphScanner: WorkspaceContextGraphScanning, Sendable {
    private let nodeParser: ContextGraphNodeParser
    private let astScanner: SwiftASTSymbolScanner
    private let validator: ContextGraphIntegrityValidator
    private let obsidianBridge: ObsidianGraphBridgeService
    nonisolated(unsafe) private let fileManager: FileManager

    public init(
        nodeParser: ContextGraphNodeParser = ContextGraphNodeParser(),
        astScanner: SwiftASTSymbolScanner = SwiftASTSymbolScanner(),
        validator: ContextGraphIntegrityValidator = ContextGraphIntegrityValidator(),
        obsidianBridge: ObsidianGraphBridgeService = ObsidianGraphBridgeService(),
        fileManager: FileManager = .default
    ) {
        self.nodeParser = nodeParser
        self.astScanner = astScanner
        self.validator = validator
        self.obsidianBridge = obsidianBridge
        self.fileManager = fileManager
    }

    /// Сканирует граф контекста для переданных полномочий рабочей области (`AC-1`).
    public func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot {
        guard let authority = workspaceAuthority, !authority.mode.isScratch else {
            return .empty
        }
        return scanContextGraph(projectRootURL: authority.projectRootDirectoryURL)
    }

    /// Сканирует папку контекста относительно переданного корня проекта по приоритетному списку стандартных директорий индустрии (`AC-1`).
    public func scanContextGraph(projectRootURL: URL) -> ContextGraphSnapshot {
        guard let contextDirURL = resolveContextDirectoryURL(in: projectRootURL) else {
            return .empty
        }

        obsidianBridge.synchronizeObsidianGraphConfigIfNeeded(in: contextDirURL, fileManager: fileManager)

        let parsedNodes = collectAndParseNodes(in: contextDirURL, projectRootURL: projectRootURL)
        guard !parsedNodes.isEmpty else { return .empty }

        let symbolsByPath = scanASTSymbols(for: parsedNodes, projectRootURL: projectRootURL)
        let validationResult = validator.validate(
            parsedNodes: parsedNodes,
            symbolsByPath: symbolsByPath,
            projectRootURL: projectRootURL,
            fileManager: fileManager
        )

        guard let rootNode = validationResult.validatedNodes.first(where: { $0.kind == .index }) else {
            return .empty
        }
        let ordered = validationResult.validatedNodes.sorted { ($0.layer.sortOrder, $0.title) < ($1.layer.sortOrder, $1.title) }
        let nodesByID = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0) })

        return ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: nodesByID,
            orderedNodes: ordered,
            untrackedSwiftRelativePaths: validationResult.untrackedSwiftRelativePaths,
            unindexedNodeIDs: validationResult.unindexedNodeIDs
        )
    }

    /// Ищет корневую директорию контекста по приоритетному списку стандартов индустрии (`.context`, `.mcp-coop/context`, `.agents/context`, `docs/context`, `context`).
    public func resolveContextDirectoryURL(in projectRootURL: URL) -> URL? {
        for relativeCandidate in ContextGraphTokens.candidateContextRelativePaths {
            let candidateURL = projectRootURL.appendingPathComponent(relativeCandidate, isDirectory: true)
            let indexURL = candidateURL.appendingPathComponent(ContextGraphTokens.indexFileName)
            if fileManager.fileExists(atPath: indexURL.path) {
                return candidateURL
            }
        }
        return nil
    }

    private func collectAndParseNodes(in contextDirURL: URL, projectRootURL: URL) -> [ParsedRawContextNode] {
        let indexURL = contextDirURL.appendingPathComponent(ContextGraphTokens.indexFileName)
        guard fileManager.fileExists(atPath: indexURL.path),
              let indexNode = nodeParser.parseNodeFile(
                  at: indexURL,
                  relativeDisplayPath: relativePath(for: indexURL, from: projectRootURL)
              ),
              indexNode.kind == .index else {
            return []
        }

        var results: [ParsedRawContextNode] = [indexNode]
        let entitiesURL = contextDirURL.appendingPathComponent(ContextGraphTokens.entitiesFolderName, isDirectory: true)
        let subfolders: [String] = [
            ContextGraphTokens.modulesFolderName,
            ContextGraphTokens.contractsFolderName,
            ContextGraphTokens.decisionsFolderName
        ]

        for folder in subfolders {
            let folderURL = entitiesURL.appendingPathComponent(folder, isDirectory: true)
            guard let files = try? fileManager.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) else { continue }
            for file in files where file.pathExtension == SandboxTokens.markdownFileExtension {
                if let node = nodeParser.parseNodeFile(
                    at: file,
                    relativeDisplayPath: relativePath(for: file, from: projectRootURL)
                ) {
                    results.append(node)
                }
            }
        }
        return results
    }

    private func scanASTSymbols(for nodes: [ParsedRawContextNode], projectRootURL: URL) -> [String: [SwiftASTSymbolDescriptor]] {
        var symbolsByPath: [String: [SwiftASTSymbolDescriptor]] = [:]
        let allPaths = Set(nodes.flatMap(\.sourceFiles))
        for relPath in allPaths {
            let fileURL = projectRootURL.appendingPathComponent(relPath)
            guard fileManager.fileExists(atPath: fileURL.path) else { continue }
            symbolsByPath[relPath] = astScanner.scanFile(at: fileURL, relativeFilePath: relPath)
        }
        return symbolsByPath
    }

    private func relativePath(for url: URL, from root: URL) -> String {
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return url.path.replacingOccurrences(of: prefix, with: "")
    }
}
