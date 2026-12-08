// ABOUTME: DomainTests/CatalogsAndRoutingTests.swift
// ROLE: Модульные тесты каталога моделей LLM, фолбэков Think/Decide/Execute, связывания харнеса и стейта плиток.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой ввод-вывод.
// CONTEXT: .context/entities/modules/mod-domain.md

import Domain
import Foundation
import Testing

@Suite("LLMModelCatalogConfiguration & Fallback Chains")
struct LLMModelCatalogConfigurationTests {
    private func makeModel(
        id: UUID = UUID(),
        title: String,
        tag: AgentModelModuleKind,
        isDefault: Bool = false
    ) -> LLMModelDescriptor {
        LLMModelDescriptor(
            id: id,
            title: title,
            provider: "OpenRouter",
            modelIdentifier: "openrouter/\(title.lowercased())",
            recommendedTag: tag,
            isDefault: isDefault
        )
    }

    @Test
    func `Определяет глобальную дефолтную модель и профильные модели по тегам`() {
        let thkModel = makeModel(title: "Claude 3.7", tag: .thinking, isDefault: true)
        let decModel = makeModel(title: "Gemini 2.5 Flash", tag: .decision)
        let excModel = makeModel(title: "Claude Sonnet", tag: .execution)

        let config = LLMModelCatalogConfiguration(models: [thkModel, decModel, excModel])

        #expect(config.defaultModel?.id == thkModel.id)
        #expect(config.profileModels(for: .thinking).map(\.id) == [thkModel.id])
        #expect(config.profileModels(for: .decision).map(\.id) == [decModel.id])
        #expect(config.profileModels(for: .execution).map(\.id) == [excModel.id])
    }

    @Test
    func `Дочерний агент наследует цепочку выполнения Execute от корневого координатора`() {
        let mainExec = makeModel(title: "Main Executor", tag: .execution)
        let config = LLMModelCatalogConfiguration(
            models: [mainExec],
            moduleChainsByAgent: [
                AgentInstanceID.defaultRoot.code: [
                    AgentModelModuleKind.execution.rawValue: [mainExec.id]
                ]
            ]
        )

        let childAgentID = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        let resolved = config.resolvedActiveChain(for: childAgentID, module: .execution)
        #expect(resolved.count == 1)
        #expect(resolved.first?.id == mainExec.id)
    }

    @Test
    func `Пользовательская цепочка агента переопределяет дефолтное наследование`() {
        let defaultModel = makeModel(title: "Default Model", tag: .thinking, isDefault: true)
        let customModel = makeModel(title: "Custom Agent Model", tag: .execution)

        let childAgentID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let config = LLMModelCatalogConfiguration(
            models: [defaultModel, customModel],
            moduleChainsByAgent: [
                childAgentID.code: [
                    AgentModelModuleKind.execution.rawValue: [customModel.id]
                ]
            ]
        )

        let resolved = config.resolvedActiveChain(for: childAgentID, module: .execution)
        #expect(resolved.map(\.id) == [customModel.id])
    }
}

@Suite("HarnessCatalogSnapshot & Bindings Synchronization")
struct HarnessCatalogSnapshotTests {
    private func makeEntity(
        id: String,
        kind: HarnessEntityKind,
        title: String
    ) -> HarnessEntityDescriptor {
        let payload: HarnessEntityPayload = switch kind {
        case .rule:
            .rule(sectionCount: 1, estimatedTokens: 50, sectionHeadings: ["Overview"])
        case .skill:
            .skill(description: title, scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: [])
        case .hookEvent:
            .hookEvent(event: .preToolUse, groupName: "default", commands: ["echo"], matchers: ["*"], timeouts: [30])
        case .mcpServer:
            .mcpServer(transport: .stdio(command: "node", args: ["server.js"]), envKeys: [])
        }
        return HarnessEntityDescriptor(
            id: id,
            kind: kind,
            scope: .local,
            pluginName: nil,
            title: title,
            sourceDisplayPath: title,
            canonicalFilePath: "/workspace/\(title)",
            payload: payload
        )
    }

    @Test
    func `Группирует сущности по 4 категориям и фильтрует отключённые ID`() {
        let rule1 = makeEntity(id: "r1", kind: .rule, title: "Rules/CodeStyle")
        let rule2 = makeEntity(id: "r2", kind: .rule, title: "Rules/Testing")
        let skill = makeEntity(id: "s1", kind: .skill, title: "Skills/Swift")
        let hook = makeEntity(id: "h1", kind: .hookEvent, title: "Hooks/PreToolUse")
        let mcp = makeEntity(id: "m1", kind: .mcpServer, title: "MCP/Postgres")

        let snapshot = HarnessCatalogSnapshot(items: [rule1, rule2, skill, hook, mcp])

        #expect(snapshot.rules.count == 2)
        #expect(snapshot.skills.count == 1)
        #expect(snapshot.hooks.count == 1)
        #expect(snapshot.mcpServers.count == 1)

        let resolved = snapshot.resolvedBoundNames(excluding: Set(["r2", "m1"]))
        #expect(resolved.rules.count == 1)
        #expect(resolved.skills.count == 1)
        #expect(resolved.hooks.count == 1)
        #expect(resolved.mcpServers.isEmpty)
    }

