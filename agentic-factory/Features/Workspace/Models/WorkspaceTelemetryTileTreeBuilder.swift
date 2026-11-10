//
//  WorkspaceTelemetryTileTreeBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Строитель 3-уровневого дерева плашек телеметрии ([SUM] -> [TURN] -> [THK]/[DEC]/[EXC]) для вкладки Workspace -> Telemetry (SDD AC-3, AC-4 / SRP / DRY / Sendable / Zero Magic)
//

import Foundation

/// Чистый строитель 3-уровневого иерархического дерева плашек телеметрии расхода токенов (`[SUM]` -> `[TURN]` -> `[THK]/[DEC]/[EXC]`) (`AC-3`, `AC-4`).
nonisolated public enum WorkspaceTelemetryTileTreeBuilder: Sendable {
    nonisolated private enum Tokens: Sendable {
        static let rootIndentationLevel = 0
        static let turnIndentationLevel = 1
        static let stepIndentationLevel = 2

        static let tokSuffix = " tok"
        static let closeBracketSpace = "\(InfoTileSyntaxTokens.codeClosingBracket) "
        static let middleDot = " · "
        static let turnPrefix = "Turn #"
        static let stepPrefix = "Step #"
        static let colonSpace = ": "

        static let tagInLabel = AppStrings.telemetryTagInputLabel
        static let tagCachedLabel = AppStrings.telemetryTagCachedLabel
        static let tagOutLabel = AppStrings.telemetryTagOutputLabel
        static let tagTurnsLabel = AppStrings.telemetryTagTurnsLabel
        static let tagStepsLabel = AppStrings.telemetryTagStepsLabel
        static let tagModelLabel = AppStrings.telemetryTagModelLabel

        static let totalInputPrefix = "Total Input: "
        static let uncachedInputPrefix = "Uncached Input: "
        static let cacheReadPrefix = "Cache Read: "
        static let cacheWritePrefix = "Cache Write: "
        static let cacheHitRatePrefix = "Cache Hit Rate: "
        static let outputTokensPrefix = "Output Tokens: "
        static let reasoningTokensPrefix = "Reasoning Tokens: "
        static let totalTokensPrefix = "Total Tokens: "

        static let turnsCountPrefix = "Turns: "
        static let totalStepsPrefix = "Total LLM Steps: "
        static let totalToolCallsPrefix = "Total Tool Calls: "
        static let totalDurationPrefix = "Total Duration: "
        static let engineeringModePrefix = "Engineering Mode: "
        static let toolsSummaryPrefix = "Tools ("
        static let slash = "/"
        static let toolsSummarySuffix = ")"

        static let providerPrefix = "Provider: "
        static let modelIDPrefix = "Model ID: "
        static let systemPromptTokensPrefix = "System Prompt Tokens: "
        static let declaredToolsPrefix = "Declared Tools: "
        static let emittedToolsPrefix = "Emitted Tool Calls: "
        static let ttftPrefix = "TTFT: "
        static let durationPrefix = "Duration: "
        static let speedPrefix = "Speed: "
        static let finishStatusPrefix = "Finish Status: "
        static let sessionIDPrefix = "Session ID: "
        static let agentActorPrefix = "Agent Actor: "
        static let promptPrefix = "Prompt: "
        static let tokenUsageHeader = "Token Usage:"
    }

    /// Формирует плоский упорядоченный список информационных плиток (`InfoTileEntity`) с 3 уровнями иерархии (`indentationLevel: 0..2`).
    /// Корневая плашка `[SUM]` отображается всегда (даже в пустой сессии с `0` счётчиками).
    public static func buildTiles(from snapshot: AgentSessionTelemetrySnapshot) -> [InfoTileEntity] {
        var result: [InfoTileEntity] = [makeSummaryTile(from: snapshot)]
        for turn in snapshot.turns {
            result.append(makeTurnTile(from: turn))
            for step in turn.steps {
                result.append(makeStepTile(from: step))
            }
        }
        return result
    }

    // MARK: - Уровень 0: Сводная плашка сессии [SUM]

    private static func makeSummaryTile(from snapshot: AgentSessionTelemetrySnapshot) -> InfoTileEntity {
        let totalUsage = snapshot.totalUsage
        let locallySaved = snapshot.totalLocallySavedTokens
        let totalDuration = snapshot.totalDurationMilliseconds
        let formattedDuration = AgentTelemetryTokens.formatDuration(milliseconds: totalDuration)

        let durationDetails: [String] = [
            "\(Tokens.turnsCountPrefix)\(snapshot.turns.count)",
            "\(Tokens.totalStepsPrefix)\(snapshot.totalStepsCount)",
            "\(Tokens.totalToolCallsPrefix)\(snapshot.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(formattedDuration)"
        ]
        let trailingTag = InfoTileTagItem(
            category: .duration,
            label: Tokens.tagTurnsLabel,
            valueText: "\(snapshot.turns.count)\(Tokens.middleDot)\(formattedDuration)",
            detailItems: durationDetails
        )

        let headerLines: [String] = [
            "\(InfoTileSyntaxTokens.formatBracketedCode(AgentTelemetryTokens.badgeSummary)) \(AppStrings.telemetrySessionSummaryTitle) \(InfoTileSyntaxTokens.formatBracketedCode(snapshot.agentActor.code))",
            "\(Tokens.sessionIDPrefix)\(snapshot.sessionID.uuidString)",
            "\(Tokens.agentActorPrefix)\(snapshot.agentActor.code)",
            "\(Tokens.turnsCountPrefix)\(snapshot.turns.count)",
            "\(Tokens.totalStepsPrefix)\(snapshot.totalStepsCount)",
            "\(Tokens.totalToolCallsPrefix)\(snapshot.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(formattedDuration)"
        ]

        return InfoTileEntity(
            id: AgentTelemetryTokens.summaryTileID(for: snapshot.agentActor),
            codeBadge: AgentTelemetryTokens.badgeSummary,
            kind: .telemetry,
            title: AppStrings.telemetrySessionSummaryTitle,
            pinMode: .pinnedLocked,
            isActive: snapshot.isAnyTurnRunning,
            topAccessory: .activityRing(
                activeCount: snapshot.turns.isEmpty ? nil : snapshot.turns.count,
                isSpinning: snapshot.isAnyTurnRunning
            ),
            bottomAccessory: .info,
            tags: makeTokenUsageTags(
                from: totalUsage,
                locallySavedTokens: locallySaved,
                trailingTag: trailingTag
            ),
            infoTooltip: makePassport(
                headerLines: headerLines,
                usage: totalUsage,
                locallySavedTokens: locallySaved
            ),
            indentationLevel: Tokens.rootIndentationLevel
        )
    }

    // MARK: - Уровень 1: Плашка хода [TURN]

    private static func makeTurnTile(from turn: AgentTelemetryTurnSummary) -> InfoTileEntity {
        let turnUsage = turn.aggregatedUsage
        let locallySaved = turn.totalLocallySavedTokens
        let formattedDuration = AgentTelemetryTokens.formatDuration(milliseconds: turn.totalDurationMilliseconds)
        let modeTitle = turn.engineeringMode.rawValue.capitalized

        let durationDetails: [String] = [
            "\(Tokens.totalStepsPrefix)\(turn.steps.count)",
            "\(Tokens.engineeringModePrefix)\(modeTitle)",
            "\(Tokens.totalToolCallsPrefix)\(turn.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(formattedDuration)"
        ]
        let trailingTag = InfoTileTagItem(
            category: .duration,
            label: Tokens.tagStepsLabel,
            valueText: "\(turn.steps.count)\(Tokens.middleDot)\(formattedDuration)",
            detailItems: durationDetails
        )

        let headerLines: [String] = [
            "\(InfoTileSyntaxTokens.formatBracketedCode(AgentTelemetryTokens.badgeTurn)) \(Tokens.turnPrefix)\(turn.turnIndex)",
            "\(Tokens.promptPrefix)\(turn.promptPreview)",
            "\(Tokens.engineeringModePrefix)\(modeTitle)",
            "\(Tokens.totalStepsPrefix)\(turn.steps.count)",
            "\(Tokens.totalToolCallsPrefix)\(turn.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(formattedDuration)"
        ]

        return InfoTileEntity(
            id: AgentTelemetryTokens.turnTileID(for: turn.id),
            codeBadge: AgentTelemetryTokens.badgeTurn,
            kind: .telemetry,
            title: "\(Tokens.turnPrefix)\(turn.turnIndex)\(Tokens.colonSpace)\(turn.promptPreview)",
            pinMode: .none,
            isActive: turn.isRunning,
            topAccessory: .activityRing(
                activeCount: turn.steps.count,
                isSpinning: turn.isRunning
            ),
            bottomAccessory: .info,
            tags: makeTokenUsageTags(
                from: turnUsage,
                locallySavedTokens: locallySaved,
                trailingTag: trailingTag
            ),
            infoTooltip: makePassport(
                headerLines: headerLines,
                usage: turnUsage,
                locallySavedTokens: locallySaved
            ),
            indentationLevel: Tokens.turnIndentationLevel
        )
    }

    // MARK: - Уровень 2: Плашка шага [THK] / [DEC] / [EXC]

    private static func makeStepTile(from step: AgentTelemetryStepRecord) -> InfoTileEntity {
        let usage = step.usage
        let locallySaved = step.cacheAnalytics.totalLocallySavedTokens
        let formattedTTFT = AgentTelemetryTokens.formatDuration(milliseconds: step.ttftMilliseconds)
        let formattedDuration = AgentTelemetryTokens.formatDuration(milliseconds: step.durationMilliseconds)
        let speedText = AgentTelemetryTokens.formatTokensPerSecond(
            outputTokens: usage.outputTokens,
            durationMilliseconds: step.durationMilliseconds
        )
        let modeTitle = step.engineeringMode.rawValue.capitalized

        let modelDetails: [String] = [
            "\(Tokens.providerPrefix)\(step.providerKind)",
            "\(Tokens.modelIDPrefix)\(step.modelID)",
            "\(Tokens.engineeringModePrefix)\(modeTitle)",
            "\(Tokens.systemPromptTokensPrefix)\(step.systemPromptTokens)\(Tokens.tokSuffix)",
            "\(Tokens.ttftPrefix)\(formattedTTFT)",
            "\(Tokens.durationPrefix)\(formattedDuration)",
            "\(Tokens.speedPrefix)\(speedText)",
            "\(Tokens.finishStatusPrefix)\(step.finishStatus.rawValue)"
        ]
        let toolsValueText = "\(step.modelDisplayName)\(Tokens.middleDot)\(Tokens.toolsSummaryPrefix)\(step.toolCallsEmittedCount)\(Tokens.slash)\(step.declaredToolCount)\(Tokens.toolsSummarySuffix)"
        let trailingTag = InfoTileTagItem(
            category: .models,
            label: Tokens.tagModelLabel,
            valueText: toolsValueText,
            detailItems: modelDetails
        )

        let headerLines: [String] = [
            "\(InfoTileSyntaxTokens.formatBracketedCode(step.moduleKind.rawValue)) \(Tokens.stepPrefix)\(step.stepIndex)",
            "\(Tokens.modelIDPrefix)\(step.modelDisplayName) (\(step.modelID))",
            "\(Tokens.providerPrefix)\(step.providerKind)",
            "\(Tokens.engineeringModePrefix)\(modeTitle)",
            "\(Tokens.finishStatusPrefix)\(step.finishStatus.rawValue)",
            "\(Tokens.systemPromptTokensPrefix)\(step.systemPromptTokens)\(Tokens.tokSuffix)",
            "\(Tokens.declaredToolsPrefix)\(step.declaredToolCount)",
            "\(Tokens.emittedToolsPrefix)\(step.toolCallsEmittedCount)",
            "\(Tokens.ttftPrefix)\(formattedTTFT)",
            "\(Tokens.durationPrefix)\(formattedDuration)",
            "\(Tokens.speedPrefix)\(speedText)"
        ]

        let topAccessory: InfoTileTopAccessory = if step.finishStatus == .failed {
            .status(.error)
        } else {
            .activityRing(
                activeCount: step.toolCallsEmittedCount > 0 ? step.toolCallsEmittedCount : nil,
                isSpinning: false
            )
        }

        return InfoTileEntity(
            id: AgentTelemetryTokens.stepTileID(for: step.id),
            codeBadge: step.moduleKind.rawValue,
            kind: .telemetry,
            title: "\(Tokens.stepPrefix)\(step.stepIndex)\(Tokens.middleDot)\(step.modelDisplayName)",
            pinMode: .none,
            isActive: false,
            topAccessory: topAccessory,
            bottomAccessory: .info,
            tags: makeTokenUsageTags(
                from: usage,
                locallySavedTokens: locallySaved,
                trailingTag: trailingTag
            ),
            infoTooltip: makePassport(
                headerLines: headerLines,
                usage: usage,
                locallySavedTokens: locallySaved
            ),
            indentationLevel: Tokens.stepIndentationLevel
        )
    }

    // MARK: - Единые переиспользуемые построители чипов и паспорта токенов (100% DRY)

    private static func makeTokenUsageTags(
        from usage: LLMTokenUsage,
        locallySavedTokens: Int,
        trailingTag: InfoTileTagItem
    ) -> [InfoTileTagItem] {
        let savedLocallyPrefix = AppStrings.resolvedTelemetrySavedLocallyPrefix()
        let safeLocallySaved = max(0, locallySavedTokens)
        let inputDetails: [String] = [
            "\(Tokens.totalInputPrefix)\(usage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.uncachedInputPrefix)\(usage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheReadPrefix)\(usage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(usage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]
        let cachedDetails: [String] = [
            "\(Tokens.cacheHitRatePrefix)\(usage.cacheHitPercentage)\(AgentTelemetryTokens.percentSuffix)",
            "\(Tokens.cacheReadPrefix)\(usage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(usage.cacheCreationInputTokens)\(Tokens.tokSuffix)",
            "\(savedLocallyPrefix)\(safeLocallySaved)\(Tokens.tokSuffix)"
        ]
        let outputDetails: [String] = [
            "\(Tokens.outputTokensPrefix)\(usage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.reasoningTokensPrefix)\(usage.reasoningOutputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.totalTokensPrefix)\(usage.totalTokens)\(Tokens.tokSuffix)"
        ]

        return [
            InfoTileTagItem(
                category: .inputTokens,
                label: Tokens.tagInLabel,
                valueText: AgentTelemetryTokens.formatCompactTokens(usage.inputTokens),
                detailItems: inputDetails
            ),
            InfoTileTagItem(
                category: .cachedTokens,
                label: Tokens.tagCachedLabel,
                valueText: AgentTelemetryTokens.formatCachedTokens(
                    cached: usage.cacheReadInputTokens,
                    totalInput: usage.inputTokens
                ),
                detailItems: cachedDetails
            ),
            InfoTileTagItem(
                category: .outputTokens,
                label: Tokens.tagOutLabel,
                valueText: AgentTelemetryTokens.formatCompactTokens(usage.outputTokens),
                detailItems: outputDetails
            ),
            trailingTag
        ]
    }

    private static func makePassport(
        headerLines: [String],
        usage: LLMTokenUsage,
        locallySavedTokens: Int
    ) -> String {
        let bullet = InfoTileSyntaxTokens.tooltipBulletPrefix
        let savedLocallyPrefix = AppStrings.resolvedTelemetrySavedLocallyPrefix()
        let safeLocallySaved = max(0, locallySavedTokens)
        let usageLines: [String] = [
            "",
            Tokens.tokenUsageHeader,
            "\(bullet)\(Tokens.totalTokensPrefix)\(usage.totalTokens)\(Tokens.tokSuffix)",
            "\(bullet)\(Tokens.totalInputPrefix)\(usage.inputTokens)\(Tokens.tokSuffix)",
            "\(bullet)\(Tokens.uncachedInputPrefix)\(usage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(bullet)\(Tokens.cacheReadPrefix)\(usage.cacheReadInputTokens)\(Tokens.tokSuffix) (\(usage.cacheHitPercentage)\(AgentTelemetryTokens.percentSuffix))",
            "\(bullet)\(Tokens.cacheWritePrefix)\(usage.cacheCreationInputTokens)\(Tokens.tokSuffix)",
            "\(bullet)\(savedLocallyPrefix)\(safeLocallySaved)\(Tokens.tokSuffix)",
            "\(bullet)\(Tokens.outputTokensPrefix)\(usage.outputTokens)\(Tokens.tokSuffix)",
            "\(bullet)\(Tokens.reasoningTokensPrefix)\(usage.reasoningOutputTokens)\(Tokens.tokSuffix)"
        ]
        return (headerLines + usageLines).joined(separator: InfoTileSyntaxTokens.tooltipLineSeparator)
    }
}
