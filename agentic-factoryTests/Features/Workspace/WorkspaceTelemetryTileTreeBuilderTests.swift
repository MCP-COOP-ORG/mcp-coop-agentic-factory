//
//  WorkspaceTelemetryTileTreeBuilderTests.swift
//  agentic-factoryTests
//  Features/Workspace
//  Модульные тесты Swift Testing для WorkspaceTelemetryTileTreeBuilder, 3-уровневой иерархии плашек ([SUM] -> [TURN] -> [THK]/[DEC]/[EXC]), аудита веса контекста (AC-1..AC-4) и интеграции с WorkspaceViewModel
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("Workspace Telemetry Tile Tree & Context Weight Audit Tests (AC-1..AC-4)", .serialized)
@MainActor
struct WorkspaceTelemetryTileTreeBuilderTests {
    private enum TestTokens {
        static let sessionUUID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        static let turnUUID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        static let step1UUID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        static let step2UUID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!

        static let projectName = "agentic-factory"
        static let promptText = "Refactor Telemetry UI and optimize prompt caching."
        static let modelThinkingID = "anthropic/claude-3-7-sonnet"
        static let modelThinkingName = "Claude 3.7 Sonnet"
        static let modelExecID = "deepseek/deepseek-coder"
        static let modelExecName = "DeepSeek Coder"
        static let providerKind = "Anthropic"

        static let rootID = "graph:index"
        static let modID = "module:core-runtime"
        static let conID = "contract:core-runtime"
    }

    // MARK: - 1. Пустой снимок сессии (AgentSessionTelemetrySnapshot.empty)

    @Test("AC-3: Empty session snapshot builds exactly 1 pinned summary tile with 4 tags")
    func emptySnapshotBuildsSummaryTile() {
        let snapshot = AgentSessionTelemetrySnapshot.empty(
            sessionID: TestTokens.sessionUUID,
            agentActor: .mainAgent
        )
        let tiles = WorkspaceTelemetryTileTreeBuilder.buildTiles(from: snapshot)

        #expect(tiles.count == 1)

        let summaryTile = tiles[0]
        #expect(summaryTile.id == AgentTelemetryTokens.summaryTileID(for: .mainAgent))
        #expect(summaryTile.indentationLevel == 0)
        #expect(summaryTile.pinMode == .pinnedLocked)
        #expect(summaryTile.codeBadge == "[SUM]")
        #expect(summaryTile.kind == .telemetry)
        #expect(summaryTile.isActive == false)
        #expect(summaryTile.topAccessory == .activityRing(activeCount: nil, isSpinning: false))
        #expect(summaryTile.bottomAccessory == .info)

        // 4 гармонизированных чипа: In, Cached, Out, Turns
        let tagCategories = summaryTile.tags.map(\.category)
        #expect(tagCategories == [.inputTokens, .cachedTokens, .outputTokens, .duration])

        let inChip = summaryTile.tags.first { $0.category == .inputTokens }
        #expect(inChip?.valueText == "0")

        let cachedChip = summaryTile.tags.first { $0.category == .cachedTokens }
        #expect(cachedChip?.valueText == "0 (0%)")

        let outChip = summaryTile.tags.first { $0.category == .outputTokens }
        #expect(outChip?.valueText == "0")

        let durationChip = summaryTile.tags.first { $0.category == .duration }
        #expect(durationChip?.valueText == "0 · 0s")

        #expect(summaryTile.infoTooltip?.contains("Session Summary [MA]") == true)
        #expect(summaryTile.infoTooltip?.contains("Token Usage:") == true)
    }

    // MARK: - 2. 3-уровневая иерархия ([SUM] -> [TURN] -> [THK]/[DEC]/[EXC])

