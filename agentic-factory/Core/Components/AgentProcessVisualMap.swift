//
//  AgentProcessVisualMap.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Расширяемая визуальная карта процессов агента: иконки инструмента, активности и цвета акцента (AC-5 / Open-Closed Principle / Sendable / Zero Magic)
//

import Foundation
import SwiftUI

/// Дескриптор визуального представления шага или процесса агента (`AC-5`, `OCP`).
public struct AgentProcessVisualDescriptor: Sendable {
    /// Иконка самого инструмента / сущности слева в строке аккордеона.
    public let leadingSymbol: String
    /// Графическая иконка выполняемого процесса справа (лупа анализа, карандаш правок, терминал, мозг и т.д.).
    public let activitySymbol: String
    /// Семантический цвет акцента иконки из активной палитры темы.
    public let resolveAccentColor: @Sendable (any ThemePalette) -> Color

    public init(
        leadingSymbol: String,
        activitySymbol: String,
        resolveAccentColor: @escaping @Sendable (any ThemePalette) -> Color
    ) {
        self.leadingSymbol = leadingSymbol
        self.activitySymbol = activitySymbol
        self.resolveAccentColor = resolveAccentColor
    }
}

/// Единые визуальные проекции состояния жизненного цикла резидентного саб-агента (`InfoTileTopAccessoryView` + `WorkspaceSubagentControlCardView` — `100% DRY`).
public extension SubagentLifecycleState {
    var controlCardLeadingSymbol: String {
        switch self {
        case .sleeping:
            AppSymbols.subagentSleeping
        case .working:
            AppSymbols.subagentControlCard
        case .standby:
            AppSymbols.subagentStandby
        case .stopped:
            AppSymbols.subagentStopped
        }
    }

    func accentColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .sleeping:
            theme.textMuted
        case .working:
            theme.statusSuccess
        case .standby:
            theme.accentTeal
        case .stopped:
            theme.statusWarning
        }
    }
}

/// Визуальная карта сопоставления процессов агента графическим дескрипторам и локализованным заголовкам (`AC-5`, `OCP`).
public enum AgentProcessVisualMap: Sendable {
    /// Дефолтный фоллбэк для неизвестных или будущих процессов/инструментов (`OCP`).
    public static let defaultFallback = AgentProcessVisualDescriptor(
        leadingSymbol: AppSymbols.processDefaultFallback,
        activitySymbol: AppSymbols.processDefaultFallbackActivity,
        resolveAccentColor: { $0.textSecondary }
    )

    private static let thinkingProcessDescriptor = AgentProcessVisualDescriptor(
        leadingSymbol: AppSymbols.processThinking,
        activitySymbol: AppSymbols.processThinkingActivity,
        resolveAccentColor: { $0.accentViolet }
    )

    private static let subagentDelegationDescriptor = AgentProcessVisualDescriptor(
        leadingSymbol: AppSymbols.processSubagent,
        activitySymbol: AppSymbols.processSubagentActivity,
        resolveAccentColor: { $0.statusInfo }
    )

