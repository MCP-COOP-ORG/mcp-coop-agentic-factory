// ABOUTME: EngineContextTests/ContextGraphEdgeCasesAndTokenTests.swift
// ROLE: Модульные тесты граничных случаев ContextGraphNodeParser, ContextGraphTokenEstimator, Parent-Hub Guard и TechStackManifestDependencyExtractor.
// BOUNDARIES: Тестирует чистые in-memory алгоритмы EngineContext без изменения файлов репозитория.
// CONTEXT: Расширяет покрытие парсера графа, оценки токенов и валидации инвариантов в EngineContextTests.

import Domain
import EngineContext
import Foundation
import Testing

@Suite("EngineContext Parser, Token Estimator & Integrity Edge Cases")
struct ContextGraphEdgeCasesAndTokenTests {
    private enum Fixtures {
        static let invalidStatusYAML = """
        ---
        id: "mod:invalid"
        entityType: "Module"
        layer: "Domain"
        title: "Invalid Status Node"
        status: "unknown_status"
        ---
        Body text.
        """

        static let validModuleYAML = """
        ---
        id: "mod:sample"
        entityType: "Module"
        layer: "Domain"
        title: "Sample Module"
        summary: "Compact module summary"
        status: "active"
        tags: ["core", "contracts"]
        unit: "Domain"
        execution: "nonisolated"
        visibility: "package"
        constraints: ["<= 500 lines"]
        allowed_deps: ["CommonFoundation"]
        source_files:
          - "Sources/Domain/Sample.swift"
        relations:
          - type: "USES"
            target: "[[con-sample]]"
        ---
        Architectural role body.
        """
    }

    @Test
    func `ContextGraphScannerTokens estimates byte counts deterministically with zero and min-one bounds`() {
        #expect(ContextGraphScannerTokens.estimateTokens(forByteCount: 0) == 0)
        #expect(ContextGraphScannerTokens.estimateTokens(forByteCount: -10) == 0)
        #expect(ContextGraphScannerTokens.estimateTokens(forByteCount: 1) == 1)
        #expect(ContextGraphScannerTokens.estimateTokens(forByteCount: 4) == 1)
        #expect(ContextGraphScannerTokens.estimateTokens(forByteCount: 5) == 2)
        #expect(ContextGraphScannerTokens.estimateTokens(forByteCount: 400) == 100)
    }

