//
//  WorkspaceAgentSession.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Изолированная сессия агента в рабочей области: хранит в памяти выбранный сегмент, списки информационных плиток для каждой колонки (Hooks, MCP, Models, Rules / Skills, Context), поток вывода и черновик промпта с мгновенным восстановлением состояния (SRP / DRY / KISS)
//

import Foundation
import Observation

/// Изолированный контейнер состояния конкретного агента (`[MA]`, `[SA-1]`, `[SA-2]`, `[SA-3]`) внутри `Workspace`.
/// Хранит в оперативной памяти:
/// - последнюю открытую вкладку верхней секции (`selectedTab`, при запуске приложения всегда стартует с `.pipeline`);
/// - собственные списки информационных плиток (`InfoTileListState<InfoTileEntity>`) для каждой колонки вкладок `Pipeline`, `Harness` и `Context` с сохранением порядка Drag-and-Drop и закреплённых булавок (`AC-2 .. AC-8`);
/// - собственный поток сообщений вывода (`outputViewModel`);
/// - собственный композер ввода промпта с черновиком текста (`promptComposerViewModel`).
/// При переключении между агентами в `WorkspaceViewModel` экземпляры не пересоздаются, что обеспечивает мгновенный рестор состояния (`O(1)`).
@Observable
@MainActor
public final class WorkspaceAgentSession: Identifiable {
    public let actorTag: AgentActorTag
    private var tabState: SegmentedTabState<WorkspaceTopTab>
    private var columnTilesByTabAndKind: [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]]
    public let outputViewModel: AgentOutputViewModel
    public let promptComposerViewModel: PromptComposerViewModel

    public var id: String { actorTag.id }

    public var availableTabs: [WorkspaceTopTab] {
        tabState.availableTabs
    }

    public var selectedTab: WorkspaceTopTab {
        tabState.selectedTab
    }

    public init(
        actorTag: AgentActorTag,
        availableTabs: [WorkspaceTopTab] = WorkspaceTopTab.allCases,
        initialTab: WorkspaceTopTab = .pipeline,
        columnTilesByTabAndKind: [WorkspaceTopTab: [WorkspaceTopColumnKind: InfoTileListState<InfoTileEntity>]]? = nil,
        outputViewModel: AgentOutputViewModel? = nil,
        promptComposerViewModel: PromptComposerViewModel? = nil,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil
    ) {
        self.actorTag = actorTag
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
        self.columnTilesByTabAndKind = columnTilesByTabAndKind
            ?? Self.makeDefaultColumnTiles(for: actorTag)

        let resolvedOutputViewModel = outputViewModel ?? AgentOutputViewModel()
        let resolvedPromptComposerViewModel = promptComposerViewModel ?? PromptComposerViewModel()
        self.outputViewModel = resolvedOutputViewModel
        self.promptComposerViewModel = resolvedPromptComposerViewModel

        let existingSubmitHandler = resolvedPromptComposerViewModel.onSubmitPrompt
        resolvedPromptComposerViewModel.onSubmitPrompt = { [weak resolvedOutputViewModel] submittedPrompt in
            resolvedOutputViewModel?.appendUserPrompt(submittedPrompt)
            existingSubmitHandler?(submittedPrompt)
        }
    }

    /// Переключает активную вкладку верхней секции для данного агента в рамках текущей сессии.
    public func selectTab(_ tab: WorkspaceTopTab) {
        tabState.select(tab)
    }

    /// Обновляет набор доступных вкладок верхней секции с сохранением валидного выбора.
    public func configureTabs(_ tabs: [WorkspaceTopTab]) {
        tabState.configure(tabs)
    }

    /// Возвращает состояние списка плиток для указанной вкладки и семантического типа колонки (`Hooks`, `MCP`, `Models`, `Rules / Skills`, `Context`).
    public func tileListState(
        for tab: WorkspaceTopTab,
        kind: WorkspaceTopColumnKind
    ) -> InfoTileListState<InfoTileEntity> {
        columnTilesByTabAndKind[tab]?[kind] ?? InfoTileListState(items: [])
    }

    /// Обновляет состояние списка плиток для указанной вкладки и типа колонки (например, после Drag-and-Drop, переключения булавки или изменения активности).
    public func updateTileListState(
        _ newState: InfoTileListState<InfoTileEntity>,
        for tab: WorkspaceTopTab,
        kind: WorkspaceTopColumnKind
    ) {
        var tabMap = columnTilesByTabAndKind[tab] ?? [:]
        tabMap[kind] = newState
        columnTilesByTabAndKind[tab] = tabMap
    }

    // MARK: - Канонические стартовые наборы плиток по умолчанию (Zero Magic в View / 100% DRY)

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
        let addAccessory = InfoTileTopAccessory.icon(systemName: AppSymbols.tileAdd)

        let pipelineHooks = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_pre_tool",
                title: "Pre-Tool Guard",
                isPinned: true,
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["validate_schema.sh", "check_sandbox.py"]
                    ),
                    InfoTileTagItem(
                        id: "events",
                        label: "Events",
                        count: 3,
                        detailItems: ["before_tool_call", "before_bash", "before_write"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_post_build",
                title: "Post-Build Verifier",
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["xcodebuild_verify.sh", "swiftlint_strict.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_context_sync",
                title: "Context Graph Sync",
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 1,
                        detailItems: ["sync_context_memory.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_secret_scanner",
                title: "Secret Leak Scanner",
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["scan_env_tokens.py", "verify_gitignore.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_hook_audit_logger",
                title: "Audit Trail Logger",
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 1,
                        detailItems: ["append_session_audit.sh"]
                    )
                ]
            )
        ])

        let pipelineMCP = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_mcp_xcode",
                title: "xcode-tools",
                tags: [
                    InfoTileTagItem(
                        id: "commands",
                        label: "Commands",
                        count: 6,
                        detailItems: ["BuildProject", "RunAllTests", "XcodeRead", "XcodeWrite", "XcodeGrep", "XcodeGlob"]
                    ),
                    InfoTileTagItem(
                        id: "resources",
                        label: "Schemas",
                        count: 38,
                        detailItems: ["BuildProject.json", "RunAllTests.json", "StringCatalogEdit.json"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_mcp_git",
                title: "git-workspace",
                tags: [
                    InfoTileTagItem(
                        id: "commands",
                        label: "Commands",
                        count: 4,
                        detailItems: ["git_status", "git_diff", "git_log", "git_branch"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_mcp_filesystem",
                title: "fs-indexer",
                tags: [
                    InfoTileTagItem(
                        id: "commands",
                        label: "Commands",
                        count: 3,
                        detailItems: ["read_tree", "search_symbols", "stat_file"]
                    )
                ]
            )
        ])

        let pipelineModels = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_model_decision",
                codeBadge: "Decision",
                title: "Claude 4.6 Opus",
                isPinned: true,
                tags: [
                    InfoTileTagItem(
                        id: "tokens",
                        label: "Tokens",
                        valueText: "200K",
                        detailItems: ["Max Context: 200,000 tokens", "Output Limit: 32,000 tokens"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_model_thinking",
                codeBadge: "Thinking",
                title: "Gemini 3.1 Pro",
                tags: [
                    InfoTileTagItem(
                        id: "tokens",
                        label: "Tokens",
                        valueText: "1M",
                        detailItems: ["Max Context: 1,000,000 tokens", "Deep Reasoning Chain"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_pipeline_model_light",
                codeBadge: "Light",
                title: "Gemini 3.1 Flash",
                tags: [
                    InfoTileTagItem(
                        id: "tokens",
                        label: "Tokens",
                        valueText: "1M",
                        detailItems: ["Fast Indexing & Quick Lookups"]
                    )
                ]
            )
        ])

        let harnessRulesAndSkills = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_harness_skill_clean_arch",
                title: "Clean Architecture & SOLID",
                isPinned: true,
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "rules",
                        label: "Rules",
                        count: 5,
                        detailItems: ["Zero Magic Numbers", "Domain Pure Foundation", "100% DRY", "Strict Sendable", "MVVM + Observation"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_skill_liquid_glass",
                title: "macOS 26 Liquid Glass UI",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "rules",
                        label: "Specs",
                        count: 3,
                        detailItems: ["Bento Zero Nested Borders", "UltraThinMaterial Specular", "Spring Reorder Physics"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_skill_testing",
                title: "Swift Testing & XCUITest",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "suites",
                        label: "Suites",
                        count: 2,
                        detailItems: ["agentic-factoryTests", "agentic-factoryUITests"]
                    )
                ]
            )
        ])

        let harnessMCP = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_harness_mcp_xcode",
                title: "xcode-tools",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "commands",
                        label: "Commands",
                        count: 6,
                        detailItems: ["BuildProject", "RunAllTests", "XcodeRead", "XcodeWrite", "XcodeGrep", "XcodeGlob"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_mcp_git",
                title: "git-workspace",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "commands",
                        label: "Commands",
                        count: 4,
                        detailItems: ["git_status", "git_diff", "git_log", "git_branch"]
                    )
                ]
            )
        ])

        let harnessHooks = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_pre_commit",
                title: "Pre-Commit Sanitizer",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["check_formatting.sh", "verify_localizations.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_context_guard",
                title: "Context Memory Guard",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 1,
                        detailItems: ["validate_context_links.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_pre_tool",
                title: "Pre-Tool Guard",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["validate_schema.sh", "check_sandbox.py"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_post_build",
                title: "Post-Build Verifier",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["xcodebuild_verify.sh", "swiftlint_strict.sh"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_harness_hook_secret_scanner",
                title: "Secret Leak Scanner",
                topAccessory: addAccessory,
                tags: [
                    InfoTileTagItem(
                        id: "scripts",
                        label: "Scripts",
                        count: 2,
                        detailItems: ["scan_env_tokens.py", "verify_gitignore.sh"]
                    )
                ]
            )
        ])

        let contextTiles = InfoTileListState(items: [
            makeInactiveColumnTile(
                id: "\(prefix)_context_architecture",
                title: "Architecture & Product Spec",
                isPinned: true,
                topAccessory: .activityRing(activeCount: 4, isSpinning: false),
                tags: [
                    InfoTileTagItem(
                        id: "files",
                        label: "Docs",
                        count: 4,
                        detailItems: [".context/index.md", ".context/architecture/overview.md", ".context/features/workspace-inspector-layout.md", ".context/decisions/tech-stack.md"]
                    ),
                    InfoTileTagItem(
                        id: "tokens",
                        label: "Size",
                        valueText: "18K",
                        detailItems: ["18,400 tokens indexed in active memory"]
                    )
                ]
            ),
            makeInactiveColumnTile(
                id: "\(prefix)_context_session_memory",
                title: "Active Workspace Graph",
                topAccessory: .activityRing(activeCount: 3, isSpinning: false),
                tags: [
                    InfoTileTagItem(
                        id: "modules",
                        label: "Modules",
                        count: 3,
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
