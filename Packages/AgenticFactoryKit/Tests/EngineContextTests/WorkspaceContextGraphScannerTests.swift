// ABOUTME: EngineContextTests/WorkspaceContextGraphScannerTests.swift
// ROLE: Модульные тесты WorkspaceContextGraphScanner, 4-контурного валидатора, оценки токенов, XML-срезов и Obsidian-моста.
// BOUNDARIES: Запрещена модификация замороженного графа .context/ в корне репозитория (строго read-only аудит).
// CONTEXT: .context/entities/modules/mod-core-runtime.md

import Domain
import EngineContext
import Foundation
import Testing

@Suite("WorkspaceContextGraphScanner, 4-Contour Validator & Token Estimator Tests")
struct WorkspaceContextGraphScannerTests {
    private enum TestTokens {
        static let tempPrefix = "afkit-graph-tests-"
        static let sampleSwiftFile = "agentic-factory/Sample.swift"
        static let ghostSwiftFile = "agentic-factory/Ghost.swift"
        static let untrackedSwiftFile = "agentic-factory/Untracked.swift"
        static let sampleModuleStem = "mod-sample"
        static let sampleContractStem = "con-sample"
        static let unindexedDecisionStem = "dec-unindexed"
        static let alternateContextRelativeDir = "docs/context"

        static let invalidIndexMarkdown = """
        # Context Index Without YAML Frontmatter
        - [[mod-sample]]
        """

        static let indexMarkdown = """
        ---
        id: "graph:index"
        entityType: "GraphIndex"
        title: "Context Index"
        layer: "CrossCutting"
        updated_at: "2026-11-14"
        tags: ["index"]
        ---
        # Context Index
        > Root entry point for synthetic test graph.
        - [[mod-sample]]
        - [[con-sample]]
        """

        static let moduleMarkdown = """
        ---
        id: "module:sample"
        entityType: "Module"
        title: "Sample Module"
        layer: "Core"
        updated_at: "2026-11-14"
        tags: ["sample"]
        source_files:
          - "agentic-factory/Sample.swift"
          - "agentic-factory/Ghost.swift"
        relations:
          - type: "EXPOSES"
            target: "[[con-sample]]"
          - type: "DEPENDS_ON"
            target: "[[con-missing]]"
        ---
        # Module Sample
        > Implements sample core runtime flow and references [[dec-unindexed]].
        """

        static let contractMarkdown = """
        ---
        id: "contract:sample"
        entityType: "Contract"
        title: "Sample Contract"
        layer: "Domain"
        updated_at: "2026-11-14"
        tags: ["sample"]
        source_files: []
        relations: []
        ---
        # Contract Sample
        > Defines pure contract invariants.
        """

        static let unindexedDecisionMarkdown = """
        ---
        id: "decision:unindexed"
        entityType: "DecisionLog"
        title: "Unindexed Decision"
        layer: "CrossCutting"
        updated_at: "2026-11-14"
        tags: ["adr"]
        source_files: []
        relations: []
        ---
        # Decision
        > Architectural decision omitted from index.md.
        """
    }

    @Test("Honest Runtime: возвращает пустой слепок для Scratch-сессии и невалидного frontmatter, поддерживает multi-root")
    func honestRuntimeAndMultiRootDiscovery() throws {
        let scanner = WorkspaceContextGraphScanner()

        let scratchAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: FileManager.default.temporaryDirectory,
            capabilities: .defaultScratchCapabilities
        )
        #expect(scanner.scanContextGraph(workspaceAuthority: scratchAuthority) == .empty)

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        #expect(scanner.scanContextGraph(projectRootURL: tempDir).isEmpty)

        let invalidContextDir = tempDir.appendingPathComponent(ContextGraphTokens.contextDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: invalidContextDir, withIntermediateDirectories: true)
        try TestTokens.invalidIndexMarkdown.write(
            to: invalidContextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )
        #expect(scanner.scanContextGraph(projectRootURL: tempDir).isEmpty)

        try FileManager.default.removeItem(at: invalidContextDir)
        let altContextDir = tempDir.appendingPathComponent(TestTokens.alternateContextRelativeDir, isDirectory: true)
        try FileManager.default.createDirectory(at: altContextDir, withIntermediateDirectories: true)
        try TestTokens.indexMarkdown.write(
            to: altContextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )

