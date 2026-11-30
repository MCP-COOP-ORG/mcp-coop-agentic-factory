// ABOUTME: EngineContext/GraphScanner/ContextGraphIntegrityValidator.swift
// ROLE: Семиконтурный валидатор целостности графа контекста по SCHEMA.md v3.0 и расчёт глубины дерева CONTAINS.
// BOUNDARIES: nonisolated; запрещены хардкод проектных путей, зависимости от EngineSandbox/EngineRuntime и UI-слоя.
// CONTEXT: Проверяет распарсенные узлы и индексирует владение файлами для WorkspaceContextGraphScanner и диагностических слоёв.

package import Domain
package import Foundation

/// Результат 7-контурной валидации и построения остовного дерева `CONTAINS` для `.context/`.
package struct ContextGraphValidationResult: Sendable, Equatable {
    package let validatedNodes: [ContextGraphNodeDescriptor]
    package let untrackedSwiftRelativePaths: [String]
    package let unindexedNodeIDs: [String]

    package init(
        validatedNodes: [ContextGraphNodeDescriptor],
        untrackedSwiftRelativePaths: [String],
        unindexedNodeIDs: [String]
    ) {
        self.validatedNodes = validatedNodes
        self.untrackedSwiftRelativePaths = untrackedSwiftRelativePaths
        self.unindexedNodeIDs = unindexedNodeIDs
    }
}

