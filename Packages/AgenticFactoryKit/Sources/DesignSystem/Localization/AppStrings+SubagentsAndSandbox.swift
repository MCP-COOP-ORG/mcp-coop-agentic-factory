// ABOUTME: DesignSystem/Localization/AppStrings+SubagentsAndSandbox.swift
// ROLE: Локализация ролей и состояний субагентов, тиров и политик песочницы, локальных прав и браузерного Split-Horizon.
// BOUNDARIES: Запрещены старые экранные лейблы Sidebar/Inspector и зависимости от рантайма.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

package import Domain
import Foundation

/// Псевдоним уровня изоляции исполнения команд в песочнице для семантической читаемости в слое представления.
package typealias SandboxExecutionTier = SandboxTier

package extension AppStrings {
    private enum SubagentSandboxTokens {
        static let actorMainTitleKey = "subagent.actor.main.title"
        static let actorWorkerTitleKey = "subagent.actor.workerFormat.title"
        static let actorMainDescKey = "subagent.actor.main.description"
        static let actorWorkerDescKey = "subagent.actor.workerFormat.description"
        static let stateSleepingTitleKey = "workspace.subagent.state.sleeping"
        static let stateWorkingTitleKey = "workspace.subagent.state.working"
        static let stateStandbyTitleKey = "workspace.subagent.state.standby"
        static let stateStoppedTitleKey = "workspace.subagent.state.stopped"
        static let stateSleepingDescKey = "subagent.state.sleeping.description"
        static let stateWorkingDescKey = "subagent.state.working.description"
        static let stateStandbyDescKey = "subagent.state.standby.description"
        static let stateStoppedDescKey = "subagent.state.stopped.description"
        static let tierSeatbeltTitleKey = "sandbox.tier.seatbelt.title"
        static let tierMicroVMTitleKey = "sandbox.tier.microVM.title"
        static let tierSeatbeltBadgeKey = "sandbox.tier.seatbelt.badge"
        static let tierMicroVMBadgeKey = "sandbox.tier.microVM.badge"
        static let tierSeatbeltDescKey = "sandbox.tier.seatbelt.description"
        static let tierMicroVMDescKey = "sandbox.tier.microVM.description"
        static let routingAutoTitleKey = "settings.sandbox.routingPolicy.autoHybrid.title"
        static let routingSeatbeltTitleKey = "settings.sandbox.routingPolicy.seatbeltOnly.title"
        static let routingMicroVMTitleKey = "settings.sandbox.routingPolicy.preferMicroVM.title"
        static let routingAutoDescKey = "settings.sandbox.routingPolicy.autoHybrid.description"
        static let routingSeatbeltDescKey = "settings.sandbox.routingPolicy.seatbeltOnly.description"
        static let routingMicroVMDescKey = "settings.sandbox.routingPolicy.preferMicroVM.description"
        static let permBadgeReviewKey = "workspace.permissions.badge.requestReview"
        static let permBadgeDefaultKey = "workspace.permissions.badge.default"
        static let permBadgeAutoKey = "workspace.permissions.badge.auto"
        static let permBadgeTurboKey = "workspace.permissions.badge.turbo"
        static let permTitleReviewKey = "workspace.permissions.title.requestReview"
        static let permTitleDefaultKey = "workspace.permissions.title.default"
        static let permTitleAutoKey = "workspace.permissions.title.auto"
        static let permTitleTurboKey = "workspace.permissions.title.turbo"
        static let permDescReviewKey = "workspace.permissions.description.requestReview"
        static let permDescDefaultKey = "workspace.permissions.description.default"
        static let permDescAutoKey = "workspace.permissions.description.auto"
        static let permDescTurboKey = "workspace.permissions.description.turbo"
    }

    // MARK: - AgentActorTag

    static func actorBadge(_ tag: AgentActorTag) -> String {
        tag.bracketedBadge
    }

    static func actorRoleTitle(_ tag: AgentActorTag, manager: LanguageManager? = nil) -> String {
        switch tag {
        case .mainAgent:
            tr(
                SubagentSandboxTokens.actorMainTitleKey,
                manager: manager
            )
        case let .subAgent(index):
            trFormat(
                SubagentSandboxTokens.actorWorkerTitleKey,
                manager: manager,
                index
            )
        }
    }

    static func actorRoleDescription(_ tag: AgentActorTag, manager: LanguageManager? = nil) -> String {
        switch tag {
        case .mainAgent:
            tr(
                SubagentSandboxTokens.actorMainDescKey,
                manager: manager
            )
        case let .subAgent(index):
            trFormat(
                SubagentSandboxTokens.actorWorkerDescKey,
                manager: manager,
                index
            )
        }
    }

    // MARK: - SubagentLifecycleState

    static func subagentStateTitle(_ state: SubagentLifecycleState, manager: LanguageManager? = nil) -> String {
        switch state {
        case .sleeping:
            tr(
                SubagentSandboxTokens.stateSleepingTitleKey,
                manager: manager
            )
        case .working:
            tr(
                SubagentSandboxTokens.stateWorkingTitleKey,
                manager: manager
            )
        case .standby:
            tr(
                SubagentSandboxTokens.stateStandbyTitleKey,
                manager: manager
            )
        case .stopped:
            tr(
                SubagentSandboxTokens.stateStoppedTitleKey,
                manager: manager
            )
        }
    }

    static func subagentStateDescription(_ state: SubagentLifecycleState, manager: LanguageManager? = nil) -> String {
        switch state {
        case .sleeping:
            tr(
                SubagentSandboxTokens.stateSleepingDescKey,
                manager: manager
            )
        case .working:
            tr(
                SubagentSandboxTokens.stateWorkingDescKey,
                manager: manager
            )
        case .standby:
            tr(
                SubagentSandboxTokens.stateStandbyDescKey,
                manager: manager
            )
        case .stopped:
            tr(
                SubagentSandboxTokens.stateStoppedDescKey,
                manager: manager
            )
        }
    }

    // MARK: - SandboxExecutionTier & SandboxRoutingPolicy

    static func sandboxTierTitle(_ tier: SandboxExecutionTier, manager: LanguageManager? = nil) -> String {
        switch tier {
        case .seatbeltProcess:
            tr(
                SubagentSandboxTokens.tierSeatbeltTitleKey,
                manager: manager
            )
        case .microVMContainer:
            tr(
                SubagentSandboxTokens.tierMicroVMTitleKey,
                manager: manager
            )
        }
    }

    static func sandboxTierBadge(_ tier: SandboxExecutionTier, manager: LanguageManager? = nil) -> String {
        switch tier {
        case .seatbeltProcess:
            tr(
                SubagentSandboxTokens.tierSeatbeltBadgeKey,
                manager: manager
            )
        case .microVMContainer:
            tr(
                SubagentSandboxTokens.tierMicroVMBadgeKey,
                manager: manager
            )
        }
    }

    static func sandboxTierDescription(_ tier: SandboxExecutionTier, manager: LanguageManager? = nil) -> String {
        switch tier {
        case .seatbeltProcess:
            tr(
                SubagentSandboxTokens.tierSeatbeltDescKey,
                manager: manager
            )
        case .microVMContainer:
            tr(
                SubagentSandboxTokens.tierMicroVMDescKey,
                manager: manager
            )
        }
    }

    static func sandboxRoutingTitle(_ policy: SandboxRoutingPolicy, manager: LanguageManager? = nil) -> String {
        switch policy {
        case .autoHybrid:
            tr(
                SubagentSandboxTokens.routingAutoTitleKey,
                manager: manager
            )
        case .seatbeltOnly:
            tr(
                SubagentSandboxTokens.routingSeatbeltTitleKey,
                manager: manager
            )
        case .preferMicroVM:
            tr(
                SubagentSandboxTokens.routingMicroVMTitleKey,
                manager: manager
            )
        }
    }

    static func sandboxRoutingDescription(_ policy: SandboxRoutingPolicy, manager: LanguageManager? = nil) -> String {
        switch policy {
        case .autoHybrid:
            tr(
                SubagentSandboxTokens.routingAutoDescKey,
                manager: manager
            )
        case .seatbeltOnly:
            tr(
                SubagentSandboxTokens.routingSeatbeltDescKey,
                manager: manager
            )
        case .preferMicroVM:
            tr(
                SubagentSandboxTokens.routingMicroVMDescKey,
                manager: manager
            )
        }
    }

    // MARK: - AgentLocalPermissionMode

    static func permissionModeBadge(_ mode: AgentLocalPermissionMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .requestReview:
            tr(
                SubagentSandboxTokens.permBadgeReviewKey,
                manager: manager
            )
        case .defaultMode:
            tr(
                SubagentSandboxTokens.permBadgeDefaultKey,
                manager: manager
            )
        case .autoApprove:
            tr(
                SubagentSandboxTokens.permBadgeAutoKey,
                manager: manager
            )
        case .turbo:
            tr(
                SubagentSandboxTokens.permBadgeTurboKey,
                manager: manager
            )
        }
    }

    static func permissionModeTitle(_ mode: AgentLocalPermissionMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .requestReview:
            tr(
                SubagentSandboxTokens.permTitleReviewKey,
                manager: manager
            )
        case .defaultMode:
            tr(
                SubagentSandboxTokens.permTitleDefaultKey,
                manager: manager
            )
        case .autoApprove:
            tr(
                SubagentSandboxTokens.permTitleAutoKey,
                manager: manager
            )
        case .turbo:
            tr(
                SubagentSandboxTokens.permTitleTurboKey,
                manager: manager
            )
        }
    }

    static func permissionModeDescription(_ mode: AgentLocalPermissionMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .requestReview:
            tr(
                SubagentSandboxTokens.permDescReviewKey,
                manager: manager
            )
        case .defaultMode:
            tr(
                SubagentSandboxTokens.permDescDefaultKey,
                manager: manager
            )
        case .autoApprove:
            tr(
                SubagentSandboxTokens.permDescAutoKey,
                manager: manager
            )
        case .turbo:
            tr(
                SubagentSandboxTokens.permDescTurboKey,
                manager: manager
            )
        }
    }
}
