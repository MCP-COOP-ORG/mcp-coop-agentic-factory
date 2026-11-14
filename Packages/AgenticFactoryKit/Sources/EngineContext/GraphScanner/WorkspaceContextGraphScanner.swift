// ABOUTME: EngineContext/GraphScanner/WorkspaceContextGraphScanner.swift
// ROLE: Главный координатор сборки слепка графа контекста (.context/), AST-анализа, детекции TechStack и 4-контурной валидации.
// BOUNDARIES: Запрещены nonisolated(unsafe) свойства, обращения к EngineRuntime/SandboxTokens и UI-фреймворкам.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
package import Foundation

/// Главный сканер графа контекста рабочей области в оперативную память (`WorkspaceContextGraphScanning`).
package struct WorkspaceContextGraphScanner: WorkspaceContextGraphScanning, Sendable {
    private let nodeParser: ContextGraphNodeParser
    private let astScanner: SwiftASTSymbolScanner
    private let techStackScanner: WorkspaceTechStackScanner
    private let validator: ContextGraphIntegrityValidator
    private let obsidianBridge: ObsidianGraphBridgeService

    package init(
        nodeParser: ContextGraphNodeParser = ContextGraphNodeParser(),
        astScanner: SwiftASTSymbolScanner = SwiftASTSymbolScanner(),
        techStackScanner: WorkspaceTechStackScanner = WorkspaceTechStackScanner(),
        validator: ContextGraphIntegrityValidator = ContextGraphIntegrityValidator(),
        obsidianBridge: ObsidianGraphBridgeService = ObsidianGraphBridgeService()
    ) {
        self.nodeParser = nodeParser
        self.astScanner = astScanner
        self.techStackScanner = techStackScanner
        self.validator = validator
        self.obsidianBridge = obsidianBridge
    }

    package func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot {
        guard let authority = workspaceAuthority, !authority.mode.isScratch else {
            return .empty
        }
        return scanContextGraph(projectRootURL: authority.projectRootDirectoryURL)
    }

    package func scanContextGraph(projectRootURL: URL) -> ContextGraphSnapshot {
        scanContextGraph(projectRootURL: projectRootURL, fileManager: .default)
    }

    package func scanContextGraph(
        projectRootURL: URL,
        fileManager: FileManager
    ) -> ContextGraphSnapshot {
        guard let contextDirURL = resolveContextDirectoryURL(in: projectRootURL, fileManager: fileManager) else {
            return .empty
        }
        obsidianBridge.synchronizeObsidianGraphConfigIfNeeded(in: contextDirURL, fileManager: fileManager)

        let (parsedNodes, rawBytesByNodeID) = collectAndParseNodes(
            in: contextDirURL,
            projectRootURL: projectRootURL,
            fileManager: fileManager
        )
        guard !parsedNodes.isEmpty else { return .empty }

        let (symbolsByPath, importCountsByModule) = scanASTAndImports(
            for: parsedNodes,
            projectRootURL: projectRootURL,
            fileManager: fileManager
        )
        let validationResult = validator.validate(
            parsedNodes: parsedNodes,
            symbolsByPath: symbolsByPath,
            projectRootURL: projectRootURL,
            fileManager: fileManager
        )
        guard let rootNode = validationResult.validatedNodes.first(where: { $0.kind == .index }) else {
            return .empty
        }

        let ordered = validationResult.validatedNodes.sorted {
            ($0.layer.sortOrder, $0.title) < ($1.layer.sortOrder, $1.title)
        }
        let nodesByID = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0) })
        let detectedStack = techStackScanner.scanTechStack(
            projectRootURL: projectRootURL,
            importCountsByModule: importCountsByModule,
            fileManager: fileManager
        )

        let initialSnapshot = ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: nodesByID,
            orderedNodes: ordered,
            untrackedSwiftRelativePaths: validationResult.untrackedSwiftRelativePaths,
            unindexedNodeIDs: validationResult.unindexedNodeIDs,
            techStack: detectedStack
        )

        return ContextGraphTokenEstimator.enrich(
            snapshot: initialSnapshot,
            rawBytesByNodeID: rawBytesByNodeID
        )
    }

    package func resolveContextDirectoryURL(
        in projectRootURL: URL,
        fileManager: FileManager = .default
    ) -> URL? {
        for relativeCandidate in ContextGraphTokens.candidateContextRelativePaths {
            let candidateURL = projectRootURL.appendingPathComponent(relativeCandidate, isDirectory: true)
            let indexURL = candidateURL.appendingPathComponent(ContextGraphTokens.indexFileName)
            if fileManager.fileExists(atPath: indexURL.path) {
                return candidateURL
            }
        }
        return nil
    }

    private func collectAndParseNodes(
        in contextDirURL: URL,
        projectRootURL: URL,
        fileManager: FileManager
    ) -> (nodes: [ParsedRawContextNode], rawBytesByNodeID: [String: Int]) {
        let indexURL = contextDirURL.appendingPathComponent(ContextGraphTokens.indexFileName)
        guard fileManager.fileExists(atPath: indexURL.path),
              let indexNode = nodeParser.parseNodeFile(
                  at: indexURL,
                  relativeDisplayPath: relativePath(for: indexURL, from: projectRootURL)
              ),
              indexNode.kind == .index else {
            return ([], [:])
        }

        var results: [ParsedRawContextNode] = [indexNode]
        var rawBytesByNodeID: [String: Int] = [:]

        if let indexData = try? Data(contentsOf: indexURL) {
            rawBytesByNodeID[indexNode.id] = indexData.count
        }

        let entitiesURL = contextDirURL.appendingPathComponent(ContextGraphTokens.entitiesFolderName, isDirectory: true)
        let subfolders = [
            ContextGraphTokens.modulesFolderName,
            ContextGraphTokens.contractsFolderName,
            ContextGraphTokens.decisionsFolderName
        ]

        for folder in subfolders {
            let folderURL = entitiesURL.appendingPathComponent(folder, isDirectory: true)
            guard let files = try? fileManager.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) else {
                continue
            }
            for file in files where file.pathExtension == ContextGraphScannerTokens.markdownFileExtension {
                if let node = nodeParser.parseNodeFile(
                    at: file,
                    relativeDisplayPath: relativePath(for: file, from: projectRootURL)
                ) {
                    results.append(node)
                    if let fileData = try? Data(contentsOf: file) {
                        rawBytesByNodeID[node.id] = fileData.count
                    }
                }
            }
        }
        return (results, rawBytesByNodeID)
    }

    private func scanASTAndImports(
        for nodes: [ParsedRawContextNode],
        projectRootURL: URL,
        fileManager: FileManager
    ) -> ([String: [SwiftASTSymbolDescriptor]], [String: Int]) {
        var symbolsByPath: [String: [SwiftASTSymbolDescriptor]] = [:]
        var importCounts: [String: Int] = [:]
        for relPath in Set(nodes.flatMap(\.sourceFiles)) {
            let fileURL = projectRootURL.appendingPathComponent(relPath)
            guard fileManager.fileExists(atPath: fileURL.path) else { continue }
            let scanResult = astScanner.scanFileWithImports(at: fileURL, relativeFilePath: relPath)
            symbolsByPath[relPath] = scanResult.symbols
            for moduleName in scanResult.importedModules {
                importCounts[moduleName, default: 0] += 1
            }
        }
        return (symbolsByPath, importCounts)
    }

    private func relativePath(for url: URL, from root: URL) -> String {
        let prefix = root.path.hasSuffix(ContextGraphScannerTokens.pathSeparator)
            ? root.path
            : root.path + ContextGraphScannerTokens.pathSeparator
        return url.path.replacingOccurrences(of: prefix, with: "")
    }
}