/// Проверяет все `7` контуров `SCHEMA.md v3.0`, конфигурируясь исключительно через `index.md -> workspace`.
package struct ContextGraphIntegrityValidator: Sendable {
    enum Tokens {
        static let bracketTrimSet = CharacterSet(charactersIn: "[] \t\r\n")
        static let defaultExtension = "swift"
        static let dotPrefix = "."
        static let fencedCodePattern = "```[\\s\\S]*?```"
        static let inlineCodePattern = "`[^`\\n]+`"
        static let proseWikilinkPattern = "\\[\\[([^\\[\\]]+)\\]\\]"
    }

    package init() {}

    package func validate(
        parsedNodes: [ParsedRawContextNode],
        symbolsByPath: [String: [SwiftASTSymbolDescriptor]],
        projectRootURL: URL,
        contextDirectoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> ContextGraphValidationResult {
        let nodeByID = Dictionary(parsedNodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let nodeByStem = Dictionary(parsedNodes.map { ($0.fileStem, $0) }, uniquingKeysWith: { a, _ in a })
        let rootIndex = parsedNodes.first { $0.kind == .index }
        let manifest = rootIndex?.workspaceManifest
        let forbiddenTags = Set((manifest?.forbiddenTags ?? []).map { $0.lowercased() })

        let graphIndex = collectOwnershipAndContains(
            from: parsedNodes,
            nodeByID: nodeByID,
            nodeByStem: nodeByStem
        )
        let (depthByID, parentByID, reachableIDs) = computeSpanningTree(
            rootID: rootIndex?.id,
            containsOut: graphIndex.containsOut
        )
        let unindexedNodeIDs = parsedNodes
            .filter { $0.id != rootIndex?.id && !reachableIDs.contains($0.id) }
            .map(\.id)
            .sorted()
        let untrackedPaths = findUntrackedWorkspaceFiles(
            in: projectRootURL,
            manifest: manifest,
            trackedSourceFiles: Set(graphIndex.sourceOwners.keys),
            trackedTestFiles: Set(graphIndex.testOwners.keys),
            fileManager: fileManager
        )
        let hasObsidianDrift = checkOptionalObsidianDrift(in: contextDirectoryURL, fileManager: fileManager)

        let context = NodeValidationContext(
            nodeByID: nodeByID,
            nodeByStem: nodeByStem,
            rootIndexID: rootIndex?.id,
            forbiddenTags: forbiddenTags,
            containsIn: graphIndex.containsIn,
            containsOut: graphIndex.containsOut,
            depthByID: depthByID,
            parentByID: parentByID,
            reachableIDs: reachableIDs,
            sourceOwners: graphIndex.sourceOwners,
            testOwners: graphIndex.testOwners,
            symbolsByPath: symbolsByPath,
            untrackedPaths: untrackedPaths,
            hasObsidianDrift: hasObsidianDrift,
            projectRootURL: projectRootURL,
            fileManager: fileManager
        )
        let validated = parsedNodes.map { buildValidatedNode(raw: $0, context: context) }

        return ContextGraphValidationResult(
            validatedNodes: validated,
            untrackedSwiftRelativePaths: untrackedPaths,
            unindexedNodeIDs: unindexedNodeIDs
        )
    }

    private struct GraphOwnershipIndex {
        let containsIn: [String: [String]]
        let containsOut: [String: [String]]
        let sourceOwners: [String: [String]]
        let testOwners: [String: [String]]
    }

    private func collectOwnershipAndContains(
        from parsedNodes: [ParsedRawContextNode],
        nodeByID: [String: ParsedRawContextNode],
        nodeByStem: [String: ParsedRawContextNode]
    ) -> GraphOwnershipIndex {
        var containsIn: [String: [String]] = Dictionary(uniqueKeysWithValues: parsedNodes.map { ($0.id, []) })
        var containsOut: [String: [String]] = Dictionary(uniqueKeysWithValues: parsedNodes.map { ($0.id, []) })
        var sourceOwners: [String: [String]] = [:]
        var testOwners: [String: [String]] = [:]

        for raw in parsedNodes {
            if raw.kind == .module {
                for src in raw.sourceFiles {
                    sourceOwners[src, default: []].append(raw.id)
                }
                for tst in raw.testFiles {
                    testOwners[tst, default: []].append(raw.id)
                }
            }
            for rel in raw.rawRelations where rel.kind == .contains {
                if let targetNode = resolveTargetNode(rel.target, nodeByID: nodeByID, nodeByStem: nodeByStem) {
                    containsIn[targetNode.id, default: []].append(raw.id)
                    if !containsOut[raw.id, default: []].contains(targetNode.id) {
                        containsOut[raw.id, default: []].append(targetNode.id)
                    }
                }
            }
        }
        return GraphOwnershipIndex(
            containsIn: containsIn,
            containsOut: containsOut,
            sourceOwners: sourceOwners,
            testOwners: testOwners
        )
    }

    private struct NodeValidationContext {
        let nodeByID: [String: ParsedRawContextNode]
        let nodeByStem: [String: ParsedRawContextNode]
        let rootIndexID: String?
        let forbiddenTags: Set<String>
        let containsIn: [String: [String]]
        let containsOut: [String: [String]]
        let depthByID: [String: Int]
        let parentByID: [String: String]
        let reachableIDs: Set<String>
        let sourceOwners: [String: [String]]
        let testOwners: [String: [String]]
        let symbolsByPath: [String: [SwiftASTSymbolDescriptor]]
        let untrackedPaths: [String]
        let hasObsidianDrift: Bool
        let projectRootURL: URL
        let fileManager: FileManager
    }

    private func buildValidatedNode(
        raw: ParsedRawContextNode,
        context: NodeValidationContext
    ) -> ContextGraphNodeDescriptor {
        var issues: [ContextValidationIssue] = []
        let missingSources = checkMissingFiles(
            raw.sourceFiles,
            rootURL: context.projectRootURL,
            fileManager: context.fileManager,
            into: &issues
        )
        let missingTests = checkMissingFiles(
            raw.testFiles,
            rootURL: context.projectRootURL,
            fileManager: context.fileManager,
            into: &issues
        )
        let edges = validateEdges(raw: raw, nodeByID: context.nodeByID, nodeByStem: context.nodeByStem, into: &issues)

        validateTopology(
            raw: raw,
            rootIndexID: context.rootIndexID,
            parents: context.containsIn[raw.id] ?? [],
            children: context.containsOut[raw.id] ?? [],
            reachableIDs: context.reachableIDs,
            into: &issues
        )
        validateBodyAndTags(raw: raw, forbiddenTags: context.forbiddenTags, into: &issues)
        validateModuleOwnership(
            raw: raw,
            children: context.containsOut[raw.id] ?? [],
            nodeByID: context.nodeByID,
            sourceOwners: context.sourceOwners,
            testOwners: context.testOwners,
            into: &issues
        )

        if raw.id == context.rootIndexID {
            appendRootValidationIssues(
                untrackedPaths: context.untrackedPaths,
                hasObsidianDrift: context.hasObsidianDrift,
                into: &issues
            )
        }

        return makeValidatedDescriptor(
            raw: raw,
            missingSources: missingSources,
            missingTests: missingTests,
            edges: edges,
            issues: issues,
            context: context
        )
    }

    private func makeValidatedDescriptor(
        raw: ParsedRawContextNode,
        missingSources: [String],
        missingTests: [String],
        edges: [ContextRelationEdge],
        issues: [ContextValidationIssue],
        context: NodeValidationContext
    ) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: raw.id,
            fileStem: raw.fileStem,
            kind: raw.kind,
            layer: raw.layer,
            title: raw.title,
            summaryText: raw.summaryText,
            markdownBody: raw.markdownBody,
            updatedAt: raw.updatedAt,
            tags: raw.tags,
            sourceFiles: raw.sourceFiles,
            missingSourceFiles: missingSources,
            testFiles: raw.testFiles,
            missingTestFiles: missingTests,
            boundary: raw.boundary,
            workspaceManifest: raw.workspaceManifest,
            treeDepth: context.depthByID[raw.id] ?? (raw.kind == .index ? 0 : 1),
            parentNodeID: context.parentByID[raw.id],
            relations: edges,
            astSymbols: raw.sourceFiles.flatMap { context.symbolsByPath[$0] ?? [] },
            validationIssues: issues,
            canonicalFilePath: raw.canonicalFilePath,
            relativeDisplayPath: raw.relativeDisplayPath
        )
    }

    private func appendRootValidationIssues(
        untrackedPaths: [String],
        hasObsidianDrift: Bool,
        into issues: inout [ContextValidationIssue]
    ) {
        for path in untrackedPaths {
            issues.append(ContextValidationIssue(
                kind: .untrackedProjectFile,
                severity: .warning,
                message: "\(ContextGraphTokens.untrackedFilePrefix)\(path)"
            ))
        }
        if hasObsidianDrift {
            issues.append(ContextValidationIssue(
                kind: .obsidianConfigDrift,
                severity: .warning,
                message: ".obsidian/graph.json drifted from SCHEMA.md v3.0"
            ))
        }
    }
}
