//
//  QueryContextToolAndTreeTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты Swift Testing для WorkspaceContextTileTreeBuilder (AC-4, AC-5), SystemHarnessPromptCompiler (AC-6) и QueryContextToolExecutor (AC-7) (SRP / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("QueryContext Tool, Prompt Compiler & Context Tree Tests (AC-4..AC-7)", .serialized)
struct QueryContextToolAndTreeTests {
    private enum TestTokens {
        static let callID = "call-ctx-1"
        static let emptyJSON = "{}"
        static let nodeQueryJSON = "{\"node_id\": \"module:core-runtime\", \"depth\": 1, \"include_ast\": true}"
        static let contractQueryJSON = "{\"node_id\": \"contract:core-runtime\", \"depth\": 2, \"include_ast\": true}"
        static let stemQueryJSON = "{\"node_id\": \"mod-core-runtime\"}"
        static let missingQueryJSON = "{\"node_id\": \"nonexistent-node\"}"
        static let neighborNodeTag = "<neighbor_node id="

        static let rootID = "graph:index", rootStem = "index", rootTitle = "index.md"
        static let modID = "module:core-runtime", modStem = "mod-core-runtime", modTitle = "Core Runtime"
        static let conID = "contract:core-runtime", conStem = "con-core-runtime", conTitle = "Core Contract"
        static let decID = "decision:tech-stack", decStem = "dec-tech-stack", decTitle = "Tech Stack"
        static let modSource = "Core/Runtime/Kernel.swift", conSource = "Domain/KernelContracts.swift"
        static let untrackedSource = "Scratch/Test.swift", unindexedID = "orphan:node"
        static let symbolName = "KernelEngine", conformance = "Sendable"
        static let missingMessage = "Missing file", notFoundPrefix = "Context node not found"
        static let rootAttribute = "root=\"graph:index\""
        static let modRootAttr = "root=\"module:core-runtime\""
    }

