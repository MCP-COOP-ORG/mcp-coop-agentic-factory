//
//  WorkspaceSampleTileCatalog.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Централизованный каталог демонстрационных информационных плиток верхней области Workspace (Agents / Pipeline / Harness / Context) без раздувания ViewModel и Session (SRP / DRY / Zero Magic)
//

import Foundation

/// Канонический каталог стартовых наборов информационных плиток (`InfoTileEntity`) для колонки `Agents` и правых колонок `Pipeline / Harness / Context`.
public enum WorkspaceSampleTileCatalog {
    nonisolated public static let defaultNotConnectedModelTitle = "Not Connected"
    nonisolated public static let defaultModelsTagLabel = "Models"
    nonisolated public static let defaultPrimaryChainSuffix = "Primary"
    nonisolated public static let defaultFallbackChainSuffix = "Fallback"
    // MARK: - Заголовки тегов (идентификатор и иконка берутся из `InfoTileTagCategory`)

    private enum TagTokens {
        nonisolated static let skillsLabel = HarnessTokens.skillsTagLabel
        nonisolated static let rulesLabel = HarnessTokens.rulesTagLabel
        nonisolated static let hooksLabel = HarnessTokens.hooksTagLabel
        nonisolated static let mcpLabel = HarnessTokens.mcpTagLabel
        nonisolated static let sizeLabel = "Size"
        nonisolated static let docsLabel = "Docs"
        nonisolated static let modulesLabel = "Modules"
    }

    // MARK: - Константы колонки Agents

    private enum AgentSampleTokens {
        /// Демонстрационные статусы саб-агентов для мульти-агентного тестового набора: `SA-1` — предупреждение, `SA-2` — ошибка, остальные — покой.
        nonisolated static let warningSubAgentIndex = 1
        nonisolated static let errorSubAgentIndex = 2

        nonisolated static func sampleStatusAccessory(forSubAgentIndex index: Int) -> InfoTileTopAccessory {
            if index == warningSubAgentIndex { return .status(.warning) }
            if index == errorSubAgentIndex { return .status(.error) }
            return .activityRing(activeCount: nil, isSpinning: false)
        }
    }

    // MARK: - Константы правых колонок (Context & Sample Harness Catalog для Unit-тестов)

    private enum ColumnSampleTokens {
        nonisolated static let sampleAgentsRuleTitle = "AGENTS.md"
        nonisolated static let sampleAgentsRulePath = "~/project/AGENTS.md"
        nonisolated static let sampleAgentsRuleTokens = 2_400
        nonisolated static let sampleCleanArchSkillTitle = "Clean Architecture & SOLID"
        nonisolated static let sampleCleanArchSkillPath = "~/project/.agents/skills/clean-arch/SKILL.md"
        nonisolated static let sampleTestingSkillTitle = "Swift Testing & XCUITest"
        nonisolated static let sampleTestingSkillPath = "~/.mcp-coop/config/skills/testing/SKILL.md"

        nonisolated static let sampleXcodeMCPTitle = "xcode-tools"
        nonisolated static let sampleGitMCPTitle = "git-workspace"
        nonisolated static let sampleMCPConfigPath = "~/project/.mcp.json"

        nonisolated static let sampleHooksConfigPath = "~/project/.agents/hooks.json"
        nonisolated static let sampleHookGroupName = "safety-gates"

        nonisolated static let contextArchitectureTitle = "Architecture & Product Spec"
        nonisolated static let contextArchitectureTokensValue = "18K"
        nonisolated static let contextSessionMemoryTitle = "Active Workspace Graph"

        nonisolated static let tripleCount = 3
        nonisolated static let quadCount = 4
        nonisolated static let sampleHookTimeoutSeconds = 10
    }

    // MARK: - Генерация плиток колонки Agents и 4 бейджей харнеса [MA] (AC-1, AC-4, AC-7)

