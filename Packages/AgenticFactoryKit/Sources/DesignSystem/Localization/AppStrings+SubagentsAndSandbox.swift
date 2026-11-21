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
        static let actorMainTitleDefault = "Orchestrator"
        static let actorWorkerTitleKey = "subagent.actor.workerFormat.title"
        static let actorWorkerTitleDefault = "Subagent #%d"
        static let actorMainDescKey = "subagent.actor.main.description"
        static let actorMainDescDefault = "Primary orchestrator coordinating architecture, tools, and specialist subagents."
        static let actorWorkerDescKey = "subagent.actor.workerFormat.description"
        static let actorWorkerDescDefault = "Delegated specialist worker #%d operating within a scoped task brief."

        static let stateSleepingTitleKey = "workspace.subagent.state.sleeping"
        static let stateSleepingTitleDefault = "Sleep"
        static let stateWorkingTitleKey = "workspace.subagent.state.working"
        static let stateWorkingTitleDefault = "Working"
        static let stateStandbyTitleKey = "workspace.subagent.state.standby"
        static let stateStandbyTitleDefault = "Standby"
        static let stateStoppedTitleKey = "workspace.subagent.state.stopped"
        static let stateStoppedTitleDefault = "Stopped"

        static let stateSleepingDescKey = "subagent.state.sleeping.description"
        static let stateSleepingDescDefault = "Idle with clean context window; zero memory footprint."
        static let stateWorkingDescKey = "subagent.state.working.description"
        static let stateWorkingDescDefault = "Actively executing delegated ReAct steps and tools."
        static let stateStandbyDescKey = "subagent.state.standby.description"
        static let stateStandbyDescDefault = "Paused with warm prefix cache ready for follow-up delegation."
        static let stateStoppedDescKey = "subagent.state.stopped.description"
        static let stateStoppedDescDefault = "Manually stopped for the active turn."

        static let tierSeatbeltTitleKey = "sandbox.tier.seatbelt.title"
        static let tierSeatbeltTitleDefault = "macOS Seatbelt Sandbox"
        static let tierMicroVMTitleKey = "sandbox.tier.microVM.title"
        static let tierMicroVMTitleDefault = "Linux Micro-VM Container"
        static let tierSeatbeltBadgeKey = "sandbox.tier.seatbelt.badge"
        static let tierSeatbeltBadgeDefault = "Seatbelt"
        static let tierMicroVMBadgeKey = "sandbox.tier.microVM.badge"
        static let tierMicroVMBadgeDefault = "Micro-VM"
        static let tierSeatbeltDescKey = "sandbox.tier.seatbelt.description"
        static let tierSeatbeltDescDefault = "Kernel-enforced macOS sandbox-exec profile with deny-default path rules."
        static let tierMicroVMDescKey = "sandbox.tier.microVM.description"
        static let tierMicroVMDescDefault = "Hardware-isolated Virtualization.framework Linux guest with VirtioFS overlay."

        static let routingAutoTitleKey = "settings.sandbox.routingPolicy.autoHybrid.title"
        static let routingAutoTitleDefault = "Auto Hybrid"
        static let routingSeatbeltTitleKey = "settings.sandbox.routingPolicy.seatbeltOnly.title"
        static let routingSeatbeltTitleDefault = "Seatbelt Only"
        static let routingMicroVMTitleKey = "settings.sandbox.routingPolicy.preferMicroVM.title"
        static let routingMicroVMTitleDefault = "Prefer Micro-VM"
        static let routingAutoDescKey = "settings.sandbox.routingPolicy.autoHybrid.description"
        static let routingAutoDescDefault = "Runs native macOS SDK toolchains in Seatbelt and isolates Python, Node, and shell scripts in Micro-VM when installed."
        static let routingSeatbeltDescKey = "settings.sandbox.routingPolicy.seatbeltOnly.description"
        static let routingSeatbeltDescDefault = "Executes all terminal commands inside the native macOS Seatbelt sandbox without booting Micro-VM."
        static let routingMicroVMDescKey = "settings.sandbox.routingPolicy.preferMicroVM.description"
        static let routingMicroVMDescDefault = "Routes commands to Micro-VM (except macOS SDK toolchains) and fails closed if the guest image is not installed."

        static let permBadgeReviewKey = "workspace.permissions.badge.requestReview"
        static let permBadgeReviewDefault = "Review"
        static let permBadgeDefaultKey = "workspace.permissions.badge.default"
        static let permBadgeDefaultDefault = "Default"
        static let permBadgeAutoKey = "workspace.permissions.badge.auto"
        static let permBadgeAutoDefault = "Auto"
        static let permBadgeTurboKey = "workspace.permissions.badge.turbo"
        static let permBadgeTurboDefault = "Turbo"

        static let permTitleReviewKey = "workspace.permissions.title.requestReview"
        static let permTitleReviewDefault = "Request Review"
        static let permTitleDefaultKey = "workspace.permissions.title.default"
        static let permTitleDefaultDefault = "Default"
        static let permTitleAutoKey = "workspace.permissions.title.auto"
        static let permTitleAutoDefault = "Auto"
        static let permTitleTurboKey = "workspace.permissions.title.turbo"
        static let permTitleTurboDefault = "Turbo"

        static let permDescReviewKey = "workspace.permissions.description.requestReview"
        static let permDescReviewDefault = "Confirm every terminal command before execution"
        static let permDescDefaultKey = "workspace.permissions.description.default"
        static let permDescDefaultDefault = "Allow safe workspace reads; confirm mutations & network"
        static let permDescAutoKey = "workspace.permissions.description.auto"
        static let permDescAutoDefault = "Verify mutations via stateless [DEC] safety audit"
        static let permDescTurboKey = "workspace.permissions.description.turbo"
        static let permDescTurboDefault = "Auto-run workspace builds; guard destructive operations"

        static let horizonExternalBadgeKey = "browser.viewer.horizon.externalWeb"
        static let horizonExternalBadgeDefault = "External Web Shield"
        static let horizonLocalBadgeFormatKey = "browser.viewer.horizon.localDevPreviewFormat"
        static let horizonLocalBadgeFormatDefault = "Local Preview :%d"
        static let horizonExternalDescKey = "browser.horizon.externalWeb.description"
        static let horizonExternalDescDefault = "Routes external traffic through domain proxy and blocks localhost/LAN access."
        static let horizonLocalDescFormatKey = "browser.horizon.localDevPreview.descriptionFormat"
        static let horizonLocalDescFormatDefault = "Restricts navigation strictly to localhost:%d and blocks external internet origins."

        static let handoffBotTitleKey = "workspace.browserHandoff.reason.antiBotChallenge"
        static let handoffBotTitleDefault = "Anti-Bot / CAPTCHA Challenge"
        static let handoffAuthTitleKey = "workspace.browserHandoff.reason.authenticationOrSSO"
        static let handoffAuthTitleDefault = "Authentication / SSO / 2FA"
        static let handoffFinancialTitleKey = "workspace.browserHandoff.reason.paymentRequired"
        static let handoffFinancialTitleDefault = "Payment / Checkout Gate"
        static let handoffAgentTitleKey = "workspace.browserHandoff.reason.agentRequested"
        static let handoffAgentTitleDefault = "Agent Requested Human Review"

        static let handoffBotDescKey = "browser.handoff.reason.botDetection.description"
        static let handoffBotDescDefault = "Page presented a CAPTCHA or anti-bot verification challenge that only a human may complete."
        static let handoffAuthDescKey = "browser.handoff.reason.auth.description"
        static let handoffAuthDescDefault = "Page requires interactive user sign-in, SSO, or two-factor authentication."
        static let handoffFinancialDescKey = "browser.handoff.reason.financial.description"
        static let handoffFinancialDescDefault = "Page contains payment, checkout, or sensitive billing controls guarded against automated clicks."
        static let handoffAgentDescKey = "browser.handoff.reason.agentRequested.description"
        static let handoffAgentDescDefault = "The browser subagent explicitly paused execution to request human inspection or confirmation."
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
                default: SubagentSandboxTokens.actorMainTitleDefault,
                manager: manager
            )
        case let .subAgent(index):
            trFormat(
                SubagentSandboxTokens.actorWorkerTitleKey,
                default: SubagentSandboxTokens.actorWorkerTitleDefault,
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
                default: SubagentSandboxTokens.actorMainDescDefault,
                manager: manager
            )
        case let .subAgent(index):
            trFormat(
                SubagentSandboxTokens.actorWorkerDescKey,
                default: SubagentSandboxTokens.actorWorkerDescDefault,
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
                default: SubagentSandboxTokens.stateSleepingTitleDefault,
                manager: manager
            )
        case .working:
            tr(
                SubagentSandboxTokens.stateWorkingTitleKey,
                default: SubagentSandboxTokens.stateWorkingTitleDefault,
                manager: manager
            )
        case .standby:
            tr(
                SubagentSandboxTokens.stateStandbyTitleKey,
                default: SubagentSandboxTokens.stateStandbyTitleDefault,
                manager: manager
            )
        case .stopped:
            tr(
                SubagentSandboxTokens.stateStoppedTitleKey,
                default: SubagentSandboxTokens.stateStoppedTitleDefault,
                manager: manager
            )
        }
    }

    static func subagentStateDescription(_ state: SubagentLifecycleState, manager: LanguageManager? = nil) -> String {
        switch state {
        case .sleeping:
            tr(
                SubagentSandboxTokens.stateSleepingDescKey,
                default: SubagentSandboxTokens.stateSleepingDescDefault,
                manager: manager
            )
        case .working:
            tr(
                SubagentSandboxTokens.stateWorkingDescKey,
                default: SubagentSandboxTokens.stateWorkingDescDefault,
                manager: manager
            )
        case .standby:
            tr(
                SubagentSandboxTokens.stateStandbyDescKey,
                default: SubagentSandboxTokens.stateStandbyDescDefault,
                manager: manager
            )
        case .stopped:
            tr(
                SubagentSandboxTokens.stateStoppedDescKey,
                default: SubagentSandboxTokens.stateStoppedDescDefault,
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
                default: SubagentSandboxTokens.tierSeatbeltTitleDefault,
                manager: manager
            )
        case .microVMContainer:
            tr(
                SubagentSandboxTokens.tierMicroVMTitleKey,
                default: SubagentSandboxTokens.tierMicroVMTitleDefault,
                manager: manager
            )
        }
    }

    static func sandboxTierBadge(_ tier: SandboxExecutionTier, manager: LanguageManager? = nil) -> String {
        switch tier {
        case .seatbeltProcess:
            tr(
                SubagentSandboxTokens.tierSeatbeltBadgeKey,
                default: SubagentSandboxTokens.tierSeatbeltBadgeDefault,
                manager: manager
            )
        case .microVMContainer:
            tr(
                SubagentSandboxTokens.tierMicroVMBadgeKey,
                default: SubagentSandboxTokens.tierMicroVMBadgeDefault,
                manager: manager
            )
        }
    }

    static func sandboxTierDescription(_ tier: SandboxExecutionTier, manager: LanguageManager? = nil) -> String {
        switch tier {
        case .seatbeltProcess:
            tr(
                SubagentSandboxTokens.tierSeatbeltDescKey,
                default: SubagentSandboxTokens.tierSeatbeltDescDefault,
                manager: manager
            )
        case .microVMContainer:
            tr(
                SubagentSandboxTokens.tierMicroVMDescKey,
                default: SubagentSandboxTokens.tierMicroVMDescDefault,
                manager: manager
            )
        }
    }

    static func sandboxRoutingTitle(_ policy: SandboxRoutingPolicy, manager: LanguageManager? = nil) -> String {
        switch policy {
        case .autoHybrid:
            tr(
                SubagentSandboxTokens.routingAutoTitleKey,
                default: SubagentSandboxTokens.routingAutoTitleDefault,
                manager: manager
            )
        case .seatbeltOnly:
            tr(
                SubagentSandboxTokens.routingSeatbeltTitleKey,
                default: SubagentSandboxTokens.routingSeatbeltTitleDefault,
                manager: manager
            )
        case .preferMicroVM:
            tr(
                SubagentSandboxTokens.routingMicroVMTitleKey,
                default: SubagentSandboxTokens.routingMicroVMTitleDefault,
                manager: manager
            )
        }
    }

    static func sandboxRoutingDescription(_ policy: SandboxRoutingPolicy, manager: LanguageManager? = nil) -> String {
        switch policy {
        case .autoHybrid:
            tr(
                SubagentSandboxTokens.routingAutoDescKey,
                default: SubagentSandboxTokens.routingAutoDescDefault,
                manager: manager
            )
        case .seatbeltOnly:
            tr(
                SubagentSandboxTokens.routingSeatbeltDescKey,
                default: SubagentSandboxTokens.routingSeatbeltDescDefault,
                manager: manager
            )
        case .preferMicroVM:
            tr(
                SubagentSandboxTokens.routingMicroVMDescKey,
                default: SubagentSandboxTokens.routingMicroVMDescDefault,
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
                default: SubagentSandboxTokens.permBadgeReviewDefault,
                manager: manager
            )
        case .defaultMode:
            tr(
                SubagentSandboxTokens.permBadgeDefaultKey,
                default: SubagentSandboxTokens.permBadgeDefaultDefault,
                manager: manager
            )
        case .autoApprove:
            tr(
                SubagentSandboxTokens.permBadgeAutoKey,
                default: SubagentSandboxTokens.permBadgeAutoDefault,
                manager: manager
            )
        case .turbo:
            tr(
                SubagentSandboxTokens.permBadgeTurboKey,
                default: SubagentSandboxTokens.permBadgeTurboDefault,
                manager: manager
            )
        }
    }

    static func permissionModeTitle(_ mode: AgentLocalPermissionMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .requestReview:
            tr(
                SubagentSandboxTokens.permTitleReviewKey,
                default: SubagentSandboxTokens.permTitleReviewDefault,
                manager: manager
            )
        case .defaultMode:
            tr(
                SubagentSandboxTokens.permTitleDefaultKey,
                default: SubagentSandboxTokens.permTitleDefaultDefault,
                manager: manager
            )
        case .autoApprove:
            tr(
                SubagentSandboxTokens.permTitleAutoKey,
                default: SubagentSandboxTokens.permTitleAutoDefault,
                manager: manager
            )
        case .turbo:
            tr(
                SubagentSandboxTokens.permTitleTurboKey,
                default: SubagentSandboxTokens.permTitleTurboDefault,
                manager: manager
            )
        }
    }

    static func permissionModeDescription(_ mode: AgentLocalPermissionMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .requestReview:
            tr(
                SubagentSandboxTokens.permDescReviewKey,
                default: SubagentSandboxTokens.permDescReviewDefault,
                manager: manager
            )
        case .defaultMode:
            tr(
                SubagentSandboxTokens.permDescDefaultKey,
                default: SubagentSandboxTokens.permDescDefaultDefault,
                manager: manager
            )
        case .autoApprove:
            tr(
                SubagentSandboxTokens.permDescAutoKey,
                default: SubagentSandboxTokens.permDescAutoDefault,
                manager: manager
            )
        case .turbo:
            tr(
                SubagentSandboxTokens.permDescTurboKey,
                default: SubagentSandboxTokens.permDescTurboDefault,
                manager: manager
            )
        }
    }

    // MARK: - BrowserNetworkHorizonMode & BrowserHumanHandoffReason

    static func browserHorizonBadge(_ mode: BrowserNetworkHorizonMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .externalWeb:
            tr(
                SubagentSandboxTokens.horizonExternalBadgeKey,
                default: SubagentSandboxTokens.horizonExternalBadgeDefault,
                manager: manager
            )
        case let .localDevPreview(port):
            trFormat(
                SubagentSandboxTokens.horizonLocalBadgeFormatKey,
                default: SubagentSandboxTokens.horizonLocalBadgeFormatDefault,
                manager: manager,
                Int(port)
            )
        }
    }

    static func browserHorizonDescription(_ mode: BrowserNetworkHorizonMode,
                                          manager: LanguageManager? = nil) -> String {
        switch mode {
        case .externalWeb:
            tr(
                SubagentSandboxTokens.horizonExternalDescKey,
                default: SubagentSandboxTokens.horizonExternalDescDefault,
                manager: manager
            )
        case let .localDevPreview(port):
            trFormat(
                SubagentSandboxTokens.horizonLocalDescFormatKey,
                default: SubagentSandboxTokens.horizonLocalDescFormatDefault,
                manager: manager,
                Int(port)
            )
        }
    }

    static func browserHandoffReasonTitle(_ reason: BrowserHumanHandoffReason,
                                          manager: LanguageManager? = nil) -> String {
        switch reason {
        case .botDetectionOrCaptcha:
            tr(
                SubagentSandboxTokens.handoffBotTitleKey,
                default: SubagentSandboxTokens.handoffBotTitleDefault,
                manager: manager
            )
        case .authenticationOrSSO:
            tr(
                SubagentSandboxTokens.handoffAuthTitleKey,
                default: SubagentSandboxTokens.handoffAuthTitleDefault,
                manager: manager
            )
        case .sensitiveFinancialOrPayment:
            tr(
                SubagentSandboxTokens.handoffFinancialTitleKey,
                default: SubagentSandboxTokens.handoffFinancialTitleDefault,
                manager: manager
            )
        case .explicitlyRequestedByAgent:
            tr(
                SubagentSandboxTokens.handoffAgentTitleKey,
                default: SubagentSandboxTokens.handoffAgentTitleDefault,
                manager: manager
            )
        }
    }

    static func browserHandoffReasonDescription(_ reason: BrowserHumanHandoffReason,
                                                manager: LanguageManager? = nil) -> String {
        switch reason {
        case .botDetectionOrCaptcha:
            tr(
                SubagentSandboxTokens.handoffBotDescKey,
                default: SubagentSandboxTokens.handoffBotDescDefault,
                manager: manager
            )
        case .authenticationOrSSO:
            tr(
                SubagentSandboxTokens.handoffAuthDescKey,
                default: SubagentSandboxTokens.handoffAuthDescDefault,
                manager: manager
            )
        case .sensitiveFinancialOrPayment:
            tr(
                SubagentSandboxTokens.handoffFinancialDescKey,
                default: SubagentSandboxTokens.handoffFinancialDescDefault,
                manager: manager
            )
        case .explicitlyRequestedByAgent:
            tr(
                SubagentSandboxTokens.handoffAgentDescKey,
                default: SubagentSandboxTokens.handoffAgentDescDefault,
                manager: manager
            )
        }
    }
}