        let altSnapshot = scanner.scanContextGraph(projectRootURL: tempDir)
        #expect(!altSnapshot.isEmpty)
        #expect(altSnapshot.rootIndexNode?.id == ContextGraphTokens.indexNodeDefaultID)
    }

    @Test("Проверяет все 4 контура валидации целостности, оценку токенов, XML-срезы и синхронизацию Obsidian graph.json")
    func fourContourValidationTokenEstimatorAndObsidianBridge() throws {
        let fm = FileManager.default
        let rootURL = fm.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fm.removeItem(at: rootURL) }

        let contextDir = rootURL.appendingPathComponent(ContextGraphTokens.contextDirectoryName, isDirectory: true)
        let obsidianDir = contextDir.appendingPathComponent(ContextGraphTokens.obsidianFolderName, isDirectory: true)
        let entitiesDir = contextDir.appendingPathComponent(ContextGraphTokens.entitiesFolderName, isDirectory: true)
        let modulesDir = entitiesDir.appendingPathComponent(ContextGraphTokens.modulesFolderName, isDirectory: true)
        let contractsDir = entitiesDir.appendingPathComponent(ContextGraphTokens.contractsFolderName, isDirectory: true)
        let decisionsDir = entitiesDir.appendingPathComponent(ContextGraphTokens.decisionsFolderName, isDirectory: true)
        let codeDir = rootURL.appendingPathComponent("agentic-factory", isDirectory: true)

        for dir in [obsidianDir, modulesDir, contractsDir, decisionsDir, codeDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        try TestTokens.indexMarkdown.write(
            to: contextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )
        try TestTokens.moduleMarkdown.write(
            to: modulesDir.appendingPathComponent("\(TestTokens.sampleModuleStem).md"),
            atomically: true,
            encoding: .utf8
        )
        try TestTokens.contractMarkdown.write(
            to: contractsDir.appendingPathComponent("\(TestTokens.sampleContractStem).md"),
            atomically: true,
            encoding: .utf8
        )
        try TestTokens.unindexedDecisionMarkdown.write(
            to: decisionsDir.appendingPathComponent("\(TestTokens.unindexedDecisionStem).md"),
            atomically: true,
            encoding: .utf8
        )
        try "public struct SampleEntity: Sendable {}".write(
            to: rootURL.appendingPathComponent(TestTokens.sampleSwiftFile),
            atomically: true,
            encoding: .utf8
        )
        try "struct UntrackedEntity {}".write(
            to: rootURL.appendingPathComponent(TestTokens.untrackedSwiftFile),
            atomically: true,
            encoding: .utf8
        )

        let scanner = WorkspaceContextGraphScanner()
        let snapshot = scanner.scanContextGraph(projectRootURL: rootURL)

        #expect(snapshot.orderedNodes.count == 4)
        #expect(snapshot.systemPromptIndexTokens > 0)
        #expect(snapshot.indexMarkdownTokens > 0)
        #expect(snapshot.totalMarkdownTokens > snapshot.indexMarkdownTokens)

        // Контур 1 (missingSourceFile) + Контур 2 (brokenRelation) + wikilink резолвинг
        let modNode = try #require(snapshot.resolveNode(matching: TestTokens.sampleModuleStem))
        #expect(modNode.markdownTokens > 0)
        #expect(modNode.querySliceTokens >= modNode.markdownTokens)
        #expect(modNode.astSymbols.contains { $0.name == "SampleEntity" })
        #expect(modNode.missingSourceFiles == [TestTokens.ghostSwiftFile])
        #expect(modNode.validationIssues.contains { $0.kind == .missingSourceFile && $0.severity == .error })
        #expect(modNode.validationIssues.contains { $0.kind == .brokenRelation && $0.severity == .error })
        #expect(modNode.relations.contains { $0.resolvedNodeID == "decision:unindexed" && !$0.isBroken })

        // Контур 3 (indexDrift) + Контур 4 (untrackedProjectFile)
        let indexNode = try #require(snapshot.rootIndexNode)
        #expect(snapshot.unindexedNodeIDs == ["decision:unindexed"])
        #expect(snapshot.untrackedSwiftRelativePaths == [TestTokens.untrackedSwiftFile])
        #expect(indexNode.validationIssues.contains { $0.kind == .indexDrift && $0.severity == .warning })
        #expect(indexNode.validationIssues.contains { $0.kind == .untrackedProjectFile && $0.severity == .warning })

        // Проверка генерации XML-среза и проброса AST от соседнего модуля к контракту
        let contractNode = try #require(snapshot.resolveNode(matching: TestTokens.sampleContractStem))
        let sliceXML = ContextGraphTokenEstimator.formatSliceXML(target: contractNode, snapshot: snapshot)
        #expect(sliceXML.contains("<project_context_slice root=\"contract:sample\" depth=\"1\">"))
        #expect(sliceXML.contains("struct SampleEntity: Sendable (#L1)"))

        // Проверка синхронизации .obsidian/graph.json
        let obsidianConfigURL = obsidianDir.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName)
        let obsidianData = try Data(contentsOf: obsidianConfigURL)
        let obsidianJSON = try #require(try JSONSerialization.jsonObject(with: obsidianData) as? [String: Any])
        #expect(obsidianJSON["showArrow"] as? Bool == true)
        #expect((obsidianJSON["colorGroups"] as? [Any])?.count == 4)
    }

    @Test("Hermetic Clean Graph & Scoped Depth-2 Slice: валидный граф даёт 0 ошибок/предупреждений и строит многошаговый XML-срез")
    func cleanGraphZeroIssuesAndDepthTwoScopedSlice() throws {
        let fm = FileManager.default
        let rootURL = fm.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)clean-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fm.removeItem(at: rootURL) }

        let contextDir = rootURL.appendingPathComponent(ContextGraphTokens.contextDirectoryName, isDirectory: true)
        let modulesDir = contextDir
            .appendingPathComponent(ContextGraphTokens.entitiesFolderName, isDirectory: true)
            .appendingPathComponent(ContextGraphTokens.modulesFolderName, isDirectory: true)
        let contractsDir = contextDir
            .appendingPathComponent(ContextGraphTokens.entitiesFolderName, isDirectory: true)
            .appendingPathComponent(ContextGraphTokens.contractsFolderName, isDirectory: true)
        let codeDir = rootURL.appendingPathComponent("agentic-factory", isDirectory: true)

        for dir in [modulesDir, contractsDir, codeDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        try TestTokens.indexMarkdown.write(
            to: contextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )
        let cleanModuleMarkdown = """
        ---
        id: "module:sample"
        entityType: "Module"
        title: "Sample Module"
        layer: "Core"
        updated_at: "2026-11-14"
        tags: ["sample"]
        source_files:
          - "agentic-factory/Sample.swift"
        relations:
          - type: "EXPOSES"
            target: "[[con-sample]]"
        ---
        # Module Sample
        > Clean module without broken edges or missing files.
        """
        try cleanModuleMarkdown.write(
            to: modulesDir.appendingPathComponent("\(TestTokens.sampleModuleStem).md"),
            atomically: true,
            encoding: .utf8
        )
        try TestTokens.contractMarkdown.write(
            to: contractsDir.appendingPathComponent("\(TestTokens.sampleContractStem).md"),
            atomically: true,
            encoding: .utf8
        )
        try "import Foundation\npublic struct SampleEntity: Sendable {}".write(
            to: rootURL.appendingPathComponent(TestTokens.sampleSwiftFile),
            atomically: true,
            encoding: .utf8
        )

        let projectAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL,
            capabilities: .defaultProjectCapabilities
        )
        let snapshot = WorkspaceContextGraphScanner().scanContextGraph(workspaceAuthority: projectAuthority)

        #expect(!snapshot.isEmpty)
        #expect(snapshot.orderedNodes.count == 3)
        #expect(snapshot.untrackedSwiftRelativePaths.isEmpty)
        #expect(snapshot.unindexedNodeIDs.isEmpty)
        #expect(snapshot.orderedNodes.allSatisfy { $0.validationIssues.isEmpty })
        #expect(snapshot.orderedNodes.allSatisfy { $0.worstValidationStatus == nil })

        let indexXML = ContextGraphTokenEstimator.buildSystemPromptIndexBlock(from: snapshot)
        #expect(indexXML.contains("status=\"OK\""))
        #expect(indexXML.contains("<context_graph_index>"))

        let modNode = try #require(snapshot.resolveNode(matching: "module:sample"))
        let restrictedSlice = ContextGraphTokenEstimator.formatSliceXML(
            target: modNode,
            snapshot: snapshot,
            depth: 2,
            includeAST: false,
            allowedNeighborIDs: []
        )
        #expect(!restrictedSlice.contains("<ast_symbols>"))
        #expect(!restrictedSlice.contains("<neighbor_node"))
    }
}