    @Test
    func `ContextGraphNodeParser rejects missing frontmatter, invalid status, and extracts boundary passport`() {
        let parser = ContextGraphNodeParser()

        #expect(parser.parseNodeContent(
            "# No frontmatter here",
            fileStem: "mod-bad",
            canonicalFilePath: "/tmp/mod-bad.md",
            relativeDisplayPath: ".context/entities/modules/mod-bad.md"
        ) == nil)
        #expect(parser.parseNodeContent(
            Fixtures.invalidStatusYAML,
            fileStem: "mod-invalid",
            canonicalFilePath: "/tmp/mod-invalid.md",
            relativeDisplayPath: ".context/entities/modules/mod-invalid.md"
        ) == nil)

        let parsed = parser.parseNodeContent(
            Fixtures.validModuleYAML,
            fileStem: "mod-sample",
            canonicalFilePath: "/tmp/mod-sample.md",
            relativeDisplayPath: ".context/entities/modules/mod-sample.md"
        )
        #expect(parsed?.id == "mod:sample")
        #expect(parsed?.boundary?.unit == "Domain")
        #expect(parsed?.boundary?.allowedDeps == ["CommonFoundation"])
        #expect(parsed?.sourceFiles == ["Sources/Domain/Sample.swift"])
        #expect(parsed?.rawRelations.count == 1)
        #expect(parsed?.rawRelations.first?.kind == .uses)
        #expect(parsed?.rawRelations.first?.hasWikilinkBrackets == true)
    }

    @Test
    func `ContextGraphTokenEstimator Parent-Hub Traversal Guard blocks upward climb from module to parent system`() {
        let (modA, snapshot) = makeParentHubFixture()

        let fromModA = ContextGraphTokenEstimator.collectReachableNodes(
            seeds: [modA],
            maxDepth: 2,
            snapshot: snapshot
        )
        let idsFromModA = Set(fromModA.map(\.id))
        #expect(idsFromModA.contains("mod:a"))
        #expect(idsFromModA.contains("con:port"))
        #expect(idsFromModA.contains("mod:b"))
        #expect(!idsFromModA.contains("sys:engine"))

        let sliceXML = ContextGraphTokenEstimator.formatSliceXML(
            target: modA,
            snapshot: snapshot,
            depth: 1,
            includeAST: false
        )
        #expect(sliceXML.contains("mod:a"))
        #expect(sliceXML.contains("con:port"))
        #expect(!sliceXML.contains("sys:engine"))
    }

    @Test
    func `TechStackManifestDependencyExtractor handles Package.resolved v1, malformed JSON, and precedence`() {
        let v1Resolved = """
        {
          "object": {
            "pins": [
              {
                "package": "SwiftTerm",
                "repositoryURL": "https://github.com/migueldeicaza/SwiftTerm.git",
                "state": { "version": "1.2.5" }
              }
            ]
          },
          "version": 1
        }
        """
        let packageJSON = """
        {
          "dependencies": {
            "swiftterm": "^0.1.0",
            "vite": "^6.0.0"
          },
          "devDependencies": {
            "typescript": "5.8.0"
          }
        }
        """
        let discovered = TechStackManifestDependencyExtractor.extractPackages(from: [
            "Package.resolved": v1Resolved,
            "package.json": packageJSON,
            "broken/package.json": "{not valid json"
        ])

        let byID = Dictionary(uniqueKeysWithValues: discovered.map { ($0.id, $0) })
        #expect(byID["swiftterm"]?.version == "1.2.5")
        #expect(byID["swiftterm"]?.sourceFileName == "Package.resolved")
        #expect(byID["vite"]?.version == "^6.0.0")
        #expect(byID["typescript"]?.version == "5.8.0")
    }

    private func makeParentHubFixture() -> (modA: ContextGraphNodeDescriptor, snapshot: ContextGraphSnapshot) {
        let systemNode = makeDescriptor(
            id: "sys:engine",
            kind: .system,
            treeDepth: 1,
            relations: [
                ContextRelationEdge(kind: .contains, rawTarget: "mod-a", resolvedNodeID: "mod:a", isBroken: false),
                ContextRelationEdge(kind: .contains, rawTarget: "mod-b", resolvedNodeID: "mod:b", isBroken: false)
            ]
        )
        let contractNode = makeDescriptor(id: "con:port", kind: .contract, treeDepth: 3, relations: [])
        let modA = makeDescriptor(
            id: "mod:a",
            kind: .module,
            treeDepth: 2,
            relations: [
                ContextRelationEdge(kind: .contains, rawTarget: "con-port", resolvedNodeID: "con:port", isBroken: false)
            ]
        )
        let modB = makeDescriptor(
            id: "mod:b",
            kind: .module,
            treeDepth: 2,
            relations: [
                ContextRelationEdge(kind: .uses, rawTarget: "con-port", resolvedNodeID: "con:port", isBroken: false)
            ]
        )
        let snapshot = ContextGraphSnapshot(
            rootIndexNode: nil,
            nodesByID: [systemNode.id: systemNode, modA.id: modA, modB.id: modB, contractNode.id: contractNode],
            orderedNodes: [systemNode, modA, modB, contractNode]
        )
        return (modA, snapshot)
    }

    private func makeDescriptor(
        id: String,
        kind: ContextEntityKind,
        treeDepth: Int,
        relations: [ContextRelationEdge]
    ) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: id.replacingOccurrences(of: ":", with: "-"),
            kind: kind,
            layer: .infrastructure,
            title: id,
            summaryText: "Summary for \(id)",
            markdownBody: "Body",
            updatedAt: "2026-11-30",
            tags: ["engine"],
            sourceFiles: [],
            missingSourceFiles: [],
            treeDepth: treeDepth,
            relations: relations,
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/\(id).md",
            relativeDisplayPath: ".context/\(id).md"
        )
    }
}
