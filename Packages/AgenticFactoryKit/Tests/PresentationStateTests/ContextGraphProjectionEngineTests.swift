// ABOUTME: PresentationStateTests/ContextGraphProjectionEngineTests.swift
// ROLE: Юнит-тесты чистого движка проекции ContextGraphProjectionEngine (линзы, фильтры, Local Focus, скоуп субагентов, живой радар).
// BOUNDARIES: Тестирует исключительно Domain без UI и файлового ввода-вывода.
// CONTEXT: Гарантирует детерминированность и масштабируемость проекций карты контекста от 10 до 1000+ узлов.

@testable import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("ContextGraphProjectionEngine")
struct ContextGraphProjectionEngineTests {
    // MARK: - Хелперы генерации синтетических графов

    private static func makeNode(
        id: String,
        kind: ContextEntityKind = .module,
        treeDepth: Int = 2,
        tokens: Int = 120,
        tags: [String] = ["core"],
        relations: [ContextRelationEdge] = [],
        issues: [ContextValidationIssue] = []
    ) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: id,
            kind: kind,
            layer: .domain,
            title: "Title \(id)",
            summaryText: "Summary for \(id)",
            markdownBody: "",
            updatedAt: "2026-11-20",
            tags: tags,
            sourceFiles: [],
            missingSourceFiles: [],
            treeDepth: treeDepth,
            parentNodeID: nil,
            relations: relations,
            astSymbols: [],
            validationIssues: issues,
            canonicalFilePath: "/tmp/\(id).md",
            relativeDisplayPath: ".context/\(id).md",
            markdownTokens: tokens,
            querySliceTokens: max(10, tokens / 2)
        )
    }

    private static func makeSyntheticSnapshot(nodeCount: Int, untrackedCount: Int = 0) -> ContextGraphSnapshot {
        var nodes: [ContextGraphNodeDescriptor] = []
        nodes.reserveCapacity(nodeCount)

        let rootChildren = (1 ..< min(nodeCount, 4)).map { index in
            ContextRelationEdge(
                kind: .contains,
                rawTarget: "sys-\(index)",
                resolvedNodeID: "sys-\(index)",
                isBroken: false
            )
        }
        nodes.append(
            makeNode(
                id: "graph:index",
                kind: .index,
                treeDepth: 0,
                tokens: 300,
                relations: rootChildren
            )
        )

        for index in 1 ..< nodeCount {
            nodes.append(makeSyntheticNonRootNode(index: index, nodeCount: nodeCount))
        }

        let nodesByID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        let totalTokens = nodes.reduce(0) { $0 + $1.markdownTokens }
        let turnZeroTokens = nodes
            .filter { $0.treeDepth <= ContextGraphTokens.maxTurnZeroTreeDepth && $0.kind.isTurnZeroIndexEligible }
            .reduce(0) { $0 + $1.markdownTokens }

        return ContextGraphSnapshot(
            rootIndexNode: nodes.first,
            nodesByID: nodesByID,
            orderedNodes: nodes,
            untrackedSwiftRelativePaths: (0 ..< untrackedCount).map { "Sources/File\($0).swift" },
            systemPromptIndexTokens: turnZeroTokens,
            indexMarkdownTokens: 300,
            totalMarkdownTokens: totalTokens
        )
    }

    private static func makeSyntheticNonRootNode(index: Int, nodeCount: Int) -> ContextGraphNodeDescriptor {
        let isSystem = index < 4
        let kind: ContextEntityKind = isSystem ? .system : (index % 5 == 0 ? .contract : .module)
        let depth = isSystem ? 1 : (index % 3 == 0 ? 3 : 2)
        var relations: [ContextRelationEdge] = []
        if index + 1 < nodeCount {
            relations.append(
                ContextRelationEdge(
                    kind: isSystem ? .contains : .uses,
                    rawTarget: "node-\(index + 1)",
                    resolvedNodeID: "node-\(index + 1)",
                    isBroken: false
                )
            )
        }
        let issues: [ContextValidationIssue] = index == 5
            ? [ContextValidationIssue(kind: .brokenRelation, severity: .error, message: "Broken edge")]
            : []
        return makeNode(
            id: isSystem ? "sys-\(index)" : "node-\(index)",
            kind: kind,
            treeDepth: depth,
            tokens: 100 + index * 10,
            tags: index % 2 == 0 ? ["alpha"] : ["beta"],
            relations: relations,
            issues: issues
        )
    }

    // MARK: - Тесты

    @Test
    func `Пустой слепок даёт пустую проекцию`() {
        let scene = ContextGraphProjectionEngine.project(snapshot: .empty)
        #expect(scene == .empty)
    }

    @Test
    func `Малый (10), средний (66) и крупный (1050) графы корректно проецируются с LOD-флагом`() {
        let small = ContextGraphProjectionEngine.project(snapshot: Self.makeSyntheticSnapshot(nodeCount: 10))
        #expect(small.visibleNodes.count == 10)
        #expect(!small.shouldFadeLabelsByDefault)

        let medium = ContextGraphProjectionEngine.project(snapshot: Self.makeSyntheticSnapshot(nodeCount: 66))
        #expect(medium.visibleNodes.count == 66)
        #expect(!medium.shouldFadeLabelsByDefault)

        let large = ContextGraphProjectionEngine.project(snapshot: Self.makeSyntheticSnapshot(nodeCount: 1050))
        #expect(large.visibleNodes.count == 1050)
        #expect(large.shouldFadeLabelsByDefault)
    }

    @Test
    func `Local Focus ограничивает подграф 1 и 2 хопами и вычисляет 1-е кольцо соседей`() {
        let n0 = Self.makeNode(
            id: "n0",
            relations: [ContextRelationEdge(kind: .uses, rawTarget: "n1", resolvedNodeID: "n1", isBroken: false)]
        )
        let n1 = Self.makeNode(
            id: "n1",
            relations: [ContextRelationEdge(kind: .uses, rawTarget: "n2", resolvedNodeID: "n2", isBroken: false)]
        )
        let n2 = Self.makeNode(
            id: "n2",
            relations: [ContextRelationEdge(kind: .uses, rawTarget: "n3", resolvedNodeID: "n3", isBroken: false)]
        )
        let n3 = Self.makeNode(id: "n3")
        let snapshot = ContextGraphSnapshot(
            rootIndexNode: n0,
            nodesByID: ["n0": n0, "n1": n1, "n2": n2, "n3": n3],
            orderedNodes: [n0, n1, n2, n3]
        )

        let oneHop = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            localFocus: ContextGraphLocalFocus(centerNodeID: "n0", hops: 1)
        )
        #expect(Set(oneHop.visibleNodes.map(\.id)) == ["n0", "n1"])
        #expect(oneHop.highlightedNeighborIDs(for: "n0") == ["n1"])

        let twoHops = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            localFocus: ContextGraphLocalFocus(centerNodeID: "n0", hops: 2)
        )
        #expect(Set(twoHops.visibleNodes.map(\.id)) == ["n0", "n1", "n2"])
    }

    @Test
    func `Фильтры по поиску, типам, ошибкам и глубине дерева`() {
        let snapshot = Self.makeSyntheticSnapshot(nodeCount: 12, untrackedCount: 2)

        let issuesOnly = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            filter: ContextGraphFilterCriteria(onlyWithIssues: true)
        )
        #expect(issuesOnly.visibleNodes.map(\.id) == ["node-5"])
        #expect(issuesOnly.untrackedFileCount == 2)
        #expect(issuesOnly.totalIssueCount == 1)
        #expect(issuesOnly.hasCriticalErrors)

        let healthyOnly = ContextGraphProjectionEngine.project(
            snapshot: Self.makeSyntheticSnapshot(nodeCount: 4)
        )
        #expect(!healthyOnly.hasCriticalErrors)

        let depthOne = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            filter: ContextGraphFilterCriteria(maxTreeDepth: 1)
        )
        #expect(depthOne.visibleNodes.count == snapshot.orderedNodes.count)
        #expect(depthOne.visibleNodes.filter { $0.node.treeDepth <= 1 }.allSatisfy { !$0.isDimmed })
        #expect(depthOne.visibleNodes.filter { $0.node.treeDepth > 1 }.allSatisfy { $0.isDimmed })

        let allDepths = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            filter: ContextGraphFilterCriteria(maxTreeDepth: nil)
        )
        #expect(allDepths.visibleNodes.allSatisfy { !$0.isDimmed })

        let searchContracts = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            filter: ContextGraphFilterCriteria(
                searchQuery: "node-10",
                includedKinds: [.contract]
            )
        )
        #expect(searchContracts.visibleNodes.map(\.id) == ["node-10"])
    }

    @Test
    func `Скоуп субагента подсвечивает рекомендуемые/прочитанные узлы и затемняет остальные`() {
        let snapshot = Self.makeSyntheticSnapshot(nodeCount: 10)
        let subagent = AgentInstanceID(roleSlug: "explorer")
        let workingContext = SubagentWorkingContextSnapshot(
            activeBrief: "Inspect node-4",
            recommendedNodeIDs: ["node-4"],
            queriedNodeIDs: ["node-6"]
        )
        let roleSpec = SystemHarnessAgentRoleSpec(
            id: "system.harness.role.explorer",
            roleSlug: "explorer",
            displayName: "Explorer",
            department: .researchAndDiscovery,
            summary: "Explores context",
            promptTemplateName: "explorer",
            allowedToolKinds: [.queryContext],
            includesContextGraphIndex: false,
            maxContextGraphDepth: 2
        )

        let scene = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            filter: ContextGraphFilterCriteria(scopedActorTag: subagent),
            subagentContexts: [subagent: workingContext],
            roleSpecsByTag: [subagent: roleSpec]
        )

        let inScopeIDs = Set(scene.visibleNodes.filter(\.isInActorScope).map(\.id))
        let dimmedIDs = Set(scene.visibleNodes.filter(\.isDimmed).map(\.id))
        #expect(inScopeIDs == ["node-4", "node-6"])
        #expect(!dimmedIDs.contains("node-4"))
        #expect(dimmedIDs.contains("node-7"))
    }

    @Test
    func `Линза Tokens и живой радар query_context корректно считают веса и тепловой след`() {
        let snapshot = Self.makeSyntheticSnapshot(nodeCount: 10, untrackedCount: 1)
        var live = ContextGraphLiveActivityState.idle
        live.recordAccess(nodeID: "node-4", actorTag: .defaultRoot, fromSourceNodeID: "sys-1")

        let tokenScene = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            lens: .tokens,
            liveActivity: live
        )
        #expect(tokenScene.turnZeroTokenBudget == snapshot.systemPromptIndexTokens)
        #expect(tokenScene.totalTokenBudget == snapshot.totalMarkdownTokens)

        let node4 = tokenScene.visibleNodes.first { $0.id == "node-4" }
        #expect(node4?.isPulsing == true)
        #expect((node4?.heatLevel ?? 0) > 0)
        #expect(node4?.lastAccessedBy == .defaultRoot)

        live.clearActivePulse(nodeID: "node-4")
        let cooledScene = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            lens: .healthAndLive,
            liveActivity: live
        )
        let cooledNode4 = cooledScene.visibleNodes.first { $0.id == "node-4" }
        #expect(cooledNode4?.isPulsing == false)
        #expect((cooledNode4?.heatLevel ?? 0) > 0)
    }

    @Test
    func `Линза Architecture задаёт строгую монотонную шкалу радиусов по treeDepth независимо от degree`() {
        let d0 = Self.makeNode(id: "d0", kind: .index, treeDepth: 0)
        let d1 = Self.makeNode(id: "d1", kind: .system, treeDepth: 1)
        let d2 = Self.makeNode(id: "d2", kind: .module, treeDepth: 2)
        let d3 = Self.makeNode(id: "d3", kind: .contract, treeDepth: 3)
        let d4 = Self.makeNode(
            id: "d4",
            kind: .workflow,
            treeDepth: 4,
            relations: [
                ContextRelationEdge(kind: .uses, rawTarget: "d0", resolvedNodeID: "d0", isBroken: false),
                ContextRelationEdge(kind: .uses, rawTarget: "d1", resolvedNodeID: "d1", isBroken: false),
                ContextRelationEdge(kind: .uses, rawTarget: "d2", resolvedNodeID: "d2", isBroken: false),
                ContextRelationEdge(kind: .uses, rawTarget: "d3", resolvedNodeID: "d3", isBroken: false),
            ]
        )
        let d5 = Self.makeNode(id: "d5", kind: .decision, treeDepth: 5)

        let nodes = [d0, d1, d2, d3, d4, d5]
        let snapshot = ContextGraphSnapshot(
            rootIndexNode: d0,
            nodesByID: Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) }),
            orderedNodes: nodes
        )

        let scene = ContextGraphProjectionEngine.project(snapshot: snapshot, lens: .architecture)
        let radiiByID = Dictionary(uniqueKeysWithValues: scene.visibleNodes.map { ($0.id, $0.normalizedRadius) })

        let r0 = radiiByID["d0"] ?? 0
        let r1 = radiiByID["d1"] ?? 0
        let r2 = radiiByID["d2"] ?? 0
        let r3 = radiiByID["d3"] ?? 0
        let r4 = radiiByID["d4"] ?? 0
        let r5 = radiiByID["d5"] ?? 0

        #expect(r0 > r1)
        #expect(r1 > r2)
        #expect(r2 > r3)
        #expect(r3 > r4)
        #expect(r4 == r5)
    }

    @Test
    func `hasPopoverFiltersActive учитывает только поиск, типы и актора, в отличие от isActive`() {
        let defaultFilter = ContextGraphFilterCriteria.default
        #expect(defaultFilter.maxTreeDepth == ContextGraphFilterCriteria.defaultMaxTreeDepth)
        #expect(!defaultFilter.isActive)
        #expect(!defaultFilter.hasPopoverFiltersActive)

        let issuesOnly = ContextGraphFilterCriteria(onlyWithIssues: true)
        #expect(issuesOnly.isActive)
        #expect(!issuesOnly.hasPopoverFiltersActive)

        let depthLimited = ContextGraphFilterCriteria(maxTreeDepth: 2)
        #expect(depthLimited.isActive)
        #expect(!depthLimited.hasPopoverFiltersActive)

        let allDepths = ContextGraphFilterCriteria(maxTreeDepth: nil)
        #expect(allDepths.isActive)
        #expect(!allDepths.hasPopoverFiltersActive)

        let searchFilter = ContextGraphFilterCriteria(searchQuery: "Engine")
        #expect(searchFilter.isActive)
        #expect(searchFilter.hasPopoverFiltersActive)

        let kindsFilter = ContextGraphFilterCriteria(includedKinds: [.module])
        #expect(kindsFilter.isActive)
        #expect(kindsFilter.hasPopoverFiltersActive)

        let actorFilter = ContextGraphFilterCriteria(scopedActorTag: .defaultRoot)
        #expect(actorFilter.isActive)
        #expect(actorFilter.hasPopoverFiltersActive)
    }
}