    @Test
    func `Синхронизирует привязки сущностей харнеса в каталоге агентов`() {
        let manifest = AgentManifestDescriptor(
            id: AgentInstanceID.defaultRoot.id,
            actorTag: .defaultRoot,
            name: "Coordinator",
            description: "Root Coordinator",
            systemPrompt: "Base prompt"
        )
        var catalog = AgentCatalogConfiguration(agents: [manifest])

        let skill = makeEntity(id: "skill_1", kind: .skill, title: "SwiftSkill")
        let rule = makeEntity(id: "rule_1", kind: .rule, title: "SwiftRule")
        let snapshot = HarnessCatalogSnapshot(items: [skill, rule])

        catalog.applyHarnessBindings(from: snapshot, disabledHarnessIDs: Set(["rule_1"]))

        let updated = catalog.manifest(for: .defaultRoot)
        #expect(updated?.boundSkills == ["SwiftSkill"])
        #expect(updated?.boundRules.isEmpty == true)
        #expect(updated?.disabledHarnessIDs == ["rule_1"])
    }
}

@Suite("ContextGraphSnapshot & Query Resolution")
struct ContextGraphSnapshotTests {
    @Test
    func `Разрешает узел контекста по ID, fileStem или названию`() {
        let node = ContextGraphNodeDescriptor(
            id: "mod-domain",
            fileStem: "mod-domain",
            kind: .module,
            layer: .domain,
            title: "Domain Core",
            summaryText: "Business logic models",
            markdownBody: "# Domain",
            updatedAt: "2026-11-14",
            tags: ["core"],
            sourceFiles: ["Packages/AgenticFactoryKit/Sources/Domain"],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/workspace/.context/modules/mod-domain.md",
            relativeDisplayPath: ".context/modules/mod-domain.md"
        )

        let snapshot = ContextGraphSnapshot(
            nodesByID: [node.id: node],
            orderedNodes: [node]
        )

        #expect(snapshot.resolveNode(matching: "mod-domain")?.id == node.id)
        #expect(snapshot.resolveNode(matching: "MOD-DOMAIN")?.id == node.id)
        #expect(snapshot.resolveNode(matching: "nonexistent") == nil)
    }

    @Test
    func `Определяет наихудший статус валидации узла контекста и фильтрует карту Хода 0 (treeDepth <= 2)`() {
        let cleanNode = ContextGraphNodeDescriptor(
            id: "sys:engine", fileStem: "sys-engine", kind: .system, layer: .infrastructure,
            title: "Engine", summaryText: "Headless runtime", markdownBody: "", updatedAt: "",
            tags: [], sourceFiles: [], missingSourceFiles: [], treeDepth: 1, relations: [],
            astSymbols: [], validationIssues: [], canonicalFilePath: "", relativeDisplayPath: ""
        )
        #expect(cleanNode.worstValidationStatus == nil)

        let warnIssue = ContextValidationIssue(kind: .untrackedProjectFile, severity: .warning, message: "Untracked")
        let warnNode = ContextGraphNodeDescriptor(
            id: "mod:engine.sub", fileStem: "mod-engine-sub", kind: .module, layer: .infrastructure,
            title: "Leaf Submodule", summaryText: "", markdownBody: "", updatedAt: "",
            tags: [], sourceFiles: [], missingSourceFiles: [], treeDepth: 3, relations: [],
            astSymbols: [], validationIssues: [warnIssue], canonicalFilePath: "", relativeDisplayPath: ""
        )
        #expect(warnNode.worstValidationStatus == .warning)

        let errIssue = ContextValidationIssue(kind: .missingFile, severity: .error, message: "Missing")
        let errorNode = ContextGraphNodeDescriptor(
            id: "con:sample", fileStem: "con-sample", kind: .contract, layer: .domain,
            title: "Contract", summaryText: "", markdownBody: "", updatedAt: "",
            tags: [], sourceFiles: [], missingSourceFiles: [], treeDepth: 2, relations: [],
            astSymbols: [], validationIssues: [warnIssue, errIssue], canonicalFilePath: "", relativeDisplayPath: ""
        )
        #expect(errorNode.worstValidationStatus == .error)

        let snap = ContextGraphSnapshot(
            nodesByID: [cleanNode.id: cleanNode, warnNode.id: warnNode, errorNode.id: errorNode],
            orderedNodes: [cleanNode, warnNode, errorNode]
        )
        let xml = snap.systemPromptIndexXMLBlock(tocInstruction: "<!-- TOC -->")
        #expect(xml.contains("id=\"sys:engine\""))
        #expect(!xml.contains("id=\"mod:engine.sub\""))
        #expect(!xml.contains("id=\"con:sample\""))
        #expect(ContextRelationKind.contains.allowsEdge(from: .module, to: .contract))
        #expect(!ContextRelationKind.uses.allowsEdge(from: .contract, to: .module))
    }
}

