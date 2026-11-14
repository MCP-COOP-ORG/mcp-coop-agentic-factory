// ABOUTME: EngineContext/GraphScanner/ContextGraphIntegrityValidator.swift
// ROLE: Четырёхконтурный валидатор целостности графа контекста (исходные файлы, рёбра связей, дрейф индекса и неучтённый код).
// BOUNDARIES: Запрещены зависимости от EngineSandbox/SandboxTokens, EngineRuntime и UI-слоя.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
package import Foundation

/// Результат валидации и перекрёстного разрешения рёбер онтологии `.context/`.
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

/// Проверяет граф контекста по четырём контурам: физическое наличие `source_files`, разрешимость `relations`, полноту `index.md` и учёт всех `.swift`-файлов.
package struct ContextGraphIntegrityValidator: Sendable {
    private enum Tokens {
        static let unindexedPrefix = "[UNINDEXED] "
        static let bracketTrimSet = CharacterSet(charactersIn: "[] \t\r\n")
        static let defaultAppSourceSubfolder = "agentic-factory"
        static let ignoredSwiftScanDirs: Set<String> = AgentToolTokens.ignoredSearchDirectories.union([
            ContextGraphTokens.contextDirectoryName,
            "agentic-factoryTests",
            "agentic-factoryUITests"
        ])
    }

    package init() {}

    package func validate(
        parsedNodes: [ParsedRawContextNode],
        symbolsByPath: [String: [SwiftASTSymbolDescriptor]],
        projectRootURL: URL,
        fileManager: FileManager = .default
    ) -> ContextGraphValidationResult {
        let nodeByID = Dictionary(uniqueKeysWithValues: parsedNodes.map { ($0.id, $0) })
        let nodeByStem = Dictionary(uniqueKeysWithValues: parsedNodes.map { ($0.fileStem, $0) })
        let allTrackedFiles = Set(parsedNodes.flatMap(\.sourceFiles))

        let rootIndex = parsedNodes.first { $0.kind == .index }
        let unindexed = rootIndex.map { checkIndexDrift(indexBody: $0.markdownBody, nodes: parsedNodes) } ?? []
        let untracked = findUntrackedSwiftFiles(
            in: projectRootURL,
            tracked: allTrackedFiles,
            fileManager: fileManager
        )

        let validated: [ContextGraphNodeDescriptor] = parsedNodes.map { raw in
            var issues: [ContextValidationIssue] = []
            var missing: [String] = []

            for path in raw.sourceFiles {
                let fileURL = projectRootURL.appendingPathComponent(path)
                if !fileManager.fileExists(atPath: fileURL.path) {
                    missing.append(path)
                    issues.append(
                        ContextValidationIssue(
                            kind: .missingSourceFile,
                            severity: .error,
                            message: "\(path)\(ContextGraphTokens.missingFileSuffix)"
                        )
                    )
                }
            }

            let edges: [ContextRelationEdge] = raw.rawRelations.map { rel in
                let (resolvedID, isBroken) = resolveTarget(
                    rel.target,
                    nodeByID: nodeByID,
                    nodeByStem: nodeByStem
                )
                if isBroken {
                    issues.append(
                        ContextValidationIssue(
                            kind: .brokenRelation,
                            severity: .error,
                            message: "\(rel.target)\(ContextGraphTokens.brokenRelationSuffix)"
                        )
                    )
                }
                return ContextRelationEdge(
                    kind: rel.kind,
                    rawTarget: rel.target,
                    resolvedNodeID: resolvedID,
                    isBroken: isBroken
                )
            }

            if raw.id == rootIndex?.id {
                for unindexedID in unindexed {
                    issues.append(
                        ContextValidationIssue(
                            kind: .indexDrift,
                            severity: .warning,
                            message: "\(Tokens.unindexedPrefix)\(unindexedID)"
                        )
                    )
                }
                for untrackedPath in untracked {
                    issues.append(
                        ContextValidationIssue(
                            kind: .untrackedProjectFile,
                            severity: .warning,
                            message: "\(ContextGraphTokens.untrackedFilePrefix)\(untrackedPath)"
                        )
                    )
                }
            }

            let symbols = raw.sourceFiles.flatMap { symbolsByPath[$0] ?? [] }
            return ContextGraphNodeDescriptor(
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
                missingSourceFiles: missing,
                relations: edges,
                astSymbols: symbols,
                validationIssues: issues,
                canonicalFilePath: raw.canonicalFilePath,
                relativeDisplayPath: raw.relativeDisplayPath
            )
        }

        return ContextGraphValidationResult(
            validatedNodes: validated,
            untrackedSwiftRelativePaths: untracked,
            unindexedNodeIDs: unindexed
        )
    }

    private func resolveTarget(
        _ rawTarget: String,
        nodeByID: [String: ParsedRawContextNode],
        nodeByStem: [String: ParsedRawContextNode]
    ) -> (String?, Bool) {
        let clean = rawTarget.trimmingCharacters(in: Tokens.bracketTrimSet)
        if let direct = nodeByID[clean] {
            return (direct.id, false)
        }
        if let byStem = nodeByStem[clean] {
            return (byStem.id, false)
        }
        if let matched = nodeByID.values.first(where: {
            $0.id.caseInsensitiveCompare(clean) == .orderedSame
                || $0.fileStem.caseInsensitiveCompare(clean) == .orderedSame
        }) {
            return (matched.id, false)
        }
        return (nil, true)
    }

    private func checkIndexDrift(indexBody: String, nodes: [ParsedRawContextNode]) -> [String] {
        nodes.compactMap { node in
            guard node.kind != .index else { return nil }
            let inBody = indexBody.contains(node.fileStem) || indexBody.contains(node.id)
            return inBody ? nil : node.id
        }
    }

    private func findUntrackedSwiftFiles(
        in rootURL: URL,
        tracked: Set<String>,
        fileManager: FileManager
    ) -> [String] {
        let appSubdir = rootURL.appendingPathComponent(Tokens.defaultAppSourceSubfolder, isDirectory: true)
        let scanRoot = fileManager.fileExists(atPath: appSubdir.path) ? appSubdir : rootURL
        guard let enumerator = fileManager.enumerator(
            at: scanRoot,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var result: [String] = []
        let stdRootPath = rootURL.standardizedFileURL.path
        let rootPrefix = stdRootPath.hasSuffix(ContextGraphScannerTokens.pathSeparator)
            ? stdRootPath
            : stdRootPath + ContextGraphScannerTokens.pathSeparator
        let separatorChar = Character(ContextGraphScannerTokens.pathSeparator)

        for case let fileURL as URL in enumerator {
            let stdPath = fileURL.standardizedFileURL.path
            let rel = stdPath.replacingOccurrences(of: rootPrefix, with: "")
            if rel.split(separator: separatorChar).contains(where: { Tokens.ignoredSwiftScanDirs.contains(String($0)) }) {
                continue
            }
            guard fileURL.pathExtension == SwiftASTSyntaxTokens.swiftFileExtension else {
                continue
            }
            if !tracked.contains(rel) {
                result.append(rel)
            }
        }
        return result.sorted()
    }
}