    @Test("AC-3, AC-4: Builds 3-level hierarchy for active turn and 2 steps with spinning indicator and passports")
    func builds3LevelHierarchyWithStepPassports() {
        let step1Usage = LLMTokenUsage(
            inputTokens: 10_000,
            outputTokens: 500,
            cacheReadInputTokens: 7_500,
            cacheCreationInputTokens: 500,
            reasoningOutputTokens: 200
        )
        let step1 = AgentTelemetryStepRecord(
            id: TestTokens.step1UUID,
            projectName: TestTokens.projectName,
            sessionID: TestTokens.sessionUUID,
            turnID: TestTokens.turnUUID,
            turnIndex: 1,
            promptPreview: TestTokens.promptText,
            stepIndex: 1,
            agentActor: .mainAgent,
            engineeringMode: .graph,
            moduleKind: .thinking,
            providerKind: TestTokens.providerKind,
            modelID: TestTokens.modelThinkingID,
            modelDisplayName: TestTokens.modelThinkingName,
            usage: step1Usage,
            systemPromptTokens: 1_200,
            declaredToolCount: 8,
            toolCallsEmittedCount: 2,
            ttftMilliseconds: 450,
            durationMilliseconds: 1_800,
            finishStatus: .completed
        )

        let step2Usage = LLMTokenUsage(
            inputTokens: 8_000,
            outputTokens: 1_200,
            cacheReadInputTokens: 6_000,
            cacheCreationInputTokens: 0,
            reasoningOutputTokens: 0
        )
        let step2 = AgentTelemetryStepRecord(
            id: TestTokens.step2UUID,
            projectName: TestTokens.projectName,
            sessionID: TestTokens.sessionUUID,
            turnID: TestTokens.turnUUID,
            turnIndex: 1,
            promptPreview: TestTokens.promptText,
            stepIndex: 2,
            agentActor: .mainAgent,
            engineeringMode: .graph,
            moduleKind: .execution,
            providerKind: TestTokens.providerKind,
            modelID: TestTokens.modelExecID,
            modelDisplayName: TestTokens.modelExecName,
            usage: step2Usage,
            systemPromptTokens: 1_200,
            declaredToolCount: 8,
            toolCallsEmittedCount: 0,
            ttftMilliseconds: 300,
            durationMilliseconds: 2_400,
            finishStatus: .failed
        )

        let turn = AgentTelemetryTurnSummary(
            id: TestTokens.turnUUID,
            turnIndex: 1,
            promptPreview: TestTokens.promptText,
            agentActor: .mainAgent,
            engineeringMode: .graph,
            isRunning: true,
            steps: [step1, step2]
        )

        let snapshot = AgentSessionTelemetrySnapshot(
            sessionID: TestTokens.sessionUUID,
            agentActor: .mainAgent,
            turns: [turn]
        )

        let tiles = WorkspaceTelemetryTileTreeBuilder.buildTiles(from: snapshot)
        #expect(tiles.count == 4)

        // Проверка уровней иерархии: [SUM] (0), [TURN] (1), [THK] (2), [EXC] (2)
        #expect(tiles.map(\.indentationLevel) == [0, 1, 2, 2])
        #expect(tiles.map(\.codeBadge) == ["[SUM]", "[TURN]", "[THK]", "[EXC]"])
        #expect(tiles.allSatisfy { $0.kind == .telemetry })

        // 1. Уровень 0 [SUM]: вращающийся индикатор активности, агрегированные метрики
        let sumTile = tiles[0]
        #expect(sumTile.isActive == true)
        #expect(sumTile.topAccessory == .activityRing(activeCount: 1, isSpinning: true))
        let sumIn = sumTile.tags.first { $0.category == .inputTokens }
        #expect(sumIn?.valueText == "18.0K")
        let sumCached = sumTile.tags.first { $0.category == .cachedTokens }
        #expect(sumCached?.valueText == "13.5K (75%)")
        let sumOut = sumTile.tags.first { $0.category == .outputTokens }
        #expect(sumOut?.valueText == "1.7K")
        let sumDuration = sumTile.tags.first { $0.category == .duration }
        #expect(sumDuration?.valueText == "1 · 4.2s")

        // 2. Уровень 1 [TURN]: отображение номера хода и превью промпта
        let turnTile = tiles[1]
        #expect(turnTile.id == AgentTelemetryTokens.turnTileID(for: TestTokens.turnUUID))
        #expect(turnTile.title.contains("Turn #1"))
        #expect(turnTile.isActive == true)
        #expect(turnTile.topAccessory == .activityRing(activeCount: 2, isSpinning: true))
        let turnStepChip = turnTile.tags.first { $0.category == .duration }
        #expect(turnStepChip?.valueText == "2 · 4.2s")
        #expect(turnTile.infoTooltip?.contains("Prompt: Refactor Telemetry UI") == true)
        #expect(turnTile.infoTooltip?.contains("Engineering Mode: Graph") == true)

        // 3. Уровень 2 [THK]: успешный шаг, 4 чипа, чип модели со счетчиком инструментов
        let step1Tile = tiles[2]
        #expect(step1Tile.id == AgentTelemetryTokens.stepTileID(for: TestTokens.step1UUID))
        #expect(step1Tile.title.contains("Step #1"))
        #expect(step1Tile.title.contains(TestTokens.modelThinkingName))
        #expect(step1Tile.topAccessory == .activityRing(activeCount: 2, isSpinning: false))
        let step1ModelChip = step1Tile.tags.first { $0.category == .models }
        #expect(step1ModelChip?.valueText?.contains("Tools (2/8)") == true)
        #expect(step1Tile.infoTooltip?.contains("Model ID: Claude 3.7 Sonnet (anthropic/claude-3-7-sonnet)") == true)
        #expect(step1Tile.infoTooltip?.contains("TTFT: 450ms") == true)
        #expect(step1Tile.infoTooltip?.contains("Duration: 1.8s") == true)

        // 4. Уровень 2 [EXC]: завершился ошибкой -> статус ошибки в правом верхнем слоте
        let step2Tile = tiles[3]
        #expect(step2Tile.id == AgentTelemetryTokens.stepTileID(for: TestTokens.step2UUID))
        #expect(step2Tile.title.contains("Step #2"))
        #expect(step2Tile.topAccessory == .status(.error))
        #expect(step2Tile.infoTooltip?.contains("Finish Status: failed") == true)
    }