@Suite("InfoTileListState Management")
struct InfoTileListStateTests {
    private func makeTile(id: String, isPinned: Bool = false, isActive: Bool = false) -> InfoTileEntity {
        InfoTileEntity(
            id: id,
            title: "Tile \(id)",
            pinMode: .configurable(isPinned: isPinned),
            isActive: isActive
        )
    }

    @Test
    func `Инициализирует список плиток и выбирает первый элемент по умолчанию`() {
        let tileA = makeTile(id: "A")
        let tileB = makeTile(id: "B")
        let state = InfoTileListState(items: [tileA, tileB])

        #expect(state.selectedID == "A")
        #expect(state.selectedItem?.id == "A")
        #expect(state.items.count == 2)
    }

    @Test
    func `Выбирает плитку по ID через select`() {
        let tileA = makeTile(id: "A")
        let tileB = makeTile(id: "B")
        var state = InfoTileListState(items: [tileA, tileB])

        state.select("B")
        #expect(state.selectedID == "B")
        #expect(state.selectedItem?.id == "B")

        state.select("nonexistent")
        #expect(state.selectedID == "B")
    }

    @Test
    func `Переключает пин-режим плитки и нормализует зоны (закреплённые вверху)`() {
        let tileA = makeTile(id: "A", isPinned: false)
        let tileB = makeTile(id: "B", isPinned: false)
        var state = InfoTileListState(items: [tileA, tileB])

        state.togglePin(for: "B")
        #expect(state.items.first?.id == "B")
        #expect(state.items.first?.pinMode.isPinned == true)
        #expect(state.items.last?.id == "A")
    }

    @Test
    func `Устанавливает активность плитки и поднимает её наверх своей зоны`() {
        let tileA = makeTile(id: "A", isActive: false)
        let tileB = makeTile(id: "B", isActive: false)
        var state = InfoTileListState(items: [tileA, tileB])

        state.setActivity(for: "B", isActive: true)
        #expect(state.items.first?.id == "B")
        #expect(state.items.first?.isActive == true)
    }

    @Test
    func `applyingSessionOverrides изолирует сессионные цепочки от глобальных и уважает пустой слот`() {
        let hydrogen = LLMModelDescriptor(
            title: "Gemini 4 Hydrogen",
            provider: "Google Gemini",
            modelIdentifier: "gemini-4-hydrogen",
            recommendedTag: .thinking
        )
        let gemma = LLMModelDescriptor(
            title: "Gemma 4 31B",
            provider: "Google Gemini",
            modelIdentifier: "gemma-4-31b-it",
            recommendedTag: .thinking,
            isDefault: true
        )
        let globalCatalog = LLMModelCatalogConfiguration(
            models: [hydrogen, gemma],
            moduleChainsByAgent: [
                AgentInstanceID.defaultRoot.code: [AgentModelModuleKind.thinking.rawValue: [gemma.id]]
            ]
        )

        // Без сессионных переопределений игнорирует устаревшую глобальную цепочку и использует автоподбор по роли.
        let autoCatalog = globalCatalog.applyingSessionOverrides(nil)
        #expect(autoCatalog.resolvedActiveChain(for: .defaultRoot, module: .thinking).map(\.id) == [
            hydrogen.id,
            gemma.id
        ])

        // Явный выбор сессии (только Hydrogen) переопределяет автоподбор.
        let sessionCatalog = globalCatalog.applyingSessionOverrides([
            AgentInstanceID.defaultRoot.code: [AgentModelModuleKind.thinking.rawValue: [hydrogen.id]]
        ])
        #expect(sessionCatalog.resolvedActiveChain(for: .defaultRoot, module: .thinking).map(\.id) == [hydrogen.id])

        // Явно отключённый слот ([]) в сессии остаётся пустым и не откатывается к автоподбору.
        let disconnectedCatalog = globalCatalog.applyingSessionOverrides([
            AgentInstanceID.defaultRoot.code: [AgentModelModuleKind.thinking.rawValue: []]
        ])
        #expect(disconnectedCatalog.resolvedActiveChain(for: .defaultRoot, module: .thinking).isEmpty)
    }
}