    /// Возвращает визуальный дескриптор для указанного типа процесса (`AC-5`).
    public static func descriptor(for kind: ConversationProcessKind) -> AgentProcessVisualDescriptor {
        switch kind {
        case .thinking:
            return thinkingProcessDescriptor

        case .tool(let toolKind):
            switch toolKind {
            case .readFile:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processReadingFile,
                    activitySymbol: AppSymbols.processAnalyzing,
                    resolveAccentColor: { $0.statusInfo }
                )
            case .searchCodebase:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processAnalyzing,
                    activitySymbol: AppSymbols.processAnalyzing,
                    resolveAccentColor: { $0.accentTeal }
                )
            case .writeFile:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processWritingFile,
                    activitySymbol: AppSymbols.processMutatingActivity,
                    resolveAccentColor: { $0.statusSuccess }
                )
            case .editFile:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processEditingFile,
                    activitySymbol: AppSymbols.processMutatingActivity,
                    resolveAccentColor: { $0.statusWarning }
                )
            case .runCommand:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processRunningCommand,
                    activitySymbol: AppSymbols.processCommandActivity,
                    resolveAccentColor: { $0.accentTeal }
                )
            case .queryContext:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.tabContext,
                    activitySymbol: AppSymbols.processAnalyzing,
                    resolveAccentColor: { $0.accentTeal }
                )
            case .delegateSubagent:
                return subagentDelegationDescriptor
            case .browserNavigate, .browserSnapshot:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processBrowser,
                    activitySymbol: AppSymbols.processAnalyzing,
                    resolveAccentColor: { $0.accentTeal }
                )
            case .browserAct:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processBrowserAction,
                    activitySymbol: AppSymbols.processCommandActivity,
                    resolveAccentColor: { $0.statusInfo }
                )
            case .browserScreenshot:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processBrowserScreenshot,
                    activitySymbol: AppSymbols.processAnalyzing,
                    resolveAccentColor: { $0.accentViolet }
                )
            }

        case .externalHook:
            return AgentProcessVisualDescriptor(
                leadingSymbol: AppSymbols.processExternalHook,
                activitySymbol: AppSymbols.processHookActivity,
                resolveAccentColor: { $0.accentViolet }
            )

        case .subagentSpawn:
            return subagentDelegationDescriptor

        case .cognitiveNode(let module):
            switch module {
            case .thinking:
                return thinkingProcessDescriptor
            case .decision:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processAnalyzing,
                    activitySymbol: AppSymbols.processThinkingActivity,
                    resolveAccentColor: { $0.statusWarning }
                )
            case .execution:
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.processRunningCommand,
                    activitySymbol: AppSymbols.processMutatingActivity,
                    resolveAccentColor: { $0.accentTeal }
                )
            }

        case .custom(let identifier):
            if identifier == SlashCommandTokens.processStepReadOnlyGate {
                return AgentProcessVisualDescriptor(
                    leadingSymbol: AppSymbols.slashModeReadOnlyLock,
                    activitySymbol: AppSymbols.slashModeReadOnlyLock,
                    resolveAccentColor: { $0.statusWarning }
                )
            }
            if identifier.hasPrefix(SlashCommandTokens.processStepPrefix) {
                let slug = String(identifier.dropFirst(SlashCommandTokens.processStepPrefix.count))
                switch BuiltInSlashCommandKind(rawValue: slug) {
                case .plan:
                    return AgentProcessVisualDescriptor(
                        leadingSymbol: AppSymbols.slashCommandPlan,
                        activitySymbol: AppSymbols.processAnalyzing,
                        resolveAccentColor: { $0.statusInfo }
                    )
                case .grillMe:
                    return AgentProcessVisualDescriptor(
                        leadingSymbol: AppSymbols.slashCommandGrillMe,
                        activitySymbol: AppSymbols.processThinkingActivity,
                        resolveAccentColor: { $0.accentViolet }
                    )
                case .goal:
                    return AgentProcessVisualDescriptor(
                        leadingSymbol: AppSymbols.slashCommandGoal,
                        activitySymbol: AppSymbols.processCommandActivity,
                        resolveAccentColor: { $0.statusSuccess }
                    )
                case .compact:
                    return AgentProcessVisualDescriptor(
                        leadingSymbol: AppSymbols.slashCommandCompact,
                        activitySymbol: AppSymbols.processThinkingActivity,
                        resolveAccentColor: { $0.accentTeal }
                    )
                case .learn:
                    return AgentProcessVisualDescriptor(
                        leadingSymbol: AppSymbols.slashCommandLearn,
                        activitySymbol: AppSymbols.processMutatingActivity,
                        resolveAccentColor: { $0.statusWarning }
                    )
                case nil:
                    return AgentProcessVisualDescriptor(
                        leadingSymbol: AppSymbols.slashCommandSkill,
                        activitySymbol: AppSymbols.processDefaultFallbackActivity,
                        resolveAccentColor: { $0.accentTeal }
                    )
                }
            }
            return defaultFallback
        }
    }

    /// Возвращает канонический локализованный заголовок шага процесса по умолчанию (`AC-5`).
    @MainActor
    public static func localizedDefaultTitle(
        for kind: ConversationProcessKind,
        durationText: String? = nil
    ) -> String {
        switch kind {
        case .thinking:
            if let durationText, !durationText.isEmpty {
                return AppStrings.workspaceOutputThoughtFor(durationText)
            }
            return AppStrings.workspaceOutputThoughtFor(AppStrings.emptyGroupPlaceholder)

        case .tool(let toolKind):
            switch toolKind {
            case .readFile:
                return AppStrings.workspaceOutputToolReadVerb
            case .searchCodebase:
                return AppStrings.workspaceOutputToolSearchVerb
            case .writeFile:
                return AppStrings.workspaceOutputToolWriteVerb
            case .editFile:
                return AppStrings.workspaceOutputToolEditVerb
            case .runCommand:
                return AppStrings.workspaceOutputToolRunCommandVerb
            case .queryContext:
                return AppStrings.workspaceOutputToolSearchVerb
            case .delegateSubagent:
                return AppStrings.workspaceOutputToolSubagentVerb
            case .browserNavigate:
                return AppStrings.workspaceOutputToolBrowserNavigateVerb
            case .browserSnapshot:
                return AppStrings.workspaceOutputToolBrowserSnapshotVerb
            case .browserAct:
                return AppStrings.workspaceOutputToolBrowserActVerb
            case .browserScreenshot:
                return AppStrings.workspaceOutputToolBrowserScreenshotVerb
            }

        case .externalHook(let hookKind):
            return AppStrings.workspaceOutputHookTitle(hookKind.displayName)

        case .subagentSpawn:
            return AppStrings.workspaceOutputToolSubagentVerb

        case .cognitiveNode(let module):
            switch module {
            case .decision:
                return AppStrings.workspaceOutputCognitiveDecisionTitle
            case .execution:
                return AppStrings.workspaceOutputCognitiveExecutionTitle
            case .thinking:
                return module.bracketedBadge
            }

        case .custom(let name):
            if name == SlashCommandTokens.processStepReadOnlyGate {
                return AppStrings.slashProcessStepReadOnlyBlockedTitle
            }
            if name.hasPrefix(SlashCommandTokens.processStepPrefix) {
                let slug = String(name.dropFirst(SlashCommandTokens.processStepPrefix.count))
                return AppStrings.slashProcessStepActivated("\(SlashCommandTokens.leadingSlash)\(slug)")
            }
            return AppStrings.workspaceOutputToolFallbackVerb(name)
        }
    }

    /// Возвращает локализованный заголовок для конкретного элемента шага `ConversationAgentStepItem` (`AC-5` / 100% DRY).
    @MainActor
    public static func localizedTitle(for step: ConversationAgentStepItem) -> String {
        switch step.kind {
        case .thinking:
            if let durationMs = step.durationMilliseconds {
                return localizedDefaultTitle(
                    for: step.kind,
                    durationText: AppRelativeTimeFormatter.formatDuration(milliseconds: durationMs)
                )
            }
            return localizedDefaultTitle(for: step.kind)

        case .externalHook(let hookKind):
            let hookName = step.title.isEmpty ? hookKind.displayName : step.title
            return AppStrings.workspaceOutputHookTitle(hookName)

        case .tool, .subagentSpawn:
            return localizedDefaultTitle(for: step.kind)

        case .cognitiveNode:
            return step.title.isEmpty ? localizedDefaultTitle(for: step.kind) : step.title

        case .custom:
            return step.title.isEmpty ? localizedDefaultTitle(for: step.kind) : step.title
        }
    }
}