    private static func makeSampleSnapshot() -> ContextGraphSnapshot {
        let astSymbol = SwiftASTSymbolDescriptor(
            kind: .structDecl, name: TestTokens.symbolName, inheritanceTypes: [TestTokens.conformance],
            relativeFilePath: TestTokens.modSource, lineNumber: 10
        )
        let rootNode = ContextGraphNodeDescriptor(
            id: TestTokens.rootID, fileStem: TestTokens.rootStem, kind: .index, layer: .crossCutting,
            title: TestTokens.rootTitle, summaryText: "Root", markdownBody: "# Root", updatedAt: "2026-11-07",
            tags: [], sourceFiles: [], missingSourceFiles: [], relations: [], astSymbols: [],
            validationIssues: [ContextValidationIssue(kind: .indexDrift, severity: .warning, message: "Drift")],
            canonicalFilePath: "/tmp/index.md", relativeDisplayPath: ".context/index.md"
        )
        let modNode = ContextGraphNodeDescriptor(
            id: TestTokens.modID, fileStem: TestTokens.modStem, kind: .module, layer: .core,
            title: TestTokens.modTitle, summaryText: "Mod", markdownBody: "# Mod", updatedAt: "2026-11-07",
            tags: [], sourceFiles: [TestTokens.modSource], missingSourceFiles: [],
            relations: [ContextRelationEdge(kind: .exposes, rawTarget: TestTokens.conID, resolvedNodeID: TestTokens.conID, isBroken: false)],
            astSymbols: [astSymbol], validationIssues: [],
            canonicalFilePath: "/tmp/mod.md", relativeDisplayPath: ".context/entities/modules/mod.md"
        )
        let conNode = ContextGraphNodeDescriptor(
            id: TestTokens.conID, fileStem: TestTokens.conStem, kind: .contract, layer: .core,
            title: TestTokens.conTitle, summaryText: "Con", markdownBody: "# Con", updatedAt: "2026-11-07",
            tags: [], sourceFiles: [TestTokens.conSource], missingSourceFiles: [TestTokens.conSource],
            relations: [ContextRelationEdge(kind: .implements, rawTarget: TestTokens.modID, resolvedNodeID: TestTokens.modID, isBroken: false)],
            astSymbols: [], validationIssues: [ContextValidationIssue(kind: .missingSourceFile, severity: .error, message: TestTokens.missingMessage)],
            canonicalFilePath: "/tmp/con.md", relativeDisplayPath: ".context/entities/contracts/con.md"
        )
        let decNode = ContextGraphNodeDescriptor(
            id: TestTokens.decID, fileStem: TestTokens.decStem, kind: .decision, layer: .crossCutting,
            title: TestTokens.decTitle, summaryText: "Dec", markdownBody: "# Dec", updatedAt: "2026-11-07",
            tags: [], sourceFiles: [], missingSourceFiles: [], relations: [], astSymbols: [], validationIssues: [],
            canonicalFilePath: "/tmp/dec.md", relativeDisplayPath: ".context/entities/decisions/dec.md"
        )
        return ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [TestTokens.modID: modNode, TestTokens.conID: conNode, TestTokens.decID: decNode],
            orderedNodes: [modNode, conNode, decNode],
            untrackedSwiftRelativePaths: [TestTokens.untrackedSource],
            unindexedNodeIDs: [TestTokens.unindexedID],
            techStack: [TechStackItemDescriptor(id: "swiftui", name: "SwiftUI", category: .uiFramework, evidenceSummary: "import SwiftUI")]
        )
    }

    @Test("AC-4, AC-5: Context tile tree builds 3-level hierarchy without duplicates")
    func builds3LevelTreeWithoutDuplicates() {
        #expect(WorkspaceContextTileTreeBuilder.makeContextTiles(from: .empty).isEmpty)
        let snapshot = Self.makeSampleSnapshot()
        let tiles = WorkspaceContextTileTreeBuilder.makeContextTiles(from: snapshot)

        #expect(tiles.count == 4)
        #expect(Set(tiles.map(\.id)).count == tiles.count)

        #expect(tiles[0].id == TestTokens.rootID && tiles[0].indentationLevel == 0 && tiles[0].pinMode == .pinnedLocked)
        #expect(tiles[0].topAccessory == .status(.warning) && tiles[0].tags.count == 5)
        #expect(tiles[0].tags.contains { $0.category == .tokens })
        #expect(tiles[0].infoTooltip?.contains("Tech Stack: SwiftUI") == true)
        #expect(tiles[0].infoTooltip?.contains("Token Weight Audit:") == true)

        #expect(tiles[1].id == TestTokens.modID && tiles[1].indentationLevel == 1)
        #expect(tiles[1].topAccessory == .icon(systemName: AppSymbols.checkmark))

        #expect(tiles[2].id == TestTokens.conID && tiles[2].indentationLevel == 2)
        #expect(tiles[2].topAccessory == .status(.error))

        #expect(tiles[3].id == TestTokens.decID && tiles[3].indentationLevel == 1)
    }

    @Test("AC-6: Prompt compiler injects <context_graph_index> when non-empty")
    func injectsContextGraphIndexIntoSystemPrompt() {
        let snapshot = Self.makeSampleSnapshot()
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let builder = HarnessSystemPromptBuilder()

        let withGraph = builder.build(manifest: manifest, harnessCatalog: .empty, disabledHarnessIDs: [], contextGraph: snapshot)
        #expect(withGraph.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(withGraph.systemPrompt.contains(SystemHarnessTokens.contextIndexTOCInstruction))
        #expect(withGraph.systemPrompt.contains(TechStackTokens.xmlTechStackSummaryPrefix))
        #expect(withGraph.systemPrompt.contains(TestTokens.modID))
        #expect(withGraph.systemPrompt.contains("status=\"OK\"") && withGraph.systemPrompt.contains("status=\"ERROR\""))

        let emptyGraph = builder.build(manifest: manifest, harnessCatalog: .empty, disabledHarnessIDs: [], contextGraph: .empty)
        #expect(!emptyGraph.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
    }

    @Test("AC-7: QueryContextToolExecutor handles index and node slice queries")
    func executesQueryContextToolQueries() async {
        let snapshot = Self.makeSampleSnapshot()
        let context = AgentToolExecutionContext(
            workspaceAuthority: SandboxTestSupport.makeProjectAuthority(rootURL: URL(fileURLWithPath: "/tmp")),
            contextGraphSnapshot: snapshot
        )
        let executor = QueryContextToolExecutor()

        let indexResult = await executor.execute(callID: TestTokens.callID, argumentsJSON: TestTokens.emptyJSON, context: context)
        #expect(!indexResult.isError && indexResult.content.contains(TestTokens.rootAttribute))
        #expect(indexResult.content.contains(TechStackTokens.xmlTechStackOpenTag))
        #expect(indexResult.content.contains(TestTokens.untrackedSource) && indexResult.content.contains(TestTokens.unindexedID))

        let nodeResult = await executor.execute(callID: TestTokens.callID, argumentsJSON: TestTokens.nodeQueryJSON, context: context)
        #expect(!nodeResult.isError && nodeResult.content.contains(TestTokens.symbolName))
        #expect(nodeResult.content.contains(TestTokens.conID))
        #expect(nodeResult.content.contains(TestTokens.neighborNodeTag))
        #expect(!nodeResult.content.contains("# Con"))

        // Запрос узла контракта автоматически подтягивает AST-символы связанного модуля и сжимает соседей в 1-строчные <neighbor_node>
        let contractResult = await executor.execute(callID: TestTokens.callID, argumentsJSON: TestTokens.contractQueryJSON, context: context)
        #expect(!contractResult.isError)
        #expect(contractResult.content.contains(TestTokens.symbolName))
        #expect(contractResult.content.contains(TestTokens.modSource))
        #expect(contractResult.content.contains(TestTokens.neighborNodeTag))
        #expect(!contractResult.content.contains("# Mod"))

        let stemResult = await executor.execute(callID: TestTokens.callID, argumentsJSON: TestTokens.stemQueryJSON, context: context)
        #expect(!stemResult.isError && stemResult.content.contains(TestTokens.modRootAttr))

        let errResult = await executor.execute(callID: TestTokens.callID, argumentsJSON: TestTokens.missingQueryJSON, context: context)
        #expect(errResult.isError && errResult.content.contains(TestTokens.notFoundPrefix))
    }
}