    /// Формирует 4 канонических бейджа харнеса (`Skills (N)`, `Rules (N)`, `Hooks (N)`, `MCP (N)`) из манифеста агента (`AC-7`).
    nonisolated public static func makeAgentTags(
        from manifest: AgentManifestDescriptor
    ) -> [InfoTileTagItem] {
        [
            InfoTileTagItem(
                category: .skills,
                label: TagTokens.skillsLabel,
                count: manifest.boundSkills.count,
                detailItems: manifest.boundSkills
            ),
            InfoTileTagItem(
                category: .rules,
                label: TagTokens.rulesLabel,
                count: manifest.boundRules.count,
                detailItems: manifest.boundRules
            ),
            InfoTileTagItem(
                category: .hooks,
                label: TagTokens.hooksLabel,
                count: manifest.boundHooks.count,
                detailItems: manifest.boundHooks
            ),
            InfoTileTagItem(
                category: .mcp,
                label: TagTokens.mcpLabel,
                count: manifest.boundMCPServers.count,
                detailItems: manifest.boundMCPServers
            )
        ]
    }

    /// Синхронизирует привязанные сущности харнеса (`boundSkills`, `boundRules`, `boundHooks`, `boundMCPServers`, `disabledHarnessIDs`)
    /// в манифесте указанного агента (по умолчанию `[MA]`) на основе обнаруженного `HarnessCatalogSnapshot` (`AC-6`, `AC-7`, `AC-8`).
    nonisolated public static func updatingMainAgentHarnessBindings(
        in catalog: AgentCatalogConfiguration,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        for actorTag: AgentActorTag = .mainAgent
    ) -> AgentCatalogConfiguration {
        catalog.updatingHarnessBindings(
            from: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            for: actorTag
        )
    }

    nonisolated public static func makeDefaultAgentTiles(
        for agents: [AgentActorTag] = AgentActorTag.defaultWorkspaceAgents,
        catalog: AgentCatalogConfiguration = .defaultOrchestratorConfiguration()
    ) -> [InfoTileEntity] {
        let subAgentCount = agents.filter(\.isSubAgent).count

        return agents.map { agent in
            let manifest = catalog.manifest(for: agent)
            let tags = makeAgentTags(from: manifest)
            let topAccessory: InfoTileTopAccessory
            switch agent {
            case .mainAgent:
                topAccessory = .activityRing(
                    activeCount: subAgentCount > 0 ? subAgentCount : nil,
                    isSpinning: false
                )
            case let .subAgent(index):
                topAccessory = AgentSampleTokens.sampleStatusAccessory(forSubAgentIndex: index)
            }

            return InfoTileEntity(
                id: agent.id,
                codeBadge: agent.bracketedBadge,
                kind: .agent,
                title: manifest.name,
                pinMode: agent.defaultPinMode,
                isActive: agent == .mainAgent,
                topAccessory: topAccessory,
                bottomAccessory: .info,
                tags: tags,
                infoTooltip: manifest.formattedInfoTooltip()
            )
        }
    }

    // MARK: - Генерация плиток правых колонок (Pipeline / Harness / Context — AC-1, AC-5, AC-6)

    nonisolated private static func makeInactiveColumnTile(
        kind: InfoTileKind,
        id: String,
        codeBadge: String? = nil,
        title: String,
        isPinned: Bool = false,
        tags: [InfoTileTagItem]
    ) -> InfoTileEntity {
        InfoTileEntity(
            id: id,
            codeBadge: codeBadge,
            kind: kind,
            title: title,
            pinMode: .configurable(isPinned: isPinned),
            isActive: false,
            topAccessory: .icon(systemName: AppSymbols.plus),
            bottomAccessory: .info,
            tags: tags
        )
    }

    /// Проецирует обнаруженную сущность харнеса (`Rule`, `Skill`, `HookEvent`, `MCPServer`) в плитку вкладки `Harness`
    /// с ведущим чипом `Local` / `Global` (`tags[0]`) и переключателем `checkmark` (включено) / `+` (отключено) в `topAccessory` (`AC-3..AC-6`).
    nonisolated public static func makeHarnessTile(
        from descriptor: HarnessEntityDescriptor,
        isDisabled: Bool
    ) -> InfoTileEntity {
        InfoTileEntity(
            id: descriptor.id,
            codeBadge: descriptor.kind.codeBadge,
            kind: descriptor.kind.tileKind,
            title: descriptor.title,
            pinMode: .configurable(isPinned: false),
            isActive: false,
            topAccessory: .icon(systemName: isDisabled ? AppSymbols.plus : AppSymbols.checkmark),
            bottomAccessory: .info,
            tags: descriptor.makeTileTags(),
            infoTooltip: descriptor.formattedInfoTooltip()
        )
    }

