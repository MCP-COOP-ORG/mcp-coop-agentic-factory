// ABOUTME: EngineContext/GraphScanner/ContextGraphIntegrityValidator.swift
// ROLE: Семиконтурный валидатор целостности графа контекста строго по SCHEMA.md v3.0 и расчёт глубины дерева CONTAINS.
// BOUNDARIES: Запрещены хардкод проектных путей, зависимости от EngineSandbox/EngineRuntime и UI-слоя.
// CONTEXT: .context/entities/modules/mod-engine-context.md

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
    private enum Tokens {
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

        let (depthByID, parentByID, reachableIDs) = computeSpanningTree(rootID: rootIndex?.id, containsOut: containsOut)
        let unindexedNodeIDs = parsedNodes
            .filter { $0.id != rootIndex?.id && !reachableIDs.contains($0.id) }
            .map(\.id)
            .sorted()
        let untrackedPaths = findUntrackedWorkspaceFiles(
            in: projectRootURL,
            manifest: manifest,
            trackedSourceFiles: Set(sourceOwners.keys),
            trackedTestFiles: Set(testOwners.keys),
            fileManager: fileManager
        )
        let hasObsidianDrift = checkOptionalObsidianDrift(in: contextDirectoryURL, fileManager: fileManager)

        let validated = parsedNodes.map { raw -> ContextGraphNodeDescriptor in
            var issues: [ContextValidationIssue] = []
            let missingSources = checkMissingFiles(
                raw.sourceFiles,
                rootURL: projectRootURL,
                fileManager: fileManager,
                into: &issues
            )
            let missingTests = checkMissingFiles(
                raw.testFiles,
                rootURL: projectRootURL,
                fileManager: fileManager,
                into: &issues
            )
            let edges = validateEdges(raw: raw, nodeByID: nodeByID, nodeByStem: nodeByStem, into: &issues)

            validateTopology(
                raw: raw,
                rootIndexID: rootIndex?.id,
                parents: containsIn[raw.id] ?? [],
                children: containsOut[raw.id] ?? [],
                reachableIDs: reachableIDs,
                into: &issues
            )
            validateBodyAndTags(raw: raw, forbiddenTags: forbiddenTags, into: &issues)
            validateModuleOwnership(
                raw: raw,
                children: containsOut[raw.id] ?? [],
                nodeByID: nodeByID,
                sourceOwners: sourceOwners,
                testOwners: testOwners,
                into: &issues
            )

            if raw.id == rootIndex?.id {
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
                missingSourceFiles: missingSources,
                testFiles: raw.testFiles,
                missingTestFiles: missingTests,
                boundary: raw.boundary,
                workspaceManifest: raw.workspaceManifest,
                treeDepth: depthByID[raw.id] ?? (raw.kind == .index ? 0 : 1),
                parentNodeID: parentByID[raw.id],
                relations: edges,
                astSymbols: raw.sourceFiles.flatMap { symbolsByPath[$0] ?? [] },
                validationIssues: issues,
                canonicalFilePath: raw.canonicalFilePath,
                relativeDisplayPath: raw.relativeDisplayPath
            )
        }

        return ContextGraphValidationResult(
            validatedNodes: validated,
            untrackedSwiftRelativePaths: untrackedPaths,
            unindexedNodeIDs: unindexedNodeIDs
        )
    }

    private func checkMissingFiles(
        _ paths: [String],
        rootURL: URL,
        fileManager: FileManager,
        into issues: inout [ContextValidationIssue]
    ) -> [String] {
        var missing: [String] = []
        for path in paths where !fileManager.fileExists(atPath: rootURL.appendingPathComponent(path).path) {
            missing.append(path)
            issues.append(ContextValidationIssue(
                kind: .missingFile,
                severity: .error,
                message: "\(path)\(ContextGraphTokens.missingFileSuffix)"
            ))
        }
        return missing
    }

    private func validateEdges(
        raw: ParsedRawContextNode,
        nodeByID: [String: ParsedRawContextNode],
        nodeByStem: [String: ParsedRawContextNode],
        into issues: inout [ContextValidationIssue]
    ) -> [ContextRelationEdge] {
        raw.rawRelations.compactMap { rel in
            guard let relKind = rel.kind else {
                issues.append(ContextValidationIssue(
                    kind: .brokenRelation,
                    severity: .error,
                    message: "\(rel.rawType)\(ContextGraphTokens.brokenRelationSuffix)"
                ))
                return nil
            }
            if !rel.hasWikilinkBrackets {
                issues.append(ContextValidationIssue(
                    kind: .spanningTreeViolation,
                    severity: .error,
                    message: "\(relKind.rawValue) target '\(rel.target)' must use [[stem]]"
                ))
            }
            guard let targetNode = resolveTargetNode(rel.target, nodeByID: nodeByID, nodeByStem: nodeByStem) else {
                issues.append(ContextValidationIssue(
                    kind: .brokenRelation,
                    severity: .error,
                    message: "\(rel.target)\(ContextGraphTokens.brokenRelationSuffix)"
                ))
                return ContextRelationEdge(
                    kind: relKind,
                    rawTarget: rel.target,
                    resolvedNodeID: nil,
                    isBroken: true,
                    hasWikilinkBrackets: rel.hasWikilinkBrackets
                )
            }
            let allowed = relKind.allowsEdge(from: raw.kind, to: targetNode.kind)
            if !allowed {
                issues.append(ContextValidationIssue(
                    kind: .brokenRelation,
                    severity: .error,
                    message: "Forbidden \(raw.kind.rawValue) --\(relKind.rawValue)--> \(targetNode.kind.rawValue)"
                ))
            }
            return ContextRelationEdge(
                kind: relKind,
                rawTarget: rel.target,
                resolvedNodeID: targetNode.id,
                isBroken: !allowed,
                hasWikilinkBrackets: rel.hasWikilinkBrackets
            )
        }
    }

    private func validateTopology(
        raw: ParsedRawContextNode,
        rootIndexID: String?,
        parents: [String],
        children: [String],
        reachableIDs: Set<String>,
        into issues: inout [ContextValidationIssue]
    ) {
        if raw.id == rootIndexID {
            if !parents.isEmpty {
                issues.append(ContextValidationIssue(
                    kind: .spanningTreeViolation,
                    severity: .error,
                    message: "GraphIndex CONTAINS in-degree must be 0"
                ))
            }
        } else if rootIndexID != nil {
            if parents.isEmpty {
                issues.append(ContextValidationIssue(
                    kind: .spanningTreeViolation,
                    severity: .error,
                    message: "Orphan node '\(raw.fileStem)'"
                ))
            } else if parents.count > 1 {
                issues.append(ContextValidationIssue(
                    kind: .spanningTreeViolation,
                    severity: .error,
                    message: "Multi-parent CONTAINS diamond on '\(raw.fileStem)'"
                ))
            } else if !reachableIDs.contains(raw.id) {
                issues.append(ContextValidationIssue(
                    kind: .spanningTreeViolation,
                    severity: .error,
                    message: "CONTAINS cycle on '\(raw.fileStem)'"
                ))
            }
        }
        if children.count > ContextGraphTokens.maxContainsChildren {
            issues.append(ContextValidationIssue(
                kind: .spanningTreeViolation,
                severity: .warning,
                message: "CONTAINS children (\(children.count)) > \(ContextGraphTokens.maxContainsChildren)"
            ))
        }
    }

    private func validateBodyAndTags(
        raw: ParsedRawContextNode,
        forbiddenTags: Set<String>,
        into issues: inout [ContextValidationIssue]
    ) {
        if containsProseWikilink(in: raw.markdownBody) {
            issues.append(ContextValidationIssue(
                kind: .forbiddenBodySyntaxOrBloat,
                severity: .error,
                message: "Prose [[wikilinks]] are forbidden in Markdown body"
            ))
        }
        let badTags = raw.tags.filter { forbiddenTags.contains($0.lowercased()) }
        if !badTags.isEmpty {
            issues.append(ContextValidationIssue(
                kind: .forbiddenBodySyntaxOrBloat,
                severity: .error,
                message: "Forbidden tags: \(badTags.joined(separator: ", "))"
            ))
        }
        let nonEmptyCount = raw.markdownBody.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        if nonEmptyCount > ContextGraphTokens.maxBodyNonEmptyLines {
            issues.append(ContextValidationIssue(
                kind: .forbiddenBodySyntaxOrBloat,
                severity: .warning,
                message: "Body lines (\(nonEmptyCount)) > \(ContextGraphTokens.maxBodyNonEmptyLines)"
            ))
        }
    }

    private func validateModuleOwnership(
        raw: ParsedRawContextNode,
        children: [String],
        nodeByID: [String: ParsedRawContextNode],
        sourceOwners: [String: [String]],
        testOwners: [String: [String]],
        into issues: inout [ContextValidationIssue]
    ) {
        guard raw.kind == .module else { return }
        let hasChildModules = children.contains { nodeByID[$0]?.kind == .module }
        if hasChildModules, !raw.sourceFiles.isEmpty || !raw.testFiles.isEmpty {
            issues.append(ContextValidationIssue(
                kind: .fileOwnershipViolation,
                severity: .error,
                message: "Parent Module hub must have empty source_files and test_files"
            ))
        }
        if !hasChildModules, raw.sourceFiles.count > ContextGraphTokens.maxLeafSourceFiles {
            issues.append(ContextValidationIssue(
                kind: .fileOwnershipViolation,
                severity: .warning,
                message: "Leaf Module source_files (\(raw.sourceFiles.count)) > \(ContextGraphTokens.maxLeafSourceFiles)"
            ))
        }
        for src in raw.sourceFiles where (sourceOwners[src]?.count ?? 0) > 1 {
            issues.append(ContextValidationIssue(
                kind: .fileOwnershipViolation,
                severity: .error,
                message: "Duplicate source_file: \(src)"
            ))
        }
        for tst in raw.testFiles where (testOwners[tst]?.count ?? 0) > 1 {
            issues.append(ContextValidationIssue(
                kind: .fileOwnershipViolation,
                severity: .error,
                message: "Duplicate test_file: \(tst)"
            ))
        }
    }

    private func computeSpanningTree(rootID: String?,
                                     containsOut: [String: [String]]) -> ([String: Int], [String: String], Set<
        String
    >) {
        guard let rootID else { return ([:], [:], []) }
        var depth: [String: Int] = [rootID: 0]
        var parent: [String: String] = [:]
        var reachable: Set<String> = [rootID]
        var queue = [rootID]
        var idx = 0
        while idx < queue.count {
            let cur = queue[idx]
            idx += 1
            for child in containsOut[cur] ?? [] where reachable.insert(child).inserted {
                depth[child] = (depth[cur] ?? 0) + 1
                parent[child] = cur
                queue.append(child)
            }
        }
        return (depth, parent, reachable)
    }

    private func resolveTargetNode(
        _ rawTarget: String,
        nodeByID: [String: ParsedRawContextNode],
        nodeByStem: [String: ParsedRawContextNode]
    ) -> ParsedRawContextNode? {
        let clean = rawTarget.trimmingCharacters(in: Tokens.bracketTrimSet)
        if let direct = nodeByID[clean] ?? nodeByStem[clean] {
            return direct
        }
        return nodeByID.values.first {
            $0.id.caseInsensitiveCompare(clean) == .orderedSame || $0.fileStem
                .caseInsensitiveCompare(clean) == .orderedSame
        }
    }

    private func containsProseWikilink(in body: String) -> Bool {
        var stripped = body
        for pattern in [Tokens.fencedCodePattern, Tokens.inlineCodePattern] {
            if let rx = try? NSRegularExpression(pattern: pattern) {
                stripped = rx.stringByReplacingMatches(
                    in: stripped,
                    range: NSRange(stripped.startIndex..., in: stripped),
                    withTemplate: ""
                )
            }
        }
        guard let linkRx = try? NSRegularExpression(pattern: Tokens.proseWikilinkPattern) else { return false }
        return linkRx.firstMatch(in: stripped, range: NSRange(stripped.startIndex..., in: stripped)) != nil
    }

    private func findUntrackedWorkspaceFiles(
        in rootURL: URL,
        manifest: ContextWorkspaceManifest?,
        trackedSourceFiles: Set<String>,
        trackedTestFiles: Set<String>,
        fileManager: FileManager
    ) -> [String] {
        guard let manifest, !manifest.sourceRoots.isEmpty || !manifest.testRoots.isEmpty else { return [] }
        let extensions = Set((manifest.codeExtensions.isEmpty ? [Tokens.defaultExtension] : manifest.codeExtensions)
            .map {
                $0.hasPrefix(Tokens.dotPrefix) ? String($0.dropFirst()).lowercased() : $0.lowercased()
            })
        let ignored = AgentToolTokens.ignoredSearchDirectories.union([ContextGraphTokens.contextDirectoryName])
            .union(manifest.ignoredDirs)
        var untracked = Set<String>()
        for srcRoot in manifest.sourceRoots {
            untracked.formUnion(enumerateFiles(
                at: rootURL.appendingPathComponent(srcRoot, isDirectory: true),
                projectRootURL: rootURL,
                extensions: extensions,
                ignored: ignored,
                fileManager: fileManager
            ).subtracting(trackedSourceFiles))
        }
        for tstRoot in manifest.testRoots {
            untracked.formUnion(enumerateFiles(
                at: rootURL.appendingPathComponent(tstRoot, isDirectory: true),
                projectRootURL: rootURL,
                extensions: extensions,
                ignored: ignored,
                fileManager: fileManager
            ).subtracting(trackedTestFiles))
        }
        return untracked.sorted()
    }

    private func enumerateFiles(
        at scanURL: URL,
        projectRootURL: URL,
        extensions: Set<String>,
        ignored: Set<String>,
        fileManager: FileManager
    ) -> Set<String> {
        guard fileManager.fileExists(atPath: scanURL.path),
              let enumerator = fileManager.enumerator(
                  at: scanURL,
                  includingPropertiesForKeys: [.isRegularFileKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }
        var found = Set<String>()
        let stdRoot = projectRootURL.standardizedFileURL.path
        let prefix = stdRoot
            .hasSuffix(ContextGraphScannerTokens.pathSeparator) ? stdRoot : stdRoot + ContextGraphScannerTokens
            .pathSeparator
        let sep = Character(ContextGraphScannerTokens.pathSeparator)
        for case let fileURL as URL in enumerator {
            let rel = fileURL.standardizedFileURL.path.replacingOccurrences(of: prefix, with: "")
            if rel.split(separator: sep).contains(where: { ignored.contains(String($0)) }) {
                continue
            }
            if extensions.contains(fileURL.pathExtension.lowercased()) {
                found.insert(rel)
            }
        }
        return found
    }

    private func checkOptionalObsidianDrift(in contextDirectoryURL: URL?, fileManager: FileManager) -> Bool {
        guard let contextDirectoryURL else { return false }
        let obsDir = contextDirectoryURL.appendingPathComponent(
            ContextGraphTokens.obsidianFolderName,
            isDirectory: true
        )
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: obsDir.path, isDirectory: &isDir), isDir.boolValue else { return false }
        return !ObsidianGraphConfigSpec.isCompliantGraphConfig(
            at: obsDir.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName),
            fileManager: fileManager
        )
    }
}
