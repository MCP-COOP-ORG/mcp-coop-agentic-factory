//
//  WorkspaceSampleTileCatalog.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Централизованный каталог демонстрационных информационных плиток верхней области Workspace (Agents / Pipeline / Harness / Context) без раздувания ViewModel и Session (SRP / DRY / Zero Magic)
//

import Foundation

/// Канонический каталог стартовых наборов информационных плиток (`InfoTileEntity`) для колонки `Agents` и правых колонок `Pipeline / Harness / Context`.
public enum WorkspaceSampleTileCatalog {
    // MARK: - Идентификаторы и заголовки тегов

    private enum TagTokens {
        nonisolated static let skillsID = "skills"
        nonisolated static let skillsLabel = "Skills"
        nonisolated static let mcpID = "mcp"
        nonisolated static let mcpLabel = "MCP"
        nonisolated static let scriptsID = "scripts"
        nonisolated static let scriptsLabel = "Scripts"
        nonisolated static let eventsID = "events"
        nonisolated static let eventsLabel = "Events"
        nonisolated static let commandsID = "commands"
        nonisolated static let commandsLabel = "Commands"
        nonisolated static let resourcesID = "resources"
        nonisolated static let schemasLabel = "Schemas"
        nonisolated static let tokensID = "tokens"
        nonisolated static let tokensLabel = "Tokens"
        nonisolated static let sizeLabel = "Size"
        nonisolated static let rulesID = "rules"
        nonisolated static let rulesLabel = "Rules"
        nonisolated static let specsLabel = "Specs"
        nonisolated static let suitesID = "suites"
        nonisolated static let suitesLabel = "Suites"
        nonisolated static let filesID = "files"
        nonisolated static let docsLabel = "Docs"
        nonisolated static let modulesID = "modules"
        nonisolated static let modulesLabel = "Modules"
    }

    // MARK: - Константы колонки Agents

    private enum AgentSampleTokens {
        nonisolated static let primarySubAgentIndex = 1
        nonisolated static let mainAgentSkillsCount = 4
        nonisolated static let mainAgentMCPCount = 3
        nonisolated static let primarySubAgentSkillsCount = 3
        nonisolated static let secondarySubAgentSkillsCount = 2
        nonisolated static let subAgentMCPCount = 2

        nonisolated static let mainAgentSkillDetails = [
            "Clean Architecture",
            "macOS 26 Liquid Glass",
            "Swift 6 Concurrency",
            "Context Memory Sync"
        ]
        nonisolated static let mainAgentMCPDetails = [
            "xcode-tools",
            "git-workspace",
            "fs-indexer"
        ]
        nonisolated static let primarySubAgentSkillDetails = [
            "Domain Modeling",
            "SOLID Audit",
            "Dependency Graph"
        ]
        nonisolated static let secondarySubAgentSkillDetails = [
            "SwiftUI Layout",
            "XCUITest Verification"
        ]
        nonisolated static let subAgentMCPDetails = [
            "xcode-tools",
            "git-workspace"
        ]
    }

    // MARK: - Константы правых колонок (Pipeline / Harness / Context)

    private enum ColumnSampleTokens {
        nonisolated static let preToolHookTitle = "Pre-Tool Guard"
        nonisolated static let postBuildHookTitle = "Post-Build Verifier"
        nonisolated static let contextSyncHookTitle = "Context Graph Sync"
        nonisolated static let secretScannerHookTitle = "Secret Leak Scanner"
        nonisolated static let auditLoggerHookTitle = "Audit Trail Logger"
        nonisolated static let preCommitHookTitle = "Pre-Commit Sanitizer"
        nonisolated static let contextGuardHookTitle = "Context Memory Guard"

        nonisolated static let xcodeMCPTitle = "xcode-tools"
        nonisolated static let gitMCPTitle = "git-workspace"
        nonisolated static let fsMCPTitle = "fs-indexer"