    /// Проецирует активную сущность харнеса (`HookEvent` или `MCPServer`) в плитку вкладки `Pipeline`
    /// с ведущим чипом `Local` / `Global` (`tags[0]`) и кольцом активности в `topAccessory` (`AC-5`, `AC-6`).
    nonisolated public static func makePipelineTile(
        from descriptor: HarnessEntityDescriptor
    ) -> InfoTileEntity {
        InfoTileEntity(
            id: descriptor.id,
            codeBadge: nil,
            kind: descriptor.kind.tileKind,
            title: descriptor.title,
            pinMode: .configurable(isPinned: false),
            isActive: false,
            topAccessory: .activityRing(activeCount: nil, isSpinning: false),
            bottomAccessory: .info,
            tags: descriptor.makeTileTags(),
            infoTooltip: descriptor.formattedInfoTooltip()
        )
    }

    // MARK: - Когнитивные модули моделей ([THK] / [DEC] / [EXC] — AC-1, AC-4)

    /// Создаёт тройку когнитивных модулей пайплайна агента ([THK], [DEC], [EXC])
    /// с динамическим разрешением цепочки активных моделей из каталога конфигурации (AC-1..AC-4).
    nonisolated public static func makeModelModuleTiles(
        for actorTag: AgentActorTag,
        catalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration(),
        notConnectedTitle: String = defaultNotConnectedModelTitle,
        modelsTagLabel: String = defaultModelsTagLabel,
        primarySuffix: String = defaultPrimaryChainSuffix,
        fallbackSuffix: String = defaultFallbackChainSuffix
    ) -> [InfoTileEntity] {
        AgentModelModuleKind.allCases.map { moduleKind in
            let activeChain = catalog.resolvedActiveChain(for: actorTag, module: moduleKind)
            let tileTitle = activeChain.first?.title ?? notConnectedTitle
            let detailItems = activeChain.enumerated().map { index, model in
                "\(index + 1). \(model.title) (\(index == 0 ? primarySuffix : fallbackSuffix))"
            }
            return InfoTileEntity(
                id: moduleKind.tileID(for: actorTag),
                codeBadge: moduleKind.rawValue,
                kind: .model,
                title: tileTitle,
                pinMode: moduleKind.defaultPinMode,
                isActive: false,
                topAccessory: .icon(systemName: AppSymbols.plus),
                bottomAccessory: .info,
                tags: [
                    InfoTileTagItem(
                        category: .models,
                        label: modelsTagLabel,
                        count: activeChain.count,
                        detailItems: detailItems
                    )
                ]
            )
        }
    }

    /// Создаёт локализованный набор плиток когнитивных модулей (`[THK]`, `[DEC]`, `[EXC]`) с использованием активной локали `AppStrings` (`100% DRY`).
    @MainActor
    public static func makeLocalizedModelModuleTiles(
        for actorTag: AgentActorTag,
        catalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration()
    ) -> [InfoTileEntity] {
        makeModelModuleTiles(
            for: actorTag,
            catalog: catalog,
            notConnectedTitle: AppStrings.workspaceModelNotConnectedTitle,
            modelsTagLabel: AppStrings.workspaceModelTagLabel,
            primarySuffix: AppStrings.workspaceModelPrimarySuffix,
            fallbackSuffix: AppStrings.workspaceModelFallbackSuffix
        )
    }