    // MARK: - 3. Бейдж Tokens во вкладке Context (AC-1)

    @Test("AC-1: Context tree builder renders Tokens chips with progressive disclosure details on all nodes")
    func contextTreeBuilderRendersTokensChips() {
        let rootNode = ContextGraphNodeDescriptor(
            id: TestTokens.rootID,
            fileStem: "index",
            kind: .index,
            layer: .crossCutting,
            title: "index.md",
            summaryText: "Root map",
            markdownBody: "# Index",
            updatedAt: "2026-11-09",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/index.md",
            relativeDisplayPath: ".context/index.md",
            markdownTokens: 420,
            querySliceTokens: 420
        )
        let modNode = ContextGraphNodeDescriptor(
            id: TestTokens.modID,
            fileStem: "mod-core-runtime",
            kind: .module,
            layer: .core,
            title: "Core Runtime",
            summaryText: "Kernel module",
            markdownBody: "# Core Runtime",
            updatedAt: "2026-11-09",
            tags: [],
            sourceFiles: ["Core/Runtime/Kernel.swift"],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/mod.md",
            relativeDisplayPath: ".context/entities/modules/mod.md",
            markdownTokens: 1_250,
            querySliceTokens: 2_800
        )
        let conNode = ContextGraphNodeDescriptor(
            id: TestTokens.conID,
            fileStem: "con-core-runtime",
            kind: .contract,
            layer: .core,
            title: "Core Contract",
            summaryText: "Contract descriptor",
            markdownBody: "# Contract",
            updatedAt: "2026-11-09",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/con.md",
            relativeDisplayPath: ".context/entities/contracts/con.md",
            markdownTokens: 850,
            querySliceTokens: 1_400
        )

        let snapshot = ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [TestTokens.modID: modNode, TestTokens.conID: conNode],
            orderedNodes: [modNode, conNode],
            systemPromptIndexTokens: 120,
            indexMarkdownTokens: 420,
            totalMarkdownTokens: 2_520
        )

        let tiles = WorkspaceContextTileTreeBuilder.makeContextTiles(from: snapshot)
        #expect(tiles.count == 3)

        // Проверка корневой плитки [INDEX]
        let indexTile = tiles[0]
        let indexTokensChip = indexTile.tags.first { $0.category == .tokens }
        #expect(indexTokensChip != nil)
        #expect(indexTokensChip?.valueText == "420")
        #expect(indexTokensChip?.detailItems.count == 3)
        #expect(indexTokensChip?.detailItems[0] == "System Prompt Header (<context_graph_index>): 120 tok")
        #expect(indexTokensChip?.detailItems[1] == "Direct index.md (read_file): 420 tok")
        #expect(indexTokensChip?.detailItems[2] == "Full Graph (.md sum): 2520 tok")
        #expect(indexTile.infoTooltip?.contains("Token Weight Audit:") == true)
        #expect(indexTile.infoTooltip?.contains("System Prompt Header (<context_graph_index>): 120 tok") == true)

