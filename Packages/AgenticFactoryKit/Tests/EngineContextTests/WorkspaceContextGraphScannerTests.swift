// ABOUTME: EngineContextTests/WorkspaceContextGraphScannerTests.swift
// ROLE: Модульные и интеграционные тесты сканера графа контекста SCHEMA.md v3.0, 7-контурного валидатора, Stage-0/1/2 срезов и Obsidian-моста.
// BOUNDARIES: Живой граф .context/ репозитория проверяется строго в режиме чтения без мутаций на диске.
// CONTEXT: .context/entities/modules/mod-engine-context.md

import Domain
import EngineContext
import Foundation
import Testing

@Suite("WorkspaceContextGraphScanner, 7-Contour Validator & Progressive Slice Tests (v3.0)")
struct WorkspaceContextGraphScannerTests {
    private enum TestTokens {
        static let tempPrefix = "afkit-graph-v3-tests-"
        static let sampleSourceFile = "Sources/Core/Sample.swift"
        static let ghostSourceFile = "Sources/Core/Ghost.swift"
        static let untrackedSourceFile = "Sources/Core/Untracked.swift"
        static let missingTestFile = "Tests/CoreTests/MissingTests.swift"
        static let alternateContextRelativeDir = "docs/context"

        static let invalidIndexMarkdown = """
        # Context Index Without YAML Frontmatter
        Plain prose without closed frontmatter.
        """

        static let minimalValidIndexMarkdown = """
        ---
        id: "graph:index"
        entityType: "GraphIndex"
        title: "Synthetic Context Index"
        summary: "Minimal v3.0 index for multi-root discovery."
        layer: "CrossCutting"
        status: "active"
        updated_at: "2026-11-17"
        tags: ["architecture-map"]
        workspace:
          source_roots: ["Sources"]
          test_roots: ["Tests"]
          code_extensions: [".swift"]
          ignored_dirs: [".build"]
          forbidden_tags: ["swift"]
        relations: []
        ---
        # Synthetic Context Index
        """
    }

    @Test
    func `Honest Runtime: возвращает .empty для Scratch и невалидного frontmatter, поддерживает multi-root и не создаёт .obsidian с нуля`(
    ) throws {
        let scanner = WorkspaceContextGraphScanner()
        let fm = FileManager.default

        let scratchAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: fm.temporaryDirectory,
            capabilities: .defaultScratchCapabilities
        )
        #expect(scanner.scanContextGraph(workspaceAuthority: scratchAuthority) == .empty)

        let tempDir = fm.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        #expect(scanner.scanContextGraph(projectRootURL: tempDir).isEmpty)

        let invalidContextDir = tempDir.appendingPathComponent(
            ContextGraphTokens.contextDirectoryName,
            isDirectory: true
        )
        try fm.createDirectory(at: invalidContextDir, withIntermediateDirectories: true)
        try TestTokens.invalidIndexMarkdown.write(
            to: invalidContextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )
        #expect(scanner.scanContextGraph(projectRootURL: tempDir).isEmpty)

        try fm.removeItem(at: invalidContextDir)
        let altContextDir = tempDir.appendingPathComponent(TestTokens.alternateContextRelativeDir, isDirectory: true)
        try fm.createDirectory(at: altContextDir, withIntermediateDirectories: true)
        try TestTokens.minimalValidIndexMarkdown.write(
            to: altContextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )

