//
//  WorkspaceContextGraphScannerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты WorkspaceContextGraphScanner: Honest Runtime, парсинг онтологии, 4-контурная валидация и Obsidian (AC-1, AC-3, AC-8 / SRP / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceContextGraphScanner & Integrity Validation SDD Tests (AC-1, AC-3, AC-8)")
struct WorkspaceContextGraphScannerTests {
    private enum TestTokens {
        static let tempPrefix = "mcpcoop-graph-tests-"
        static let sampleSwiftFile = "agentic-factory/Sample.swift"
        static let ghostSwiftFile = "agentic-factory/Ghost.swift"
        static let untrackedSwiftFile = "agentic-factory/Untracked.swift"
        static let sampleModuleName = "mod-sample"
        static let sampleContractName = "con-sample"
        static let missingContractName = "con-missing"
        static let sampleEntitySymbol = "SampleEntity"

        static let sampleSwiftContent = "public struct SampleEntity: Sendable {}"
        static let untrackedSwiftContent = "struct UntrackedEntity {}"

        static let invalidIndexMarkdown = """
        # Context Index Without YAML Frontmatter
        - [[mod-sample]]
        """

        static let alternateContextRelativeDir = "docs/context"

        static let indexMarkdown = """
        ---
        id: "graph:index"
        entityType: "GraphIndex"
        title: "Context Index"
        layer: "CrossCutting"
        updated_at: "2026-11-07"
        tags: ["index"]
        ---
        # Context Index
        > Root entry point.
        - [[mod-sample]]
        - [[con-sample]]
        """

        static let moduleMarkdown = """
        ---
        id: "module:sample"
        entityType: "Module"
        title: "Sample Module"
        layer: "Core"
        updated_at: "2026-11-07"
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
        """

        static let contractMarkdown = """
        ---
        id: "contract:sample"
        entityType: "Contract"
        title: "Sample Contract"
        layer: "Domain"
        updated_at: "2026-11-07"
        tags: ["sample"]
        source_files: []
        relations: []
        ---
        # Contract Sample
        """

        static let expectedNodeCount = 3
        static let expectedLiveRepoNodeCount = 42
        static let expectedLiveContractCount = 19
        static let maxAllowedNodeTitleLength = 42
        static let forbiddenSummaryMarker = "mandatory subagent orientation"
        static let forbiddenGlobalStackTags: Set<String> = [
            "macos", "swift", "swiftui", "sdd", "architecture", "clean-architecture", "mvvm"
        ]
        static let obsidianShowArrowKey = "showArrow"
        static let obsidianColorGroupsKey = "colorGroups"
        static let expectedObsidianPrefix = "obsidian://open?path="
    }