    /// Строит чистые списки плиток для всех колонок `Pipeline`, `Harness` и `Context` на основе реального `HarnessCatalogSnapshot`
    /// и множества отключённых идентификаторов `disabledHarnessIDs` (`AC-1`, `AC-5`, `AC-6`).
    nonisolated public static func makeHarnessAndPipelineColumnTiles(
        for actorTag: AgentActorTag,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String> = [],
        modelCatalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration()
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: [InfoTileEntity]]] {
        let prefix = actorTag.code

        let harnessRulesAndSkills = harnessCatalog.rulesAndSkills.map { item in
            makeHarnessTile(from: item, isDisabled: disabledHarnessIDs.contains(item.id))
        }
        let harnessMCP = harnessCatalog.mcpServers.map { item in
            makeHarnessTile(from: item, isDisabled: disabledHarnessIDs.contains(item.id))
        }
        let harnessHooks = harnessCatalog.hooks.map { item in
            makeHarnessTile(from: item, isDisabled: disabledHarnessIDs.contains(item.id))
        }

        let pipelineHooks = harnessCatalog.hooks
            .filter { !disabledHarnessIDs.contains($0.id) }
            .map(makePipelineTile)
        let pipelineMCP = harnessCatalog.mcpServers
            .filter { !disabledHarnessIDs.contains($0.id) }
            .map(makePipelineTile)
        let pipelineModels = makeModelModuleTiles(for: actorTag, catalog: modelCatalog)

        let contextTiles: [InfoTileEntity] = [
            makeInactiveColumnTile(
                kind: .context,
                id: "\(prefix)_context_architecture",
                title: ColumnSampleTokens.contextArchitectureTitle,
                isPinned: true,
                tags: [
                    InfoTileTagItem(
                        category: .files,
                        label: TagTokens.docsLabel,
                        count: ColumnSampleTokens.quadCount,
                        detailItems: [".context/index.md", ".context/architecture/overview.md", ".context/features/workspace-inspector-layout.md", ".context/decisions/tech-stack.md"]
                    ),
                    InfoTileTagItem(
                        category: .tokens,
                        label: TagTokens.sizeLabel,
                        valueText: ColumnSampleTokens.contextArchitectureTokensValue,
                        detailItems: ["18,400 tokens indexed in active memory"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                kind: .context,
                id: "\(prefix)_context_session_memory",
                title: ColumnSampleTokens.contextSessionMemoryTitle,
                tags: [
                    InfoTileTagItem(
                        category: .modules,
                        label: TagTokens.modulesLabel,
                        count: ColumnSampleTokens.tripleCount,
                        detailItems: ["Domain/Models", "Core/Components", "Features/Workspace"]
                    )
                ]
            )
        ]

        return [
            .pipeline: [
                .hooks: pipelineHooks,
                .mcp: pipelineMCP,
                .models: pipelineModels
            ],
            .harness: [
                .rulesAndSkills: harnessRulesAndSkills,
                .mcp: harnessMCP,
                .hooks: harnessHooks
            ],
            .context: [
                .context: contextTiles
            ]
        ]
    }

    /// Создаёт стартовое состояние всех колонок `Pipeline`, `Harness` и `Context` (по умолчанию в рантайме `harnessCatalog == .empty` без фейковых моков — `AC-1`).
    nonisolated public static func makeDefaultColumnTiles(
        for actorTag: AgentActorTag,
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        disabledHarnessIDs: Set<String> = [],
        modelCatalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration()
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] {
        let rawColumns = makeHarnessAndPipelineColumnTiles(
            for: actorTag,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            modelCatalog: modelCatalog
        )
        return rawColumns.mapValues { kindMap in
            kindMap.mapValues { InfoTileListState(items: $0) }
        }
    }

    /// Демонстрационный слепок каталога харнеса (`Rules`, `Skills`, `MCP`, `Hooks`) для изолированных модульных тестов.
    nonisolated public static func makeSampleHarnessCatalog() -> HarnessCatalogSnapshot {
        let ruleItem = HarnessEntityDescriptor(
            id: HarnessEntityDescriptor.makeDeterministicID(
                scope: .local,
                kind: .rule,
                uniqueKey: ColumnSampleTokens.sampleAgentsRulePath
            ),
            kind: .rule,
            scope: .local,
            title: ColumnSampleTokens.sampleAgentsRuleTitle,
            sourceDisplayPath: ColumnSampleTokens.sampleAgentsRulePath,
            canonicalFilePath: ColumnSampleTokens.sampleAgentsRulePath,
            payload: .rule(
                sectionCount: ColumnSampleTokens.tripleCount,
                estimatedTokens: ColumnSampleTokens.sampleAgentsRuleTokens,
                sectionHeadings: ["Deliberate Execution", "Context Graph", "Zero Magic"]
            )
        )
        let localSkillItem = HarnessEntityDescriptor(
            id: HarnessEntityDescriptor.makeDeterministicID(
                scope: .local,
                kind: .skill,
                uniqueKey: ColumnSampleTokens.sampleCleanArchSkillPath
            ),
            kind: .skill,
            scope: .local,
            title: ColumnSampleTokens.sampleCleanArchSkillTitle,
            sourceDisplayPath: ColumnSampleTokens.sampleCleanArchSkillPath,
            canonicalFilePath: ColumnSampleTokens.sampleCleanArchSkillPath,
            payload: .skill(
                description: "Clean Architecture, SOLID, and strict layer boundaries.",
                scriptNames: ["audit_layers.sh"],
                referenceNames: ["SCHEMA.md"],
                compatibility: "macOS 15+",
                allowedTools: ["Read", "Edit"]
            )
        )
        let globalSkillItem = HarnessEntityDescriptor(
            id: HarnessEntityDescriptor.makeDeterministicID(
                scope: .global,
                kind: .skill,
                uniqueKey: ColumnSampleTokens.sampleTestingSkillPath
            ),
            kind: .skill,
            scope: .global,
            title: ColumnSampleTokens.sampleTestingSkillTitle,
            sourceDisplayPath: ColumnSampleTokens.sampleTestingSkillPath,
            canonicalFilePath: ColumnSampleTokens.sampleTestingSkillPath,
            payload: .skill(
                description: "Swift Testing and XCUITest verification guidelines.",
                scriptNames: [],
                referenceNames: ["testing-guide.md"],
                compatibility: nil,
                allowedTools: []
            )
        )
        let xcodeMCPItem = HarnessEntityDescriptor(
            id: HarnessEntityDescriptor.makeDeterministicID(
                scope: .local,
                kind: .mcpServer,
                uniqueKey: ColumnSampleTokens.sampleXcodeMCPTitle
            ),
            kind: .mcpServer,
            scope: .local,
            title: ColumnSampleTokens.sampleXcodeMCPTitle,
            sourceDisplayPath: ColumnSampleTokens.sampleMCPConfigPath,
            canonicalFilePath: ColumnSampleTokens.sampleMCPConfigPath,
            payload: .mcpServer(
                transport: .stdio(command: "xcrun", args: ["mcpbridge"]),
                envKeys: ["DEVELOPER_DIR"]
            )
        )
        let gitMCPItem = HarnessEntityDescriptor(
            id: HarnessEntityDescriptor.makeDeterministicID(
                scope: .global,
                kind: .mcpServer,
                uniqueKey: ColumnSampleTokens.sampleGitMCPTitle
            ),
            kind: .mcpServer,
            scope: .global,
            title: ColumnSampleTokens.sampleGitMCPTitle,
            sourceDisplayPath: ColumnSampleTokens.sampleMCPConfigPath,
            canonicalFilePath: ColumnSampleTokens.sampleMCPConfigPath,
            payload: .mcpServer(
                transport: .stdio(command: "git-mcp-server", args: []),
                envKeys: []
            )
        )
        let sampleHookEvents: [HarnessHookLifecycleEvent] = [
            .sessionStart,
            .userPromptSubmit,
            .preToolUse,
            .postToolUse,
            .stop
        ]
        let hookItems = sampleHookEvents.map { event in
            HarnessEntityDescriptor(
                id: HarnessEntityDescriptor.makeDeterministicID(
                    scope: .local,
                    kind: .hookEvent,
                    uniqueKey: "\(ColumnSampleTokens.sampleHookGroupName):\(event.rawValue)"
                ),
                kind: .hookEvent,
                scope: .local,
                title: "\(ColumnSampleTokens.sampleHookGroupName) · \(event.rawValue)",
                sourceDisplayPath: ColumnSampleTokens.sampleHooksConfigPath,
                canonicalFilePath: ColumnSampleTokens.sampleHooksConfigPath,
                payload: .hookEvent(
                    event: event,
                    groupName: ColumnSampleTokens.sampleHookGroupName,
                    commands: ["verify_\(event.rawValue.lowercased()).sh"],
                    matchers: ["*"],
                    timeouts: [ColumnSampleTokens.sampleHookTimeoutSeconds]
                )
            )
        }

        return HarnessCatalogSnapshot(
            items: [ruleItem, localSkillItem, globalSkillItem, xcodeMCPItem, gitMCPItem] + hookItems
        )
    }
}