        let altSnapshot = scanner.scanContextGraph(projectRootURL: tempDir)
        #expect(!altSnapshot.isEmpty)
        #expect(altSnapshot.rootIndexNode?.id == ContextGraphTokens.indexNodeDefaultID)
        // Obsidian строго опционален: папка .obsidian не должна создаваться автоматически
        #expect(!fm
            .fileExists(atPath: altContextDir.appendingPathComponent(ContextGraphTokens.obsidianFolderName).path))
    }

    @Test
    func `Проверяет все 7 контуров валидации SCHEMA.md v3.0, скобки Tier A/B, запрет prose wikilinks и синхронизацию существующего .obsidian`(
    ) throws {
        let fm = FileManager.default
        let rootURL = fm.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)dirty-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fm.removeItem(at: rootURL) }

        let contextDir = rootURL.appendingPathComponent(ContextGraphTokens.contextDirectoryName, isDirectory: true)
        let obsidianDir = contextDir.appendingPathComponent(ContextGraphTokens.obsidianFolderName, isDirectory: true)
        try writeDirtyGraphFixture(rootURL: rootURL, contextDir: contextDir, obsidianDir: obsidianDir)

        let scanner = WorkspaceContextGraphScanner()
        let snapshot = scanner.scanContextGraph(projectRootURL: rootURL)

        #expect(snapshot.orderedNodes.count == 6)
        #expect(snapshot.unindexedNodeIDs == ["dec:2026-11-17.orphan"])
        #expect(snapshot.untrackedSwiftRelativePaths == [TestTokens.untrackedSourceFile])

        let sysNode = try #require(snapshot.resolveNode(matching: "sys-core"))
        #expect(sysNode.validationIssues.contains { $0.kind == .spanningTreeViolation && $0.severity == .error })

        let parentNode = try #require(snapshot.resolveNode(matching: "mod-parent"))
        #expect(parentNode.validationIssues
            .contains { $0.kind == .forbiddenBodySyntaxOrBloat && $0.severity == .error })
        #expect(parentNode.validationIssues.contains { $0.kind == .fileOwnershipViolation && $0.severity == .error })

        let leafNode = try #require(snapshot.resolveNode(matching: "mod-leaf"))
        #expect(leafNode.missingSourceFiles == [TestTokens.ghostSourceFile])
        #expect(leafNode.missingTestFiles == [TestTokens.missingTestFile])
        #expect(leafNode.validationIssues.contains { $0.kind == .missingFile && $0.severity == .error })
        #expect(leafNode.validationIssues.contains { $0.kind == .brokenRelation && $0.severity == .error })
        #expect(leafNode.validationIssues.contains { $0.kind == .spanningTreeViolation && $0.severity == .error })

        let obsidianConfigURL = obsidianDir.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName)
        let syncedData = try Data(contentsOf: obsidianConfigURL)
        let syncedJSON = try #require(try JSONSerialization.jsonObject(with: syncedData) as? [String: Any])
        #expect(syncedJSON["showArrow"] as? Bool == true)
        #expect(syncedJSON["showTags"] as? Bool == false)
        #expect(syncedJSON["showOrphans"] as? Bool == false)
        #expect((syncedJSON["colorGroups"] as? [Any])?.count == 6)

        try #"{"showArrow":false}"#.write(to: obsidianConfigURL, atomically: true, encoding: .utf8)
        let parser = ContextGraphNodeParser()
        let parsedIndex = try #require(
            parser.parseNodeFile(
                at: contextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
                relativeDisplayPath: ".context/index.md"
            )
        )
        let driftCheck = ContextGraphIntegrityValidator().validate(
            parsedNodes: [parsedIndex],
            symbolsByPath: [:],
            projectRootURL: rootURL,
            contextDirectoryURL: contextDir,
            fileManager: fm
        )
        #expect(driftCheck.validatedNodes.first?.validationIssues.contains { $0.kind == .obsidianConfigDrift } == true)
    }

    @Test
    func `Интеграционная read-only проверка живого графа .context/ репозитория: 6 типов сущностей, 0 проблем, Stage-0 фильтр и эталонный срез`(
    ) throws {
        // Packages/AgenticFactoryKit/Tests/EngineContextTests/WorkspaceContextGraphScannerTests.swift -> корень
        // репозитория (5 уровней вверх)
        let repoRootURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let snapshot = WorkspaceContextGraphScanner().scanContextGraph(projectRootURL: repoRootURL)
        #expect(!snapshot.isEmpty)
        #expect(snapshot.untrackedSwiftRelativePaths.isEmpty)
        #expect(snapshot.unindexedNodeIDs.isEmpty)
        #expect(snapshot.orderedNodes.allSatisfy { $0.validationIssues.isEmpty })

        // Все 6 типов сущностей закрытой онтологии v3.0 представлены в живом .context/
        let kindsPresent = Set(snapshot.orderedNodes.map(\.kind))
        #expect(kindsPresent == Set(ContextEntityKind.allCases))

        // Stage-0 (<context_graph_index>) содержит только treeDepth <= 2 (Index + Systems + верхние Module)
        let stageZeroXML = ContextGraphTokenEstimator.buildSystemPromptIndexBlock(from: snapshot)
        #expect(stageZeroXML.contains("id=\"graph:index\""))
        #expect(stageZeroXML.contains("id=\"sys:engine\""))
        #expect(stageZeroXML.contains("id=\"mod:engine-context\""))
        #expect(!stageZeroXML.contains("id=\"mod:domain.entities\""))
        #expect(!stageZeroXML.contains("id=\"con:engine-context.graph-v3\""))
        #expect(!stageZeroXML.contains("id=\"flow:app.context-progressive-retrieval\""))
        #expect(!stageZeroXML.contains("id=\"dec:2026-11-17.modular-kit-architecture\""))

        // Эталонная вертикаль: модуль mod-engine-context + контракт con-context-graph-v3 + воркфлоу
        // flow-context-progressive-retrieval
        let engineContextNode = try #require(snapshot.resolveNode(matching: "mod-engine-context"))
        #expect(engineContextNode.treeDepth == 2)
        #expect(engineContextNode.boundary?.unit == "EngineContext")
        let modSlice = ContextGraphTokenEstimator.formatSliceXML(
            target: engineContextNode,
            snapshot: snapshot,
            depth: 1,
            includeAST: true
        )
        #expect(modSlice
            .contains("<module_boundary unit=\"EngineContext\" execution=\"nonisolated\" visibility=\"package\""))
        #expect(modSlice.contains("<target_test_files>"))
        #expect(modSlice.contains("neighbor_node id=\"con:engine-context.graph-v3\""))
        // Parent-Hub Guard: sys:engine не попадает в соседи модуля
        #expect(!modSlice.contains("neighbor_node id=\"sys:engine\""))

        let contractNode = try #require(snapshot.resolveNode(matching: "con-context-graph-v3"))
        #expect(contractNode.treeDepth == 3)
        let conSlice = ContextGraphTokenEstimator.formatSliceXML(
            target: contractNode,
            snapshot: snapshot,
            depth: 1,
            includeAST: true
        )
        #expect(conSlice.contains("WorkspaceContextGraphScanner"))

        let flowNode = try #require(snapshot.resolveNode(matching: "flow-context-progressive-retrieval"))
        #expect(flowNode.treeDepth == 2)
        let flowSlice = ContextGraphTokenEstimator.formatSliceXML(
            target: flowNode,
            snapshot: snapshot,
            depth: 1,
            includeAST: false
        )
        #expect(flowSlice.contains("neighbor_node id=\"mod:engine-context\""))
        #expect(flowSlice.contains("neighbor_node id=\"mod:feature-orchestration\""))
        #expect(!flowSlice.contains(ContextGraphScannerTokens.astSymbolsOpen))
    }

    private func writeDirtyGraphFixture(rootURL: URL, contextDir: URL, obsidianDir: URL) throws {
        let fm = FileManager.default
        let entitiesDir = contextDir.appendingPathComponent(ContextGraphTokens.entitiesFolderName, isDirectory: true)
        let systemsDir = entitiesDir.appendingPathComponent(ContextGraphTokens.systemsFolderName, isDirectory: true)
        let modulesDir = entitiesDir.appendingPathComponent(ContextGraphTokens.modulesFolderName, isDirectory: true)
        let contractsDir = entitiesDir.appendingPathComponent(ContextGraphTokens.contractsFolderName, isDirectory: true)
        let decisionsDir = entitiesDir.appendingPathComponent(ContextGraphTokens.decisionsFolderName, isDirectory: true)
        let codeDir = rootURL.appendingPathComponent("Sources/Core", isDirectory: true)

        for dir in [obsidianDir, systemsDir, modulesDir, contractsDir, decisionsDir, codeDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let files = makeDirtyGraphIndexAndSys(contextDir: contextDir, systemsDir: systemsDir)
            + makeDirtyGraphModules(modulesDir: modulesDir)
            + makeDirtyGraphLeafFiles(
                rootURL: rootURL,
                contractsDir: contractsDir,
                decisionsDir: decisionsDir
            )

        for (url, content) in files {
            try content.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func makeDirtyGraphIndexAndSys(contextDir: URL, systemsDir: URL) -> [(URL, String)] {
        [
            (contextDir.appendingPathComponent(ContextGraphTokens.indexFileName), """
            ---
            id: "graph:index"
            entityType: "GraphIndex"
            title: "Dirty Test Index"
            summary: "Root index with workspace manifest."
            layer: "CrossCutting"
            status: "active"
            updated_at: "2026-11-17"
            tags: ["index"]
            workspace:
              source_roots: ["Sources"]
              test_roots: ["Tests"]
              code_extensions: [".swift"]
              ignored_dirs: [".build"]
              forbidden_tags: ["swift"]
            relations:
              - type: "CONTAINS"
                target: "[[sys-core]]"
            ---
            # Dirty Test Index
            """),
            (systemsDir.appendingPathComponent("sys-core.md"), """
            ---
            id: "sys:core"
            entityType: "System"
            title: "Core System"
            summary: "Core infrastructure branch."
            layer: "Infrastructure"
            status: "active"
            updated_at: "2026-11-17"
            tags: ["core-system"]
            relations:
              - type: "CONTAINS"
                target: "mod-parent"
            ---
            # Core System
            """)
        ]
    }

    private func makeDirtyGraphModules(modulesDir: URL) -> [(URL, String)] {
        [
            (modulesDir.appendingPathComponent("mod-parent.md"), """
            ---
            id: "mod:parent"
            entityType: "Module"
            title: "Parent Hub With Illegal Files"
            summary: "Violates parent hub empty file rule and prose wikilinks."
            layer: "Infrastructure"
            status: "active"
            updated_at: "2026-11-17"
            unit: "Core"
            execution: "nonisolated"
            visibility: "package"
            tags: ["swift"]
            source_files:
              - "Sources/Core/Sample.swift"
            relations:
              - type: "CONTAINS"
                target: "[[mod-leaf]]"
            ---
            # Parent Hub
            Forbidden prose link [[dec-orphan]] inside body.
            """),
            (modulesDir.appendingPathComponent("mod-leaf.md"), """
            ---
            id: "mod:leaf"
            entityType: "Module"
            title: "Leaf Module"
            summary: "Has missing files, bracket violation on Tier B, and broken edge."
            layer: "Infrastructure"
            status: "active"
            updated_at: "2026-11-17"
            unit: "Core"
            execution: "nonisolated"
            visibility: "package"
            tags: ["leaf"]
            source_files:
              - "Sources/Core/Sample.swift"
              - "Sources/Core/Ghost.swift"
            test_files:
              - "Tests/CoreTests/MissingTests.swift"
            relations:
              - type: "CONTAINS"
                target: "[[con-sample]]"
              - type: "IMPLEMENTS"
                target: "[[con-sample]]"
              - type: "USES"
                target: "con-nonexistent"
            ---
            # Leaf Module
            """)
        ]
    }

    private func makeDirtyGraphLeafFiles(
        rootURL: URL,
        contractsDir: URL,
        decisionsDir: URL
    ) -> [(URL, String)] {
        [
            (contractsDir.appendingPathComponent("con-sample.md"), """
            ---
            id: "con:sample"
            entityType: "Contract"
            title: "Sample Contract"
            summary: "Contract leaf node."
            layer: "Domain"
            status: "active"
            updated_at: "2026-11-17"
            tags: ["contract"]
            relations: []
            ---
            # Sample Contract
            """),
            (decisionsDir.appendingPathComponent("dec-orphan.md"), """
            ---
            id: "dec:2026-11-17.orphan"
            entityType: "DecisionLog"
            title: "Orphan Decision"
            summary: "Not attached via CONTAINS."
            layer: "CrossCutting"
            status: "active"
            updated_at: "2026-11-17"
            tags: ["adr"]
            relations: []
            ---
            # Orphan Decision
            """),
            (rootURL.appendingPathComponent(TestTokens.sampleSourceFile), "package struct SampleEntity: Sendable {}"),
            (rootURL.appendingPathComponent(TestTokens.untrackedSourceFile), "struct UntrackedEntity {}")
        ]
    }
}