        // Проверка плитки модуля [MOD]
        let modTile = tiles[1]
        let modTokensChip = modTile.tags.first { $0.category == .tokens }
        #expect(modTokensChip != nil)
        #expect(modTokensChip?.valueText == "1.3K")
        #expect(modTokensChip?.detailItems.count == 2)
        #expect(modTokensChip?.detailItems[0] == "Direct .md (read_file): 1250 tok")
        #expect(modTokensChip?.detailItems[1] == "Graph Slice (query_context): 2800 tok")
        #expect(modTile.infoTooltip?.contains("Token Weight Audit:") == true)
        #expect(modTile.infoTooltip?.contains("Graph Slice (query_context): 2800 tok") == true)
    }

    // MARK: - 4. Интеграция с WorkspaceViewModel

    @Test("AC-2, AC-6: WorkspaceViewModel exposes Telemetry tab and applies live session telemetry snapshot")
    func workspaceViewModelTelemetryIntegration() {
        let viewModel = WorkspaceViewModel()

        // 4-я вкладка доступна в списке вкладок
        #expect(viewModel.availableTabs.contains(.telemetry))
        #expect(viewModel.columns(for: .telemetry).count == 1)
        #expect(viewModel.columns(for: .telemetry)[0].kind == .telemetry)

        // По умолчанию отображается начальная плашка [SUM] со счётчиками 0
        let initialTelemetryTiles = viewModel.activeSession.tileListState(for: .telemetry, kind: .telemetry).items
        #expect(initialTelemetryTiles.count == 1)
        #expect(initialTelemetryTiles[0].codeBadge == "[SUM]")

        // Применяем обновленный снимок телеметрии
        let turn = AgentTelemetryTurnSummary(
            id: TestTokens.turnUUID,
            turnIndex: 1,
            promptPreview: TestTokens.promptText,
            agentActor: .mainAgent,
            engineeringMode: .loop,
            isRunning: false,
            steps: [
                AgentTelemetryStepRecord(
                    id: TestTokens.step1UUID,
                    projectName: TestTokens.projectName,
                    sessionID: TestTokens.sessionUUID,
                    turnID: TestTokens.turnUUID,
                    turnIndex: 1,
                    promptPreview: TestTokens.promptText,
                    stepIndex: 1,
                    agentActor: .mainAgent,
                    engineeringMode: .loop,
                    moduleKind: .thinking,
                    providerKind: TestTokens.providerKind,
                    modelID: TestTokens.modelThinkingID,
                    modelDisplayName: TestTokens.modelThinkingName,
                    usage: LLMTokenUsage(inputTokens: 5_000, outputTokens: 800, cacheReadInputTokens: 3_000),
                    systemPromptTokens: 800,
                    declaredToolCount: 4,
                    toolCallsEmittedCount: 1,
                    ttftMilliseconds: 250,
                    durationMilliseconds: 1_200,
                    finishStatus: .completed
                )
            ]
        )
        let activeSnapshot = AgentSessionTelemetrySnapshot(
            sessionID: TestTokens.sessionUUID,
            agentActor: .mainAgent,
            turns: [turn]
        )

        viewModel.applySessionTelemetry([.mainAgent: activeSnapshot])

        let updatedTiles = viewModel.activeSession.tileListState(for: .telemetry, kind: .telemetry).items
        #expect(updatedTiles.count == 3) // [SUM], [TURN], [THK]
        #expect(updatedTiles.map(\.codeBadge) == ["[SUM]", "[TURN]", "[THK]"])

        let updatedSumIn = updatedTiles[0].tags.first { $0.category == .inputTokens }
        #expect(updatedSumIn?.valueText == "5.0K")

        let updatedSumCached = updatedTiles[0].tags.first { $0.category == .cachedTokens }
        #expect(updatedSumCached?.valueText == "3.0K (60%)")

        // Проверяем одиночный метод применения телеметрии по агенту
        viewModel.applyAgentTelemetry(.empty(sessionID: TestTokens.sessionUUID, agentActor: .mainAgent))
        let resetTiles = viewModel.activeSession.tileListState(for: .telemetry, kind: .telemetry).items
        #expect(resetTiles.count == 1)
        #expect(resetTiles[0].codeBadge == "[SUM]")
    }

    // MARK: - 5. 5-контурная аналитика и строка локальной экономии токенов (SDD con-runtime-agent-caching AC-6)

    @Test("AC-6: 5-contour cache analytics preserves 4 chips and embeds localized Saved Locally summary in tooltip and Cached chip details")
    func fiveContourCacheAnalyticsEmbedsSavedLocallySummary() {
        let analytics = AgentStepCacheAnalytics(
            windowState: .hot,
            cacheBustReason: .none,
            prefixHash: "a1b2c3d4e5f6",
            isSystemPromptPinned: true,
            branchIsolatedSavedTokens: 400,
            progressiveDisclosureSavedTokens: 1_100,
            readCacheSavedTokens: 300,
            compactionApplied: true,
            compactedMessagesCount: 1,
            compactionSavedTokens: 700
        )
        #expect(analytics.totalLocallySavedTokens == 2_500)

        let step = AgentTelemetryStepRecord(
            id: TestTokens.step1UUID,
            projectName: TestTokens.projectName,
            sessionID: TestTokens.sessionUUID,
            turnID: TestTokens.turnUUID,
            turnIndex: 1,
            promptPreview: TestTokens.promptText,
            stepIndex: 1,
            agentActor: .mainAgent,
            engineeringMode: .graph,
            moduleKind: .thinking,
            providerKind: TestTokens.providerKind,
            modelID: TestTokens.modelThinkingID,
            modelDisplayName: TestTokens.modelThinkingName,
            usage: LLMTokenUsage(inputTokens: 12_000, outputTokens: 600, cacheReadInputTokens: 9_000),
            systemPromptTokens: 1_200,
            declaredToolCount: 6,
            toolCallsEmittedCount: 1,
            ttftMilliseconds: 350,
            durationMilliseconds: 1_400,
            finishStatus: .completed,
            cacheAnalytics: analytics
        )

        let turn = AgentTelemetryTurnSummary(
            id: TestTokens.turnUUID,
            turnIndex: 1,
            promptPreview: TestTokens.promptText,
            agentActor: .mainAgent,
            engineeringMode: .graph,
            isRunning: false,
            steps: [step]
        )
        #expect(turn.totalLocallySavedTokens == 2_500)

        let snapshot = AgentSessionTelemetrySnapshot(
            sessionID: TestTokens.sessionUUID,
            agentActor: .mainAgent,
            turns: [turn]
        )
        #expect(snapshot.totalLocallySavedTokens == 2_500)

        let tiles = WorkspaceTelemetryTileTreeBuilder.buildTiles(from: snapshot)
        #expect(tiles.count == 3) // [SUM], [TURN], [THK]

        let expectedSavedLine = "\(AppStrings.resolvedTelemetrySavedLocallyPrefix())2500 tok"

        // 1. Уровень 0 [SUM]: ровно 4 чипа, строка локальной экономии в infoTooltip и в detailItems Cached-чипа
        let sumTile = tiles[0]
        #expect(sumTile.codeBadge == "[SUM]")
        #expect(sumTile.tags.count == 4)
        let sumCachedChip = sumTile.tags.first { $0.category == .cachedTokens }
        #expect(sumCachedChip?.detailItems.contains(where: { $0.contains(expectedSavedLine) }) == true)
        #expect(sumTile.infoTooltip?.contains(expectedSavedLine) == true)

        // 2. Уровень 1 [TURN]: ровно 4 чипа, строка локальной экономии в infoTooltip и в detailItems Cached-чипа
        let turnTile = tiles[1]
        #expect(turnTile.codeBadge == "[TURN]")
        #expect(turnTile.tags.count == 4)
        let turnCachedChip = turnTile.tags.first { $0.category == .cachedTokens }
        #expect(turnCachedChip?.detailItems.contains(where: { $0.contains(expectedSavedLine) }) == true)
        #expect(turnTile.infoTooltip?.contains(expectedSavedLine) == true)

        // 3. Уровень 2 [THK]: ровно 4 чипа, строка локальной экономии в infoTooltip и в detailItems Cached-чипа
        let thkTile = tiles[2]
        #expect(thkTile.codeBadge == "[THK]")
        #expect(thkTile.tags.count == 4)
        let thkCachedChip = thkTile.tags.first { $0.category == .cachedTokens }
        #expect(thkCachedChip?.detailItems.contains(where: { $0.contains(expectedSavedLine) }) == true)
        #expect(thkTile.infoTooltip?.contains(expectedSavedLine) == true)
    }
}
