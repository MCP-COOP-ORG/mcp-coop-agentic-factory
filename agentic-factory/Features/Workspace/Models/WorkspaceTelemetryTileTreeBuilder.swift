//
//  WorkspaceTelemetryTileTreeBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Строитель 3-уровневого дерева плашек телеметрии ([SUM] -> [TURN] -> [THK]/[DEC]/[EXC]) для вкладки Workspace -> Telemetry (SDD AC-3, AC-4 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Чистый строитель 3-уровневого иерархического дерева плашек телеметрии расхода токенов (`[SUM]` -> `[TURN]` -> `[THK]/[DEC]/[EXC]`) (`AC-3`, `AC-4`).
nonisolated public enum WorkspaceTelemetryTileTreeBuilder: Sendable {
    nonisolated private enum Tokens: Sendable {
        static let rootIndentationLevel = 0
        static let turnIndentationLevel = 1
        static let stepIndentationLevel = 2

        static let tokSuffix = " tok"
        static let openBracket = "["
        static let closeBracket = "]"
        static let closeBracketSpace = "] "
        static let openParen = " ("
        static let closeParen = ")"
        static let newline = "\n"
        static let doubleNewline = "\n\n"
        static let bullet = "• "
        static let bulletNewline = "\n• "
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
        var result: [InfoTileEntity] = []
        result.append(makeSummaryTile(from: snapshot))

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
        let totalDuration = snapshot.totalDurationMilliseconds

        let inputDetails: [String] = [
            "\(Tokens.totalInputPrefix)\(totalUsage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.uncachedInputPrefix)\(totalUsage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheReadPrefix)\(totalUsage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(totalUsage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]

        let cachedDetails: [String] = [
            "\(Tokens.cacheHitRatePrefix)\(totalUsage.cacheHitPercentage)%",
            "\(Tokens.cacheReadPrefix)\(totalUsage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(totalUsage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]

        let outputDetails: [String] = [
            "\(Tokens.outputTokensPrefix)\(totalUsage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.reasoningTokensPrefix)\(totalUsage.reasoningOutputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.totalTokensPrefix)\(totalUsage.totalTokens)\(Tokens.tokSuffix)"
        ]

        let durationDetails: [String] = [
            "\(Tokens.turnsCountPrefix)\(snapshot.turns.count)",
            "\(Tokens.totalStepsPrefix)\(snapshot.totalStepsCount)",
            "\(Tokens.totalToolCallsPrefix)\(snapshot.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: totalDuration))"
        ]

        let tags: [InfoTileTagItem] = [
            InfoTileTagItem(
                category: .inputTokens,
                label: Tokens.tagInLabel,
                valueText: AgentTelemetryTokens.formatCompactTokens(totalUsage.inputTokens),
                detailItems: inputDetails
            ),
            InfoTileTagItem(
                category: .cachedTokens,
                label: Tokens.tagCachedLabel,
                valueText: AgentTelemetryTokens.formatCachedTokens(
                    cached: totalUsage.cacheReadInputTokens,
                    totalInput: totalUsage.inputTokens
                ),
                detailItems: cachedDetails
            ),
            InfoTileTagItem(
                category: .outputTokens,
                label: Tokens.tagOutLabel,
                valueText: AgentTelemetryTokens.formatCompactTokens(totalUsage.outputTokens),
                detailItems: outputDetails
            ),
            InfoTileTagItem(
                category: .duration,
                label: Tokens.tagTurnsLabel,
                valueText: "\(snapshot.turns.count)\(Tokens.middleDot)\(AgentTelemetryTokens.formatDuration(milliseconds: totalDuration))",
                detailItems: durationDetails
            )
        ]

        let passport = [
            "\(Tokens.openBracket)\(AgentTelemetryTokens.badgeSummary)\(Tokens.closeBracketSpace)\(AppStrings.telemetrySessionSummaryTitle) [\(snapshot.agentActor.code)]",
            "\(Tokens.sessionIDPrefix)\(snapshot.sessionID.uuidString)",
            "\(Tokens.agentActorPrefix)\(snapshot.agentActor.code)",
            "\(Tokens.turnsCountPrefix)\(snapshot.turns.count)",
            "\(Tokens.totalStepsPrefix)\(snapshot.totalStepsCount)",
            "\(Tokens.totalToolCallsPrefix)\(snapshot.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: totalDuration))",
            "",
            Tokens.tokenUsageHeader,
            "\(Tokens.bullet)\(Tokens.totalTokensPrefix)\(totalUsage.totalTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.totalInputPrefix)\(totalUsage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.uncachedInputPrefix)\(totalUsage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.cacheReadPrefix)\(totalUsage.cacheReadInputTokens)\(Tokens.tokSuffix) (\(totalUsage.cacheHitPercentage)%)",
            "\(Tokens.bullet)\(Tokens.cacheWritePrefix)\(totalUsage.cacheCreationInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.outputTokensPrefix)\(totalUsage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.reasoningTokensPrefix)\(totalUsage.reasoningOutputTokens)\(Tokens.tokSuffix)"
        ].joined(separator: Tokens.newline)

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
            tags: tags,
            infoTooltip: passport,
            indentationLevel: Tokens.rootIndentationLevel
        )
    }

    // MARK: - Уровень 1: Плашка хода [TURN]

    private static func makeTurnTile(from turn: AgentTelemetryTurnSummary) -> InfoTileEntity {
        let turnUsage = turn.aggregatedUsage
        let turnDuration = turn.totalDurationMilliseconds

        let inputDetails: [String] = [
            "\(Tokens.totalInputPrefix)\(turnUsage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.uncachedInputPrefix)\(turnUsage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheReadPrefix)\(turnUsage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(turnUsage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]

        let cachedDetails: [String] = [
            "\(Tokens.cacheHitRatePrefix)\(turnUsage.cacheHitPercentage)%",
            "\(Tokens.cacheReadPrefix)\(turnUsage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(turnUsage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]

        let outputDetails: [String] = [
            "\(Tokens.outputTokensPrefix)\(turnUsage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.reasoningTokensPrefix)\(turnUsage.reasoningOutputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.totalTokensPrefix)\(turnUsage.totalTokens)\(Tokens.tokSuffix)"
        ]

        let durationDetails: [String] = [
            "\(Tokens.totalStepsPrefix)\(turn.steps.count)",
            "\(Tokens.engineeringModePrefix)\(turn.engineeringMode.rawValue.capitalized)",
            "\(Tokens.totalToolCallsPrefix)\(turn.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: turnDuration))"
        ]

        let tags: [InfoTileTagItem] = [
            InfoTileTagItem(
                category: .inputTokens,
                label: Tokens.tagInLabel,
                valueText: AgentTelemetryTokens.formatCompactTokens(turnUsage.inputTokens),
                detailItems: inputDetails
            ),
            InfoTileTagItem(
                category: .cachedTokens,
                label: Tokens.tagCachedLabel,
                valueText: AgentTelemetryTokens.formatCachedTokens(
                    cached: turnUsage.cacheReadInputTokens,
                    totalInput: turnUsage.inputTokens
                ),
                detailItems: cachedDetails
            ),
            InfoTileTagItem(
                category: .outputTokens,
                label: Tokens.tagOutLabel,
                valueText: AgentTelemetryTokens.formatCompactTokens(turnUsage.outputTokens),
                detailItems: outputDetails
            ),
            InfoTileTagItem(
                category: .duration,
                label: Tokens.tagStepsLabel,
                valueText: "\(turn.steps.count)\(Tokens.middleDot)\(AgentTelemetryTokens.formatDuration(milliseconds: turnDuration))",
                detailItems: durationDetails
            )
        ]

        let passport = [
            "\(Tokens.openBracket)\(AgentTelemetryTokens.badgeTurn)\(Tokens.closeBracketSpace)\(Tokens.turnPrefix)\(turn.turnIndex)",
            "\(Tokens.promptPrefix)\(turn.promptPreview)",
            "\(Tokens.engineeringModePrefix)\(turn.engineeringMode.rawValue.capitalized)",
            "\(Tokens.totalStepsPrefix)\(turn.steps.count)",
            "\(Tokens.totalToolCallsPrefix)\(turn.totalToolCallsCount)",
            "\(Tokens.totalDurationPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: turnDuration))",
            "",
            Tokens.tokenUsageHeader,
            "\(Tokens.bullet)\(Tokens.totalTokensPrefix)\(turnUsage.totalTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.totalInputPrefix)\(turnUsage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.uncachedInputPrefix)\(turnUsage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.cacheReadPrefix)\(turnUsage.cacheReadInputTokens)\(Tokens.tokSuffix) (\(turnUsage.cacheHitPercentage)%)",
            "\(Tokens.bullet)\(Tokens.cacheWritePrefix)\(turnUsage.cacheCreationInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.outputTokensPrefix)\(turnUsage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.reasoningTokensPrefix)\(turnUsage.reasoningOutputTokens)\(Tokens.tokSuffix)"
        ].joined(separator: Tokens.newline)

        let title = "\(Tokens.turnPrefix)\(turn.turnIndex)\(Tokens.colonSpace)\(turn.promptPreview)"

        return InfoTileEntity(
            id: AgentTelemetryTokens.turnTileID(for: turn.id),
            codeBadge: AgentTelemetryTokens.badgeTurn,
            kind: .telemetry,
            title: title,
            pinMode: .none,
            isActive: turn.isRunning,
            topAccessory: .activityRing(
                activeCount: turn.steps.count,
                isSpinning: turn.isRunning
            ),
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: passport,
            indentationLevel: Tokens.turnIndentationLevel
        )
    }

    // MARK: - Уровень 2: Плашка шага [THK] / [DEC] / [EXC]

    private static func makeStepTile(from step: AgentTelemetryStepRecord) -> InfoTileEntity {
        let usage = step.usage

        let inputDetails: [String] = [
            "\(Tokens.totalInputPrefix)\(usage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.uncachedInputPrefix)\(usage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheReadPrefix)\(usage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(usage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]

        let cachedDetails: [String] = [
            "\(Tokens.cacheHitRatePrefix)\(usage.cacheHitPercentage)%",
            "\(Tokens.cacheReadPrefix)\(usage.cacheReadInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.cacheWritePrefix)\(usage.cacheCreationInputTokens)\(Tokens.tokSuffix)"
        ]

        let outputDetails: [String] = [
            "\(Tokens.outputTokensPrefix)\(usage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.reasoningTokensPrefix)\(usage.reasoningOutputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.totalTokensPrefix)\(usage.totalTokens)\(Tokens.tokSuffix)"
        ]

        let speedText = AgentTelemetryTokens.formatTokensPerSecond(
            outputTokens: usage.outputTokens,
            durationMilliseconds: step.durationMilliseconds
        )

        let modelDetails: [String] = [
            "\(Tokens.providerPrefix)\(step.providerKind)",
            "\(Tokens.modelIDPrefix)\(step.modelID)",
            "\(Tokens.engineeringModePrefix)\(step.engineeringMode.rawValue.capitalized)",
            "\(Tokens.systemPromptTokensPrefix)\(step.systemPromptTokens)\(Tokens.tokSuffix)",
            "\(Tokens.ttftPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: step.ttftMilliseconds))",
            "\(Tokens.durationPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: step.durationMilliseconds))",
            "\(Tokens.speedPrefix)\(speedText)",
            "\(Tokens.finishStatusPrefix)\(step.finishStatus.rawValue)"
        ]

        let toolsValueText = "\(step.modelDisplayName)\(Tokens.middleDot)\(Tokens.toolsSummaryPrefix)\(step.toolCallsEmittedCount)\(Tokens.slash)\(step.declaredToolCount)\(Tokens.toolsSummarySuffix)"

        let tags: [InfoTileTagItem] = [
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
            InfoTileTagItem(
                category: .models,
                label: Tokens.tagModelLabel,
                valueText: toolsValueText,
                detailItems: modelDetails
            )
        ]

        let passport = [
            "\(Tokens.openBracket)\(step.moduleKind.rawValue)\(Tokens.closeBracketSpace)\(Tokens.stepPrefix)\(step.stepIndex)",
            "\(Tokens.modelIDPrefix)\(step.modelDisplayName) (\(step.modelID))",
            "\(Tokens.providerPrefix)\(step.providerKind)",
            "\(Tokens.engineeringModePrefix)\(step.engineeringMode.rawValue.capitalized)",
            "\(Tokens.finishStatusPrefix)\(step.finishStatus.rawValue)",
            "\(Tokens.systemPromptTokensPrefix)\(step.systemPromptTokens)\(Tokens.tokSuffix)",
            "\(Tokens.declaredToolsPrefix)\(step.declaredToolCount)",
            "\(Tokens.emittedToolsPrefix)\(step.toolCallsEmittedCount)",
            "\(Tokens.ttftPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: step.ttftMilliseconds))",
            "\(Tokens.durationPrefix)\(AgentTelemetryTokens.formatDuration(milliseconds: step.durationMilliseconds))",
            "\(Tokens.speedPrefix)\(speedText)",
            "",
            Tokens.tokenUsageHeader,
            "\(Tokens.bullet)\(Tokens.totalTokensPrefix)\(usage.totalTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.totalInputPrefix)\(usage.inputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.uncachedInputPrefix)\(usage.uncachedInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.cacheReadPrefix)\(usage.cacheReadInputTokens)\(Tokens.tokSuffix) (\(usage.cacheHitPercentage)%)",
            "\(Tokens.bullet)\(Tokens.cacheWritePrefix)\(usage.cacheCreationInputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.outputTokensPrefix)\(usage.outputTokens)\(Tokens.tokSuffix)",
            "\(Tokens.bullet)\(Tokens.reasoningTokensPrefix)\(usage.reasoningOutputTokens)\(Tokens.tokSuffix)"
        ].joined(separator: Tokens.newline)

        let topAccessory: InfoTileTopAccessory
        if step.finishStatus == .failed {
            topAccessory = .status(.error)
        } else {
            topAccessory = .activityRing(
                activeCount: step.toolCallsEmittedCount > 0 ? step.toolCallsEmittedCount : nil,
                isSpinning: false
            )
        }

        let title = "\(Tokens.stepPrefix)\(step.stepIndex)\(Tokens.middleDot)\(step.modelDisplayName)"

        return InfoTileEntity(
            id: AgentTelemetryTokens.stepTileID(for: step.id),
            codeBadge: step.moduleKind.rawValue,
            kind: .telemetry,
            title: title,
            pinMode: .none,
            isActive: false,
            topAccessory: topAccessory,
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: passport,
            indentationLevel: Tokens.stepIndentationLevel
        )
    }
}
