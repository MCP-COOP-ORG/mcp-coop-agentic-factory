//
//  WorkspaceSubagentControlCardView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Карточка чтения и управления жизненным циклом субагента в нижнем слоте рабочей области вместо поля ввода промпта (AC-5 / 100% DRY / AppActionBannerCardView)
//

import SwiftUI

/// Карточка управления выбранным субагентом (`[SA-1]`..`[SA-N]`) в нижней части `WorkspaceView` (вместо `PromptComposerView` — `AC-5`).
/// Переиспользует базовый молекулярный компонент `AppActionBannerCardView` (`Core/Components`), отображая:
/// - Бейдж субагента (`[SA-1]`), его ролевое имя (`Explorer` / `Implementer` / `Reviewer`) и локализованный статус жизненного цикла (`Sleep` / `Working` / `Standby` / `Stopped`);
/// - Пояснение, что субагенты делегируются главным оркестратором `[MA]`;
/// - Контекстные кнопки управления: `Stop` (при `.working`), `Sleep (Reset Memory)` (при `.standby` / `.stopped`) и `Switch to [MA]` (всегда доступна).
public struct WorkspaceSubagentControlCardView: View {
    public let actorTag: AgentActorTag
    public let roleDisplayName: String
    public let lifecycleState: SubagentLifecycleState
    public let onStop: () -> Void
    public let onSleepReset: () -> Void
    public let onSwitchToMainAgent: () -> Void

    @Environment(\.theme) private var theme

    public init(
        actorTag: AgentActorTag,
        roleDisplayName: String,
        lifecycleState: SubagentLifecycleState,
        onStop: @escaping () -> Void,
        onSleepReset: @escaping () -> Void,
        onSwitchToMainAgent: @escaping () -> Void
    ) {
        self.actorTag = actorTag
        self.roleDisplayName = roleDisplayName
        self.lifecycleState = lifecycleState
        self.onStop = onStop
        self.onSleepReset = onSleepReset
        self.onSwitchToMainAgent = onSwitchToMainAgent
    }

    private var leadingSymbol: String {
        switch lifecycleState {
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

    private var accentColor: Color {
        switch lifecycleState {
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

    public var body: some View {
        AppActionBannerCardView(
            leadingSymbol: leadingSymbol,
            accentColor: accentColor,
            title: AppStrings.workspaceSubagentControlCardTitle(
                badge: actorTag.bracketedBadge,
                roleTitle: roleDisplayName,
                state: lifecycleState
            ),
            subtitle: AppStrings.workspaceSubagentControlCardSubtitle,
            accessibilityID: AppAccessibilityIDs.workspacePromptContainer
        ) {
            if lifecycleState.canStop {
                Button(action: onStop) {
                    Label(AppStrings.workspaceSubagentControlStopButton, systemImage: AppSymbols.promptStop)
                }
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
            }

            if lifecycleState.canResetToSleep {
                Button(action: onSleepReset) {
                    Label(AppStrings.workspaceSubagentControlSleepResetButton, systemImage: AppSymbols.subagentSleeping)
                }
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
            }

            Button(action: onSwitchToMainAgent) {
                Label(AppStrings.workspaceSubagentControlSwitchToMainButton, systemImage: AppSymbols.subagentSwitchToMain)
            }
            .buttonStyle(.borderedProminent)
            .font(theme.typography.tileTag)
        }
    }
}