        nonisolated static let decisionModelBadge = "Decision"
        nonisolated static let decisionModelTitle = "Claude 4.6 Opus"
        nonisolated static let decisionModelTokensValue = "200K"
        nonisolated static let thinkingModelBadge = "Thinking"
        nonisolated static let thinkingModelTitle = "Gemini 3.1 Pro"
        nonisolated static let thinkingModelTokensValue = "1M"
        nonisolated static let lightModelBadge = "Light"
        nonisolated static let lightModelTitle = "Gemini 3.1 Flash"
        nonisolated static let lightModelTokensValue = "1M"

        nonisolated static let cleanArchSkillTitle = "Clean Architecture & SOLID"
        nonisolated static let liquidGlassSkillTitle = "macOS 26 Liquid Glass UI"
        nonisolated static let testingSkillTitle = "Swift Testing & XCUITest"

        nonisolated static let contextArchitectureTitle = "Architecture & Product Spec"
        nonisolated static let contextArchitectureTokensValue = "18K"
        nonisolated static let contextSessionMemoryTitle = "Active Workspace Graph"

        nonisolated static let singleCount = 1
        nonisolated static let pairCount = 2
        nonisolated static let tripleCount = 3
        nonisolated static let quadCount = 4
        nonisolated static let fiveCount = 5
        nonisolated static let sixCount = 6
        nonisolated static let xcodeSchemasCount = 38
    }

    // MARK: - Генерация плиток колонки Agents

    nonisolated public static func makeDefaultAgentTiles(
        for agents: [AgentActorTag] = AgentActorTag.defaultWorkspaceAgents
    ) -> [InfoTileEntity] {
        let subAgentCount = agents.filter {
            if case .subAgent = $0 { return true }
            return false
        }.count

        return agents.map { agent in
            switch agent {
            case .mainAgent:
                return InfoTileEntity(
                    id: agent.id,
                    codeBadge: agent.bracketedBadge,
                    title: agent.defaultRoleTitle,
                    pinMode: agent.defaultPinMode,
                    isActive: true,
                    topAccessory: .activityRing(
                        activeCount: subAgentCount > 0 ? subAgentCount : nil,
                        isSpinning: true
                    ),
                    bottomAccessory: .info,
                    tags: [
                        InfoTileTagItem(
                            id: TagTokens.skillsID,
                            label: TagTokens.skillsLabel,
                            count: AgentSampleTokens.mainAgentSkillsCount,
                            detailItems: AgentSampleTokens.mainAgentSkillDetails
                        ),
                        InfoTileTagItem(
                            id: TagTokens.mcpID,
                            label: TagTokens.mcpLabel,
                            count: AgentSampleTokens.mainAgentMCPCount,
                            detailItems: AgentSampleTokens.mainAgentMCPDetails
                        )
                    ]
                )

            case let .subAgent(index):
                let isFirstSubAgent = index == AgentSampleTokens.primarySubAgentIndex
                return InfoTileEntity(
                    id: agent.id,
                    codeBadge: agent.bracketedBadge,
                    title: agent.defaultRoleTitle,
                    pinMode: agent.defaultPinMode,
                    isActive: isFirstSubAgent,
                    topAccessory: .activityRing(
                        activeCount: nil,
                        isSpinning: isFirstSubAgent
                    ),
                    bottomAccessory: .info,
                    tags: [
                        InfoTileTagItem(
                            id: TagTokens.skillsID,
                            label: TagTokens.skillsLabel,
                            count: isFirstSubAgent
                                ? AgentSampleTokens.primarySubAgentSkillsCount
                                : AgentSampleTokens.secondarySubAgentSkillsCount,
                            detailItems: isFirstSubAgent
                                ? AgentSampleTokens.primarySubAgentSkillDetails
                                : AgentSampleTokens.secondarySubAgentSkillDetails
                        ),
                        InfoTileTagItem(
                            id: TagTokens.mcpID,
                            label: TagTokens.mcpLabel,
                            count: AgentSampleTokens.subAgentMCPCount,
                            detailItems: AgentSampleTokens.subAgentMCPDetails
                        )
                    ]
                )
            }
        }
    }

    // MARK: - Генерация плиток правых колонок (Pipeline / Harness / Context)

