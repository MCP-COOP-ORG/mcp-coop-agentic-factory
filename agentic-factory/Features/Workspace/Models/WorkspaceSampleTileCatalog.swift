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
    nonisolated public static let defaultSubagentLoopCodeBadge = "LOOP"
    nonisolated public static let defaultSubagentLoopModelTitle = "Loop"
    nonisolated public static let defaultSubagentLoopModelDescription = "Single autonomous ReAct loop model chain for delegated subagent execution."
    // MARK: - Заголовки тегов (идентификатор и иконка берутся из `InfoTileTagCategory`)

    private enum TagTokens {
        nonisolated static let skillsLabel = HarnessTokens.skillsTagLabel
        nonisolated static let rulesLabel = HarnessTokens.rulesTagLabel
        nonisolated static let hooksLabel = HarnessTokens.hooksTagLabel
        nonisolated static let mcpLabel = HarnessTokens.mcpTagLabel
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
        for agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        catalog: AgentCatalogConfiguration = .defaultSquadConfiguration(),
        harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        subagentStates: [AgentActorTag: SubagentLifecycleState] = [:]
    ) -> [InfoTileEntity] {
        let workingSubAgentCount = agents.filter { agent in
            agent.isSubAgent && (subagentStates[agent] ?? .sleeping).isWorking
        }.count

        return agents.map { agent in
            let manifest = catalog.manifest(for: agent)
            let roleSpec = harnessProvider.roleSpec(for: agent)
            let indentationLevel = roleSpec.indentationLevel
            let tags = makeAgentTags(from: manifest)
            let topAccessory: InfoTileTopAccessory
            let isActive: Bool

            switch agent {
            case .mainAgent:
                topAccessory = .activityRing(
                    activeCount: workingSubAgentCount > 0 ? workingSubAgentCount : nil,
                    isSpinning: false
                )
                isActive = true
            case .subAgent:
                let state = subagentStates[agent] ?? .sleeping
                topAccessory = .subagentLifecycle(state)
                isActive = state.isWorking
            }

            return InfoTileEntity(
                id: agent.id,
                codeBadge: agent.bracketedBadge,
                kind: .agent,
                title: manifest.name,
                pinMode: agent.defaultPinMode,
                isActive: isActive,
                topAccessory: topAccessory,
                bottomAccessory: .info,
                tags: tags,
                infoTooltip: manifest.formattedInfoTooltip(),
                indentationLevel: indentationLevel
            )
        }
    }

    // MARK: - Генерация плиток правых колонок (Pipeline / Harness / Context — AC-1, AC-5, AC-6)

    /// Проецирует обнаруженную сущность харнеса (`Rule`, `Skill`, `HookEvent`, `MCPServer`) в плитку вкладки `Harness`
    /// с ведущим чипом `Local` / `Global` (`tags[0]`) и переключателем `checkmark` (включено) / `+` (отключено) в `topAccessory` (`AC-3..AC-6`, `AC-11`).
    nonisolated public static func makeHarnessTile(
        from descriptor: HarnessEntityDescriptor,
        isDisabled: Bool,
        mcpSnapshots: [String: MCPServerSessionSnapshot] = [:]
    ) -> InfoTileEntity {
        let tags: [InfoTileTagItem] = if descriptor.kind == .mcpServer {
            descriptor.makeMCPTileTags(runtimeSnapshot: mcpSnapshots[descriptor.id])
        } else {
            descriptor.makeTileTags()
        }
        return InfoTileEntity(
            id: descriptor.id,
            codeBadge: descriptor.kind.codeBadge,
            kind: descriptor.kind.tileKind,
            title: descriptor.title,
            pinMode: .configurable(isPinned: false),
            isActive: false,
            topAccessory: .icon(systemName: isDisabled ? AppSymbols.plus : AppSymbols.checkmark),
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: descriptor.formattedInfoTooltip()
        )
    }

    /// Проецирует активную сущность харнеса (`HookEvent` или `MCPServer`) в плитку вкладки `Pipeline`
    /// с ведущим чипом `Local` / `Global` (`tags[0]`) и кольцом активности или бейджем статуса в `topAccessory` (`AC-5`, `AC-6`, `AC-11`).
    nonisolated public static func makePipelineTile(
        from descriptor: HarnessEntityDescriptor,
        mcpSnapshots: [String: MCPServerSessionSnapshot] = [:]
    ) -> InfoTileEntity {
        let tags: [InfoTileTagItem] = if descriptor.kind == .mcpServer {
            descriptor.makeMCPTileTags(runtimeSnapshot: mcpSnapshots[descriptor.id])
        } else {
            descriptor.makeTileTags()
        }
        let topAccessory: InfoTileTopAccessory
        if descriptor.kind == .mcpServer, let snapshot = mcpSnapshots[descriptor.id] {
            switch snapshot.status {
            case .error:
                topAccessory = .status(.error)
            case .authRequired:
                topAccessory = .status(.warning)
            case .connecting:
                topAccessory = .activityRing(activeCount: nil, isSpinning: true)
            case .connected, .disconnected:
                topAccessory = .activityRing(activeCount: nil, isSpinning: false)
            }
        } else {
            topAccessory = .activityRing(activeCount: nil, isSpinning: false)
        }
        return InfoTileEntity(
            id: descriptor.id,
            codeBadge: nil,
            kind: descriptor.kind.tileKind,
            title: descriptor.title,
            pinMode: .configurable(isPinned: false),
            isActive: false,
            topAccessory: topAccessory,
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: descriptor.formattedInfoTooltip()
        )
    }

    // MARK: - Когнитивные модули моделей ([THK] / [DEC] / [EXC] для [MA] и одиночный [LOOP] для субагентов — AC-1, AC-4, AC-7)

    /// Разрешает активную цепочку моделей для одиночного модуля `Loop` субагента (привязан к слоту `.execution`),
    /// наследуя дефолтную цепочку `.execution` или `.thinking` от `[MA]`, если для субагента ещё не задана собственная цепочка (`AC-7`).
    nonisolated public static func resolvedSubagentExecutionChain(
        for actorTag: AgentActorTag,
        in catalog: LLMModelCatalogConfiguration
    ) -> [LLMModelDescriptor] {
        if catalog.customConfiguredModelIDs(for: actorTag, module: .execution) != nil {
            return catalog.resolvedActiveChain(for: actorTag, module: .execution)
        }
        let mainExecutionChain = catalog.resolvedActiveChain(for: .mainAgent, module: .execution)
        if !mainExecutionChain.isEmpty {
            return mainExecutionChain
        }
        return catalog.resolvedActiveChain(for: .mainAgent, module: .thinking)
    }

    /// Создаёт тройку когнитивных модулей пайплайна `[MA]` (`[THK]`, `[DEC]`, `[EXC]`) или одиночную карточку `Loop` (`[LOOP]`, привязанную к `.execution`) для субагентов (`AC-1..AC-4`, `AC-7`).
    nonisolated public static func makeModelModuleTiles(
        for actorTag: AgentActorTag,
        catalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration(),
        notConnectedTitle: String = defaultNotConnectedModelTitle,
        modelsTagLabel: String = defaultModelsTagLabel,
        primarySuffix: String = defaultPrimaryChainSuffix,
        fallbackSuffix: String = defaultFallbackChainSuffix,
        loopTitle: String = defaultSubagentLoopModelTitle,
        loopDescription: String = defaultSubagentLoopModelDescription
    ) -> [InfoTileEntity] {
        if actorTag.isSubAgent {
            let activeChain = resolvedSubagentExecutionChain(for: actorTag, in: catalog)
            let tileTitle = activeChain.first?.title ?? loopTitle
            let detailItems = activeChain.enumerated().map { index, model in
                "\(index + 1). \(model.title) (\(index == 0 ? primarySuffix : fallbackSuffix))"
            }
            var tooltipSections = [
                "\(InfoTileSyntaxTokens.formatBracketedCode(defaultSubagentLoopCodeBadge)) \(loopTitle)",
                loopDescription
            ]
            if !detailItems.isEmpty {
                tooltipSections.append(detailItems.joined(separator: "\n"))
            }
            return [
                InfoTileEntity(
                    id: AgentModelModuleKind.execution.tileID(for: actorTag),
                    codeBadge: defaultSubagentLoopCodeBadge,
                    kind: .model,
                    title: tileTitle,
                    pinMode: .pinnedLocked,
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
                    ],
                    infoTooltip: tooltipSections.joined(separator: "\n\n")
                )
            ]
        }

        return AgentModelModuleKind.allCases.map { moduleKind in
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

    /// Создаёт локализованный набор плиток когнитивных модулей (`[THK]`, `[DEC]`, `[EXC]` для `[MA]` или одиночный `[LOOP]` для субагента) с использованием активной локали `AppStrings` (`100% DRY`).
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
            fallbackSuffix: AppStrings.workspaceModelFallbackSuffix,
            loopTitle: AppStrings.workspaceSubagentLoopModelTitle,
            loopDescription: AppStrings.workspaceSubagentLoopModelDescription
        )
    }

    /// Строит чистые списки плиток для всех колонок `Pipeline`, `Harness` и `Context` на основе реального `HarnessCatalogSnapshot`,
    /// `ContextGraphSnapshot` и множества отключённых идентификаторов `disabledHarnessIDs` (`AC-1`, `AC-5`, `AC-6`, `AC-9`, `AC-10`, `AC-11`).
    nonisolated public static func makeHarnessAndPipelineColumnTiles(
        for actorTag: AgentActorTag,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String> = [],
        modelCatalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration(),
        contextGraph: ContextGraphSnapshot = .empty,
        mcpSnapshots: [String: MCPServerSessionSnapshot] = [:],
        telemetrySnapshot: AgentSessionTelemetrySnapshot? = nil,
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited,
        subagentState: SubagentLifecycleState = .sleeping
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: [InfoTileEntity]]] {
        let allowsMCP = !actorTag.isSubAgent || mcpAccessPolicy.allowsMCPAccess

        let harnessRulesAndSkills = harnessCatalog.rulesAndSkills.map { item in
            makeHarnessTile(from: item, isDisabled: disabledHarnessIDs.contains(item.id), mcpSnapshots: mcpSnapshots)
        }
        let harnessMCP: [InfoTileEntity] = allowsMCP
            ? harnessCatalog.mcpServers.map { item in
                makeHarnessTile(from: item, isDisabled: disabledHarnessIDs.contains(item.id), mcpSnapshots: mcpSnapshots)
            }
            : []
        let harnessHooks = harnessCatalog.hooks.map { item in
            makeHarnessTile(from: item, isDisabled: disabledHarnessIDs.contains(item.id), mcpSnapshots: mcpSnapshots)
        }

        let pipelineHooks = harnessCatalog.hooks
            .filter { !disabledHarnessIDs.contains($0.id) }
            .map { makePipelineTile(from: $0, mcpSnapshots: mcpSnapshots) }
        let pipelineMCP: [InfoTileEntity] = allowsMCP
            ? harnessCatalog.mcpServers
                .filter { !disabledHarnessIDs.contains($0.id) }
                .map { makePipelineTile(from: $0, mcpSnapshots: mcpSnapshots) }
            : []
        let pipelineModels = makeModelModuleTiles(for: actorTag, catalog: modelCatalog)

        let contextTiles: [InfoTileEntity] = !actorTag.isSubAgent
            ? WorkspaceContextTileTreeBuilder.makeContextTiles(from: contextGraph)
            : []

        let resolvedTelemetrySnapshot = telemetrySnapshot ?? .empty(sessionID: UUID(), agentActor: actorTag)
        let isSleepingSubagentWithoutTelemetry = actorTag.isSubAgent
            && subagentState == .sleeping
            && resolvedTelemetrySnapshot.turns.isEmpty
            && !resolvedTelemetrySnapshot.isAnyTurnRunning
        let telemetryTiles: [InfoTileEntity] = isSleepingSubagentWithoutTelemetry
            ? []
            : WorkspaceTelemetryTileTreeBuilder.buildTiles(from: resolvedTelemetrySnapshot)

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
            ],
            .telemetry: [
                .telemetry: telemetryTiles
            ]
        ]
    }

    /// Создаёт стартовое состояние всех колонок `Pipeline`, `Harness`, `Context` и `Telemetry` (по умолчанию в рантайме `harnessCatalog == .empty` и `contextGraph == .empty` без фейковых моков — `AC-1`).
    nonisolated public static func makeDefaultColumnTiles(
        for actorTag: AgentActorTag,
        harnessCatalog: HarnessCatalogSnapshot = .empty,
        disabledHarnessIDs: Set<String> = [],
        modelCatalog: LLMModelCatalogConfiguration = LLMModelCatalogConfiguration(),
        contextGraph: ContextGraphSnapshot = .empty,
        telemetrySnapshot: AgentSessionTelemetrySnapshot? = nil,
        mcpAccessPolicy: SubagentMCPAccessPolicy = .inherited,
        subagentState: SubagentLifecycleState = .sleeping
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] {
        let rawColumns = makeHarnessAndPipelineColumnTiles(
            for: actorTag,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            modelCatalog: modelCatalog,
            contextGraph: contextGraph,
            telemetrySnapshot: telemetrySnapshot,
            mcpAccessPolicy: mcpAccessPolicy,
            subagentState: subagentState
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