    @Test("Honest Runtime (AC-1): пустой граф при Scratch-сессии или отсутствии .context/")
    func testHonestRuntimeEmptyGraph() throws {
        let scanner = WorkspaceContextGraphScanner()

        let scratchAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true),
            capabilities: .defaultScratchCapabilities
        )
        let scratchSnapshot = scanner.scanContextGraph(workspaceAuthority: scratchAuthority)
        #expect(scratchSnapshot.isEmpty)
        #expect(scratchSnapshot == .empty)

        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let missingSnapshot = scanner.scanContextGraph(projectRootURL: tempDir)
        #expect(missingSnapshot.isEmpty)

        // При наличии .context/index.md без валидной YAML-шапки по SCHEMA.md граф строго отклоняется (0 фолбэков)
        let invalidContextDir = tempDir.appendingPathComponent(ContextGraphTokens.contextDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: invalidContextDir, withIntermediateDirectories: true)
        try TestTokens.invalidIndexMarkdown.write(
            to: invalidContextDir.appendingPathComponent(ContextGraphTokens.indexFileName),
            atomically: true,
            encoding: .utf8
        )
        let invalidIndexSnapshot = scanner.scanContextGraph(projectRootURL: tempDir)
        #expect(invalidIndexSnapshot.isEmpty)

        // Проверка мульти-рутового обнаружения стандартных папок индустрии (например, docs/context)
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

    @Test("Парсинг, 4-контурная валидация и Obsidian Bridge (AC-1, AC-3, AC-8)")
    func testGraphParsingValidationAndObsidian() throws {
        let rootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempPrefix)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let fm = FileManager.default

        let contextDir = rootURL.appendingPathComponent(ContextGraphTokens.contextDirectoryName)
        let obsidianDir = contextDir.appendingPathComponent(ContextGraphTokens.obsidianFolderName)
        let entitiesDir = contextDir.appendingPathComponent(ContextGraphTokens.entitiesFolderName)
        let modulesDir = entitiesDir.appendingPathComponent(ContextGraphTokens.modulesFolderName)
        let contractsDir = entitiesDir.appendingPathComponent(ContextGraphTokens.contractsFolderName)
        let codeDir = rootURL.appendingPathComponent("agentic-factory")

        for dir in [obsidianDir, modulesDir, contractsDir, codeDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        try TestTokens.indexMarkdown.write(to: contextDir.appendingPathComponent(ContextGraphTokens.indexFileName), atomically: true, encoding: .utf8)
        try TestTokens.moduleMarkdown.write(to: modulesDir.appendingPathComponent("\(TestTokens.sampleModuleName).md"), atomically: true, encoding: .utf8)
        try TestTokens.contractMarkdown.write(to: contractsDir.appendingPathComponent("\(TestTokens.sampleContractName).md"), atomically: true, encoding: .utf8)
        try TestTokens.sampleSwiftContent.write(to: rootURL.appendingPathComponent(TestTokens.sampleSwiftFile), atomically: true, encoding: .utf8)
        try TestTokens.untrackedSwiftContent.write(to: rootURL.appendingPathComponent(TestTokens.untrackedSwiftFile), atomically: true, encoding: .utf8)

        let scanner = WorkspaceContextGraphScanner()
        let snapshot = scanner.scanContextGraph(projectRootURL: rootURL)

        #expect(!snapshot.isEmpty)
        #expect(snapshot.orderedNodes.count == TestTokens.expectedNodeCount)
        #expect(snapshot.rootIndexNode != nil)

        let modNode = snapshot.resolveNode(matching: TestTokens.sampleModuleName)
        #expect(modNode != nil)
        #expect(modNode?.astSymbols.contains(where: { $0.name == TestTokens.sampleEntitySymbol }) == true)
        #expect(modNode?.missingSourceFiles.contains(TestTokens.ghostSwiftFile) == true)
        #expect(modNode?.validationIssues.contains(where: { $0.kind == .missingSourceFile && $0.severity == .error }) == true)
        #expect(modNode?.validationIssues.contains(where: { $0.kind == .brokenRelation && $0.severity == .error }) == true)

        let indexNode = snapshot.rootIndexNode
        #expect(snapshot.untrackedSwiftRelativePaths.contains(TestTokens.untrackedSwiftFile))
        #expect(indexNode?.validationIssues.contains(where: { $0.kind == .untrackedProjectFile && $0.severity == .warning }) == true)

        let obsidianConfigURL = obsidianDir.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName)
        #expect(fm.fileExists(atPath: obsidianConfigURL.path))
        if let data = try? Data(contentsOf: obsidianConfigURL),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            #expect(json[TestTokens.obsidianShowArrowKey] as? Bool == true)
            #expect((json[TestTokens.obsidianColorGroupsKey] as? [Any])?.isEmpty == false)
        }

        let openURL = ObsidianGraphBridgeService.obsidianOpenURL(forCanonicalFilePath: rootURL.path)
        #expect(openURL?.absoluteString.hasPrefix(TestTokens.expectedObsidianPrefix) == true)
    }

    @Test("Live Repository Self-Hosting Audit: реальный .context/ проекта проходит 4-контурную валидацию с 0 ошибок и 0 предупреждений")
    func testLiveRepositoryContextGraphZeroIssues() {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let repoRootURL = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let scanner = WorkspaceContextGraphScanner()
        let snapshot = scanner.scanContextGraph(projectRootURL: repoRootURL)

        #expect(!snapshot.isEmpty)
        #expect(snapshot.orderedNodes.count == TestTokens.expectedLiveRepoNodeCount)
        #expect(snapshot.untrackedSwiftRelativePaths.isEmpty, "Untracked Swift files: \(snapshot.untrackedSwiftRelativePaths)")
        #expect(snapshot.unindexedNodeIDs.isEmpty, "Unindexed nodes: \(snapshot.unindexedNodeIDs)")

        let allIssues = snapshot.orderedNodes.flatMap { node in
            node.validationIssues.map { "\(node.fileStem): [\($0.kind.rawValue)] \($0.message)" }
        }
        #expect(allIssues.isEmpty, "Validation issues found: \(allIssues)")

        // Проверка Tag Hygiene Rule (SCHEMA.md п. 2.3), компактности title (<= 42 символов) и чистоты summaryText
        for node in snapshot.orderedNodes {
            let LowerTags = Set(node.tags.map { $0.lowercased() })
            let forbiddenFound = LowerTags.intersection(TestTokens.forbiddenGlobalStackTags)
            #expect(forbiddenFound.isEmpty, "Forbidden global stack tags in \(node.fileStem): \(forbiddenFound)")
            #expect(node.title.count <= TestTokens.maxAllowedNodeTitleLength, "Title too long in \(node.fileStem): \(node.title)")
            #expect(!node.summaryText.isEmpty, "Empty summaryText in \(node.fileStem)")
            #expect(!node.summaryText.localizedCaseInsensitiveContains(TestTokens.forbiddenSummaryMarker), "Polluted summaryText in \(node.fileStem): \(node.summaryText)")
        }

        // Проверка отсутствия дублирования source_files между модулями
        var fileOwnerByPath: [String: String] = [:]
        var duplicateFileAssignments: [String] = []
        for node in snapshot.orderedNodes where node.kind == .module {
            for file in node.sourceFiles {
                if let existingOwner = fileOwnerByPath[file] {
                    duplicateFileAssignments.append("\(file) owned by both \(existingOwner) and \(node.fileStem)")
                } else {
                    fileOwnerByPath[file] = node.fileStem
                }
            }
        }
        #expect(duplicateFileAssignments.isEmpty, "Duplicate source_files across nodes: \(duplicateFileAssignments)")

        let tiles = WorkspaceContextTileTreeBuilder.makeContextTiles(from: snapshot)
        #expect(tiles.count == TestTokens.expectedLiveRepoNodeCount)
        #expect(!snapshot.techStack.isEmpty)
        let contractTilesAtLevelTwo = tiles.filter { $0.indentationLevel == 2 }
        #expect(contractTilesAtLevelTwo.count == TestTokens.expectedLiveContractCount)
    }
}