    nonisolated private static func makeInactiveColumnTile(
        id: String,
        codeBadge: String? = nil,
        title: String,
        isPinned: Bool = false,
        topAccessory: InfoTileTopAccessory = .activityRing(activeCount: nil, isSpinning: false),
        tags: [InfoTileTagItem]
    ) -> InfoTileEntity {
        InfoTileEntity(
            id: id,
            codeBadge: codeBadge,
            title: title,
            pinMode: .configurable(isPinned: isPinned),
            isActive: false,
            topAccessory: topAccessory,
            bottomAccessory: .info,
            tags: tags
        )
    }

    nonisolated public static func makeDefaultColumnTiles(
        for actorTag: AgentActorTag
    ) -> [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]] {
        let prefix = actorTag.code
        let addAccessory = InfoTileTopAccessory.icon(systemName: AppSymbols.plus)

        let pipelineHooks = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_pre_tool",
                title: ColumnSampleTokens.preToolHookTitle,
                isPinned: true,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["validate_schema.sh", "check_sandbox.py"]
                    ),
                    InfoTileTagItem(
                        id: TagTokens.eventsID,
                        label: TagTokens.eventsLabel,
                        count: ColumnSampleTokens.tripleCount,
                        detailItems: ["before_tool_call", "before_bash", "before_write"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_post_build",
                title: ColumnSampleTokens.postBuildHookTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["xcodebuild_verify.sh", "swiftlint_strict.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_context_sync",
                title: ColumnSampleTokens.contextSyncHookTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.singleCount,
                        detailItems: ["sync_context_memory.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_secret_scanner",
                title: ColumnSampleTokens.secretScannerHookTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["scan_env_tokens.py", "verify_gitignore.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_audit_logger",
                title: ColumnSampleTokens.auditLoggerHookTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.singleCount,
                        detailItems: ["append_session_audit.sh"]
                    )
                ]
            )
        ])

        let pipelineMCP = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_mcp_xcode",
                title: ColumnSampleTokens.xcodeMCPTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.commandsID,
                        label: TagTokens.commandsLabel,
                        count: ColumnSampleTokens.sixCount,
                        detailItems: ["BuildProject", "RunAllTests", "XcodeRead", "XcodeWrite", "XcodeGrep", "XcodeGlob"]
                    ),
                    InfoTileTagItem(
                        id: TagTokens.resourcesID,
                        label: TagTokens.schemasLabel,
                        count: ColumnSampleTokens.xcodeSchemasCount,
                        detailItems: ["BuildProject.json", "RunAllTests.json", "StringCatalogEdit.json"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_mcp_git",
                title: ColumnSampleTokens.gitMCPTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.commandsID,
                        label: TagTokens.commandsLabel,
                        count: ColumnSampleTokens.quadCount,
                        detailItems: ["git_status", "git_diff", "git_log", "git_branch"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_mcp_filesystem",
                title: ColumnSampleTokens.fsMCPTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.commandsID,
                        label: TagTokens.commandsLabel,
                        count: ColumnSampleTokens.tripleCount,
                        detailItems: ["read_tree", "search_symbols", "stat_file"]
                    )
                ]
            )
        ])

        let pipelineModels = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_model_decision",
                codeBadge: ColumnSampleTokens.decisionModelBadge,
                title: ColumnSampleTokens.decisionModelTitle,
                isPinned: true,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.tokensID,
                        label: TagTokens.tokensLabel,
                        valueText: ColumnSampleTokens.decisionModelTokensValue,
                        detailItems: ["Max Context: 200,000 tokens", "Output Limit: 32,000 tokens"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_model_thinking",
                codeBadge: ColumnSampleTokens.thinkingModelBadge,
                title: ColumnSampleTokens.thinkingModelTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.tokensID,
                        label: TagTokens.tokensLabel,
                        valueText: ColumnSampleTokens.thinkingModelTokensValue,
                        detailItems: ["Max Context: 1,000,000 tokens", "Deep Reasoning Chain"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_model_light",
                codeBadge: ColumnSampleTokens.lightModelBadge,
                title: ColumnSampleTokens.lightModelTitle,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.tokensID,
                        label: TagTokens.tokensLabel,
                        valueText: ColumnSampleTokens.lightModelTokensValue,
                        detailItems: ["Fast Indexing & Quick Lookups"]
                    )
                ]
            )
        ])

        let harnessRulesAndSkills = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_harness_skill_clean_arch",
                title: ColumnSampleTokens.cleanArchSkillTitle,
                isPinned: true,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.rulesID,
                        label: TagTokens.rulesLabel,
                        count: ColumnSampleTokens.fiveCount,
                        detailItems: ["Zero Magic Numbers", "Domain Pure Foundation", "100% DRY", "Strict Sendable", "MVVM + Observation"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_skill_liquid_glass",
                title: ColumnSampleTokens.liquidGlassSkillTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.rulesID,
                        label: TagTokens.specsLabel,
                        count: ColumnSampleTokens.tripleCount,
                        detailItems: ["Bento Zero Nested Borders", "UltraThinMaterial Specular", "Spring Reorder Physics"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_skill_testing",
                title: ColumnSampleTokens.testingSkillTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.suitesID,
                        label: TagTokens.suitesLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["agentic-factoryTests", "agentic-factoryUITests"]
                    )
                ]
            )
        ])

        let harnessMCP = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_harness_mcp_xcode",
                title: ColumnSampleTokens.xcodeMCPTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.commandsID,
                        label: TagTokens.commandsLabel,
                        count: ColumnSampleTokens.sixCount,
                        detailItems: ["BuildProject", "RunAllTests", "XcodeRead", "XcodeWrite", "XcodeGrep", "XcodeGlob"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_mcp_git",
                title: ColumnSampleTokens.gitMCPTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.commandsID,
                        label: TagTokens.commandsLabel,
                        count: ColumnSampleTokens.quadCount,
                        detailItems: ["git_status", "git_diff", "git_log", "git_branch"]
                    )
                ]
            )
        ])

        let harnessHooks = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_pre_commit",
                title: ColumnSampleTokens.preCommitHookTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["check_formatting.sh", "verify_localizations.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_context_guard",
                title: ColumnSampleTokens.contextGuardHookTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.singleCount,
                        detailItems: ["validate_context_links.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_pre_tool",
                title: ColumnSampleTokens.preToolHookTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["validate_schema.sh", "check_sandbox.py"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_post_build",
                title: ColumnSampleTokens.postBuildHookTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["xcodebuild_verify.sh", "swiftlint_strict.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_secret_scanner",
                title: ColumnSampleTokens.secretScannerHookTitle,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.scriptsID,
                        label: TagTokens.scriptsLabel,
                        count: ColumnSampleTokens.pairCount,
                        detailItems: ["scan_env_tokens.py", "verify_gitignore.sh"]
                    )
                ]
            )
        ])

        let contextTiles = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_context_architecture",
                title: ColumnSampleTokens.contextArchitectureTitle,
                isPinned: true,
                topAccessory: .activityRing(activeCount: ColumnSampleTokens.quadCount, isSpinning: false),
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.filesID,
                        label: TagTokens.docsLabel,
                        count: ColumnSampleTokens.quadCount,
                        detailItems: [".context/index.md", ".context/architecture/overview.md", ".context/features/workspace-inspector-layout.md", ".context/decisions/tech-stack.md"]
                    ),
                    InfoTileTagItem(
                        id: TagTokens.tokensID,
                        label: TagTokens.sizeLabel,
                        valueText: ColumnSampleTokens.contextArchitectureTokensValue,
                        detailItems: ["18,400 tokens indexed in active memory"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_context_session_memory",
                title: ColumnSampleTokens.contextSessionMemoryTitle,
                topAccessory: .activityRing(activeCount: ColumnSampleTokens.tripleCount, isSpinning: false),
                tags: [
                    InfoTileTagItem(
                        id: TagTokens.modulesID,
                        label: TagTokens.modulesLabel,
                        count: ColumnSampleTokens.tripleCount,
                        detailItems: ["Domain/Models", "Core/Components", "Features/Workspace"]
                    )
                ]
            )
        ])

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
}
