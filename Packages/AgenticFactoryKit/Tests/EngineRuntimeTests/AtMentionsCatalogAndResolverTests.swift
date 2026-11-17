// ABOUTME: EngineRuntimeTests/AtMentionsCatalogAndResolverTests.swift
// ROLE: Модульные тесты `AtMentionCatalogService` (7 контуров), `AtMentionPassportBuilders` и Zero-Trust `AtMentionContextResolver`.
// BOUNDARIES: Локальные временные директории без внешних сетевых вызовов и без UI.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("At-Mentions 7-Contour Catalog, Passports & Zero-Trust Context Resolver")
struct AtMentionsCatalogAndResolverTests {
    @Test("Builds 7-contour catalog snapshot in Project mode and adapts honestly in Scratch or Graph-disabled mode")
    func catalogAcrossSevenContoursAndScratchMode() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("at-catalog-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sourcesDir = tempRoot.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        let swiftSource = """
        struct AlphaService {
            func execute() {}
        }
        """
        let alphaURL = sourcesDir.appendingPathComponent("Alpha.swift")
        try swiftSource.write(to: alphaURL, atomically: true, encoding: .utf8)

        let scanner = SwiftASTSymbolScanner()
        let alphaSymbols = scanner.scanSymbols(in: swiftSource, relativeFilePath: "Sources/Alpha.swift")
        let duplicateSymbols = scanner.scanSymbols(in: swiftSource, relativeFilePath: "Sources/Beta.swift")

        let moduleNode = ContextGraphNodeDescriptor(
            id: "mod-alpha",
            fileStem: "mod-alpha",
            kind: .module,
            layer: .infrastructure,
            title: "Alpha Module",
            summaryText: "Core alpha module",
            markdownBody: "# Alpha Module",
            updatedAt: "2026-11-14",
            tags: ["core"],
            sourceFiles: ["Sources/Alpha.swift"],
            missingSourceFiles: [],
            relations: [],
            astSymbols: alphaSymbols + duplicateSymbols,
            validationIssues: [],
            canonicalFilePath: tempRoot.appendingPathComponent(".context/mod-alpha.md").path,
            relativeDisplayPath: ".context/mod-alpha.md"
        )
        let graphSnapshot = ContextGraphSnapshot(
            nodesByID: [moduleNode.id: moduleNode],
            orderedNodes: [moduleNode]
        )

        let projectAuthority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: tempRoot.path),
            rootDirectoryURL: tempRoot
        )
        let changedFile = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: "Alpha.swift",
            kind: .modified,
            addedLines: 4,
            deletedLines: 1
        )
        let commitItem = AgentUnpushedCommitItem(
            commitHash: "1234567890abcdef",
            shortHash: "1234567",
            subject: "Add AlphaService"
        )
        let artifactItem = AgentArtifactItem(
            fileName: "implementation-plan.md",
            kind: .plan,
            artifactFilePath: alphaURL.path,
            byteCount: 128
        )
        let mcpResource = MCPDiscoveredResourceDescriptor(
            serverID: "srv-docs",
            serverTitle: "Swift Docs",
            uri: "docs://concurrency",
            name: "Strict Concurrency"
        )

        let catalogService = AtMentionCatalogService()
        let projectCatalog = catalogService.buildCatalogSnapshot(
            input: AtMentionCatalogInput(
                workspaceAuthority: projectAuthority,
                contextGraphMode: .enabled,
                contextGraphSnapshot: graphSnapshot,
                changedFiles: [changedFile],
                unpushedCommits: [commitItem],
                sessionArtifacts: [artifactItem],
                mcpResources: [mcpResource],
                squadSpecs: DefaultSystemHarnessProvider.shared.declaredSquadSpecs
            )
        )

        #expect(projectCatalog.categories.count == 7)
        #expect(projectCatalog.priorityCandidates.first?.target == .gitWorkingDiff)
        #expect(projectCatalog.allCandidates.contains { $0.badge == .file && $0.insertionToken == "Sources/Alpha.swift" })
        #expect(projectCatalog.allCandidates.contains { $0.badge == .directory && $0.insertionToken == "Sources" })
        #expect(projectCatalog.allCandidates.contains { $0.badge == .contextNode && $0.insertionToken == "mod-alpha" })
        #expect(
            projectCatalog.allCandidates.contains {
                $0.badge == .git && $0.insertionToken == "\(AtMentionTokens.gitCommitPrefix)1234567"
            }
        )
        #expect(projectCatalog.allCandidates.contains { $0.badge == .subagent && $0.insertionToken == "explorer" })
        #expect(!projectCatalog.allCandidates.contains {
            if case .subagent(.mainAgent, _, _, _) = $0.target { return true }
            return false
        })
        #expect(projectCatalog.allCandidates.contains { $0.badge == .artifact && $0.insertionToken == "implementation-plan.md" })
        #expect(projectCatalog.allCandidates.contains { $0.badge == .mcpResource })

        // При коллизии имён символов токен вставки дополняется относительным путём файла
        let symbolCandidates = projectCatalog.allCandidates.filter { $0.badge == .symbol && $0.title == "AlphaService" }
        #expect(symbolCandidates.count == 2)
        #expect(symbolCandidates.allSatisfy { $0.insertionToken.contains("Sources/") })

        // В Scratch-режиме проектные категории скрыты (остаются только сабагенты, артефакты и MCP)
        let scratchAuthority = WorkspaceAuthority(
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: tempRoot
        )
        let scratchCatalog = catalogService.buildCatalogSnapshot(
            input: AtMentionCatalogInput(
                workspaceAuthority: scratchAuthority,
                contextGraphMode: .enabled,
                contextGraphSnapshot: graphSnapshot,
                sessionArtifacts: [artifactItem],
                mcpResources: [mcpResource],
                squadSpecs: DefaultSystemHarnessProvider.shared.declaredSquadSpecs
            )
        )
        #expect(scratchCatalog.categories == [.subagents, .artifacts, .mcpResources])
    }

    @Test("Builds oversized Swift structural passport, symbol slice, image metadata, and subagent directives")
    func passportBuildersProgressiveDisclosure() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("at-passports-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        var manyLines: [String] = ["package struct GiantService {"]
        for idx in 1...420 {
            manyLines.append("    func helper\(idx)() -> Int { \(idx) }")
        }
        manyLines.append("}")
        let oversizedFileURL = tempRoot.appendingPathComponent("GiantService.swift")
        try manyLines.joined(separator: "\n").write(to: oversizedFileURL, atomically: true, encoding: .utf8)

        let oversizedBuilt = try #require(
            AtMentionPassportBuilders.buildFileMention(
                token: "GiantService.swift",
                relativePath: "GiantService.swift",
                fileURL: oversizedFileURL
            )
        )
        #expect(oversizedBuilt.mode == .structuralPassport)
        #expect(oversizedBuilt.isTruncated == true)
        #expect(oversizedBuilt.xml.contains("Swift AST Declarations Outline"))

        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: tempRoot.path),
            rootDirectoryURL: tempRoot
        )
        let symbolSlice = try #require(
            AtMentionPassportBuilders.buildSymbolSliceMention(
                token: "helper50#L51",
                relativeFilePath: "GiantService.swift",
                symbolName: "helper50",
                line: 51,
                workspaceAuthority: authority
            )
        )
        #expect(symbolSlice.mode == .symbolSlice)
        #expect(symbolSlice.xml.contains("lines=\"41-96\""))

        let imageURL = tempRoot.appendingPathComponent("diagram.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: imageURL)
        let imageArtifact = try #require(
            AtMentionPassportBuilders.buildArtifactMention(
                token: "diagram.png",
                fileName: "diagram.png",
                kind: .image,
                filePath: imageURL.path
            )
        )
        #expect(imageArtifact.mode == .artifactMetadata)

        let readOnlyDirective = AtMentionPassportBuilders.buildSubagentDirective(
            delegatedSubagents: [
                .subagent(
                    actorTag: .subAgent(index: 1),
                    roleSlug: "explorer",
                    displayName: "Explorer",
                    allowsFilesystemWrite: false
                )
            ],
            isReadOnlyTurn: true
        )
        #expect(readOnlyDirective.contains("read_only=\"true\""))
        #expect(readOnlyDirective.contains("Sticky Read-Only"))
    }

    @Test("Enforces Zero-Trust symlink/secret blocks, resolves MCP resources, and pre-warms ToolOutputReadCacheStore")
    func resolverSecurityBlocksAndReadCachePrewarming() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("at-resolver-\(UUID().uuidString)", isDirectory: true)
        let outsideDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("at-outside-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: tempRoot)
            try? FileManager.default.removeItem(at: outsideDir)
        }

        // 1. Валидный файл в рабочей области (достаточного объёма выше порога маскирования Read-Cache)
        let cleanURL = tempRoot.appendingPathComponent("Clean.swift")
        let cleanSource = (1...20)
            .map { "let metricValue\($0) = \"deterministic-read-cache-payload-line-\($0)\"" }
            .joined(separator: "\n")
        try cleanSource.write(to: cleanURL, atomically: true, encoding: .utf8)

        // 2. Секретный файл .env (должен блокироваться ProtectedPathPolicy)
        let dotenvURL = tempRoot.appendingPathComponent(".env")
        try "SECRET_KEY=123".write(to: dotenvURL, atomically: true, encoding: .utf8)

        // 3. Симлинк наружу рабочей области (должен отклоняться symlinkEscapeRejected)
        let outsideSecretURL = outsideDir.appendingPathComponent("escape.txt")
        try "escaped".write(to: outsideSecretURL, atomically: true, encoding: .utf8)
        let symlinkURL = tempRoot.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: outsideSecretURL)

        let node = ContextGraphNodeDescriptor(
            id: "con-cache",
            fileStem: "con-cache",
            kind: .contract,
            layer: .domain,
            title: "Cache Contract",
            summaryText: "Read cache contract",
            markdownBody: "Ensure SHA-256 parity.",
            updatedAt: "2026-11-14",
            tags: ["cache"],
            sourceFiles: ["Clean.swift"],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: tempRoot.appendingPathComponent(".context/con-cache.md").path,
            relativeDisplayPath: ".context/con-cache.md"
        )
        let graphSnapshot = ContextGraphSnapshot(nodesByID: [node.id: node], orderedNodes: [node])
        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: tempRoot.path),
            rootDirectoryURL: tempRoot
        )
        let mcpDescriptor = MCPDiscoveredResourceDescriptor(
            serverID: "srv-1",
            serverTitle: "Knowledge",
            uri: "kb://spec",
            name: "Spec Doc"
        )

        let catalogSnapshot = AtMentionCatalogService().buildCatalogSnapshot(
            input: AtMentionCatalogInput(
                workspaceAuthority: authority,
                contextGraphMode: .enabled,
                contextGraphSnapshot: graphSnapshot,
                mcpResources: [mcpDescriptor],
                squadSpecs: DefaultSystemHarnessProvider.shared.declaredSquadSpecs
            )
        )

        let symlinkAttachment = AtMentionAttachment(
            id: "file:link.txt",
            badge: .file,
            insertionToken: "link.txt",
            displayTitle: "link.txt",
            target: .workspaceFile(relativePath: "link.txt")
        )
        let secretAttachment = AtMentionAttachment(
            id: "file:.env",
            badge: .file,
            insertionToken: ".env",
            displayTitle: ".env",
            target: .workspaceFile(relativePath: ".env")
        )
        let mcpCandidate = try #require(catalogSnapshot.allCandidates.first { $0.badge == .mcpResource })
        let mcpAttachment = AtMentionAttachment(candidate: mcpCandidate)

        let resolver = AtMentionContextResolver(
            mcpResourceReader: { serverID, uri, _ in
                "Loaded MCP payload from \(serverID) (\(uri))"
            }
        )

        let sessionID = UUID()
        let outcome = await resolver.resolve(
            AtMentionResolutionRequest(
                promptText: "Check @Clean.swift @con-cache @explorer and @missing.swift",
                explicitAttachments: [symlinkAttachment, secretAttachment, mcpAttachment],
                catalogSnapshot: catalogSnapshot,
                workspaceAuthority: authority,
                sessionID: sessionID,
                actorTag: .mainAgent,
                contextGraphMode: .enabled,
                contextGraphSnapshot: graphSnapshot,
                blocksMutatingToolsInTurn: false
            )
        )

        let xml = try #require(outcome.renderedMentionedContextXML)
        #expect(xml.contains("deterministic-read-cache-payload-line-1"))
        #expect(xml.contains("Loaded MCP payload from srv-1 (kb://spec)"))
        #expect(xml.contains(AtMentionTokens.subagentDirectiveCloseTag))
        #expect(!xml.contains("SECRET_KEY=123"))
        #expect(!xml.contains("escaped"))

        #expect(outcome.warnings.contains(.symlinkEscapeRejected(path: "link.txt")))
        #expect(outcome.warnings.contains(.protectedPathBlocked(path: ".env")))
        #expect(outcome.warnings.contains(.nonexistentTarget(token: "@missing.swift")))

        // Проверка 100% совпадения прогретого Read-Cache для read_file и query_context
        let readCacheStore = ToolOutputReadCacheStore()
        for entry in outcome.preloadedReadCacheEntries {
            readCacheStore.seedPreloadedRead(
                sessionID: sessionID,
                actorTag: .mainAgent,
                toolName: entry.toolName,
                targetKey: entry.targetKey,
                content: entry.outputContent,
                fileModificationGuardSHA256: entry.sha256Hex
            )
        }

        let cleanEntry = try #require(
            outcome.preloadedReadCacheEntries.first { $0.toolName == AgentToolTokens.readFileToolName }
        )
        let fileDedup = readCacheStore.deduplicateIfUnchanged(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 1,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: cleanEntry.targetKey,
            freshOutput: cleanEntry.outputContent,
            fileModificationGuardSHA256: cleanEntry.sha256Hex
        )
        #expect(fileDedup.wasCacheHit == true)

        let ctxEntry = try #require(
            outcome.preloadedReadCacheEntries.first { $0.toolName == AgentToolTokens.queryContextToolName }
        )
        let freshSlice = QueryContextToolExecutor.formatSliceResponse(target: node, snapshot: graphSnapshot)
        let ctxDedup = readCacheStore.deduplicateIfUnchanged(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 1,
            toolName: AgentToolTokens.queryContextToolName,
            targetKey: ctxEntry.targetKey,
            freshOutput: freshSlice
        )
        #expect(ctxDedup.wasCacheHit == true)
    }
}
