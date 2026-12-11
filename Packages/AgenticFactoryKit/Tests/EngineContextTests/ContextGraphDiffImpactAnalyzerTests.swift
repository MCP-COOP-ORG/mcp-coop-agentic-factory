// ABOUTME: EngineContextTests/ContextGraphDiffImpactAnalyzerTests.swift
// ROLE: Модульные тесты анализатора архитектурного влияния диффа ContextGraphDiffImpactAnalyzer.
// BOUNDARIES: Чистые тесты в памяти поверх ContextGraphSnapshot без дискового I/O и зависимостей от UI.
// CONTEXT: Верифицирует сопоставление путей диффа с модулями, контрактами IMPLEMENTS/USES и неотслеживаемыми файлами.

import Domain
import EngineContext
import Foundation
import Testing

@Suite("ContextGraphDiffImpactAnalyzer")
struct ContextGraphDiffImpactAnalyzerTests {
    private enum TestTokens {
        static let sourceFileA = "Sources/EngineContext/Analyzer.swift"
        static let sourceFileANonCanonical = "./Sources/EngineContext/Sub/../Analyzer.swift"
        static let testFileB = "Tests/PresentationStateTests/StoreTests.swift"
        static let untrackedFile = "Sources/NewFeature/BrandNewFile.swift"
        static let moduleContextID = "mod-engine-context"
        static let modulePresentationID = "mod-presentation-state"
        static let moduleOtherID = "mod-other"
        static let contractImplementsID = "con-context-scan"
        static let contractUsesID = "con-udf-dispatch"
        static let brokenContractID = "con-broken"
        static let dummyDate = "2026-12-11"
        static let dummyPath = ".context/entities/node.md"
    }

    private static func makeNode(
        id: String,
        kind: ContextEntityKind,
        layer: ContextArchitectureLayer = .infrastructure,
        sourceFiles: [String] = [],
        testFiles: [String] = [],
        relations: [ContextRelationEdge] = []
    ) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: id,
            kind: kind,
            layer: layer,
            title: id,
            summaryText: id,
            markdownBody: "",
            updatedAt: TestTokens.dummyDate,
            tags: [],
            sourceFiles: sourceFiles,
            missingSourceFiles: [],
            testFiles: testFiles,
            missingTestFiles: [],
            relations: relations,
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: TestTokens.dummyPath,
            relativeDisplayPath: TestTokens.dummyPath
        )
    }

    private static func makeSnapshot() -> ContextGraphSnapshot {
        let contractImplements = makeNode(id: TestTokens.contractImplementsID, kind: .contract)
        let contractUses = makeNode(id: TestTokens.contractUsesID, kind: .contract)
        let otherModule = makeNode(id: TestTokens.moduleOtherID, kind: .module)

        let contextModule = makeNode(
            id: TestTokens.moduleContextID,
            kind: .module,
            sourceFiles: [TestTokens.sourceFileA],
            relations: [
                ContextRelationEdge(
                    kind: .implements,
                    rawTarget: "[[\(TestTokens.contractImplementsID)]]",
                    resolvedNodeID: TestTokens.contractImplementsID,
                    isBroken: false
                ),
                ContextRelationEdge(
                    kind: .uses,
                    rawTarget: "[[\(TestTokens.moduleOtherID)]]",
                    resolvedNodeID: TestTokens.moduleOtherID,
                    isBroken: false
                ),
                ContextRelationEdge(
                    kind: .uses,
                    rawTarget: "[[\(TestTokens.brokenContractID)]]",
                    resolvedNodeID: TestTokens.brokenContractID,
                    isBroken: true
                )
            ]
        )

        let presentationModule = makeNode(
            id: TestTokens.modulePresentationID,
            kind: .module,
            layer: .presentation,
            testFiles: [TestTokens.testFileB],
            relations: [
                ContextRelationEdge(
                    kind: .uses,
                    rawTarget: "[[\(TestTokens.contractUsesID)]]",
                    resolvedNodeID: TestTokens.contractUsesID,
                    isBroken: false
                )
            ]
        )

        let nodes = [contextModule, presentationModule, otherModule, contractImplements, contractUses]
        let nodesByID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        return ContextGraphSnapshot(nodesByID: nodesByID, orderedNodes: nodes)
    }

    @Test
    func `Определяет затронутые модули, контракты IMPLEMENTS и USES, а также testFiles и untracked пути`() {
        let analyzer = ContextGraphDiffImpactAnalyzer()
        let snapshot = Self.makeSnapshot()

        let impact = analyzer.analyze(
            relativePaths: [
                TestTokens.sourceFileANonCanonical,
                TestTokens.testFileB,
                TestTokens.untrackedFile
            ],
            in: snapshot
        )

        #expect(impact.affectedModuleIDs == [
            TestTokens.moduleContextID,
            TestTokens.modulePresentationID
        ])
        #expect(impact.affectedContractIDs == [
            TestTokens.contractImplementsID,
            TestTokens.contractUsesID
        ])
        #expect(impact.untrackedRelativePaths == [TestTokens.untrackedFile])
    }

    @Test
    func `Возвращает .empty для пустого графа или пустого списка путей`() {
        let analyzer = ContextGraphDiffImpactAnalyzer()
        let snapshot = Self.makeSnapshot()

        #expect(analyzer.analyze(relativePaths: [TestTokens.sourceFileA], in: .empty) == .empty)
        #expect(analyzer.analyze(relativePaths: [], in: snapshot) == .empty)
    }
}
