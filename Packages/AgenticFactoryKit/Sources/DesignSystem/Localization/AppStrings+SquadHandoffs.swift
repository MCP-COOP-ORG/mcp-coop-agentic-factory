// ABOUTME: DesignSystem/Localization/AppStrings+SquadHandoffs.swift
// ROLE: Типизированные строки локализации EN/RU для отряда агентов, статусов жизненного цикла, хэндоффов #H-N и пресетов харнесса.
// BOUNDARIES: Чистый слой локализации DesignSystem поверх AppStrings.tr/trFormat без бизнес-логики и импортов Engine*.
// CONTEXT: Обеспечивает 100% EN/RU паритет строк Pipeline, Chat, Harness и Diagnostics для доски хэндоффов и дерева отряда.

package import Domain
import Foundation

package extension AppStrings {
    /// Локализованные строки для дерева отряда, доски хэндоффов `#H-N`, плана отряда и пресетов харнесса.
    enum SquadHandoffs {
        private enum Keys {
            static let outcomeCompleted = "squadHandoffs.outcome.completed"
            static let outcomePartial = "squadHandoffs.outcome.partial"
            static let outcomeArchitecturalBlocker = "squadHandoffs.outcome.architecturalBlocker"

            static let chipAuthorLabel = "squadHandoffs.chip.authorLabel"
            static let chipRecipientLabel = "squadHandoffs.chip.recipientLabel"
            static let chipBroadcastRecipient = "squadHandoffs.chip.broadcastRecipient"
            static let chipAnchorsCountFormat = "squadHandoffs.chip.anchorsCountFormat"
            static let chipOpenRisksCountFormat = "squadHandoffs.chip.openRisksCountFormat"
            static let chipModifiedFilesHeader = "squadHandoffs.chip.modifiedFilesHeader"
            static let chipModifiedFilesCountFormat = "squadHandoffs.chip.modifiedFilesCountFormat"
            static let chipBodyLoading = "squadHandoffs.chip.bodyLoading"
            static let chipBodyUnavailable = "squadHandoffs.chip.bodyUnavailable"
            static let chipCopyAction = "squadHandoffs.chip.copyAction"
            static let chipOpenAction = "squadHandoffs.chip.openAction"

            static let departmentCoordination = "squadHandoffs.department.coordination"
            static let departmentResearchAndDiscovery = "squadHandoffs.department.researchAndDiscovery"
            static let departmentEngineering = "squadHandoffs.department.engineering"
            static let departmentQAAndAudit = "squadHandoffs.department.qaAndAudit"

            static let lifecycleWorking = "squadHandoffs.lifecycle.working"
            static let lifecycleStandby = "squadHandoffs.lifecycle.standby"
            static let lifecycleStalled = "squadHandoffs.lifecycle.stalled"
            static let lifecycleDismissed = "squadHandoffs.lifecycle.dismissed"

            static let isolationSharedDisjointPaths = "squadHandoffs.isolation.sharedDisjointPaths"
            static let isolationIsolatedCoW = "squadHandoffs.isolation.isolatedCoW"

            static let pipelineEmptySquadTitle = "squadHandoffs.pipeline.emptySquadTitle"
            static let pipelineEmptySquadSubtitle = "squadHandoffs.pipeline.emptySquadSubtitle"
            static let pipelineDismissAction = "squadHandoffs.pipeline.dismissAction"
            static let pipelineDismissTooltip = "squadHandoffs.pipeline.dismissTooltip"

            static let harnessSessionPresetLabel = "squadHandoffs.harness.sessionPresetLabel"
            static let harnessRootRoleLabel = "squadHandoffs.harness.rootRoleLabel"
            static let harnessMaxDepthLabel = "squadHandoffs.harness.maxDepthLabel"
            static let harnessRoleBlueprintsHeader = "squadHandoffs.harness.roleBlueprintsHeader"
            static let harnessRoleBlueprintsCountFormat = "squadHandoffs.harness.roleBlueprintsCountFormat"

            static let chatSquadPlanTitle = "squadHandoffs.chat.squadPlanTitle"
            static let chatSquadPlanApproved = "squadHandoffs.chat.squadPlanApproved"
            static let chatSquadPlanDraft = "squadHandoffs.chat.squadPlanDraft"
            static let chatSquadPlanMemberCountFormat = "squadHandoffs.chat.squadPlanMemberCountFormat"
            static let chatWatchdogStallTitle = "squadHandoffs.chat.watchdogStallTitle"
            static let chatWatchdogStallFormat = "squadHandoffs.chat.watchdogStallFormat"

            static let diagnosticsHandoffsFilter = "squadHandoffs.diagnostics.handoffsFilter"
        }

        // MARK: - Статусы хэндоффа и поповер #H-N

        /// Возвращает локализованную метку итогового статуса хэндоффа.
        package static func handoffOutcomeStatus(
            _ status: HandoffOutcomeStatus,
            manager: LanguageManager? = nil
        ) -> String {
            switch status {
            case .completed:
                tr(Keys.outcomeCompleted, manager: manager)
            case .partial:
                tr(Keys.outcomePartial, manager: manager)
            case .architecturalBlocker:
                tr(Keys.outcomeArchitecturalBlocker, manager: manager)
            }
        }

        package static func chipAuthorLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipAuthorLabel, manager: manager)
        }

        package static func chipRecipientLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipRecipientLabel, manager: manager)
        }

        package static func chipBroadcastRecipient(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipBroadcastRecipient, manager: manager)
        }

        package static func chipAnchorsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.chipAnchorsCountFormat, manager: manager, count)
        }

        package static func chipOpenRisksCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.chipOpenRisksCountFormat, manager: manager, count)
        }

        package static func chipModifiedFilesHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipModifiedFilesHeader, manager: manager)
        }

        package static func chipModifiedFilesCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.chipModifiedFilesCountFormat, manager: manager, count)
        }

        package static func chipBodyLoading(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipBodyLoading, manager: manager)
        }

        package static func chipBodyUnavailable(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipBodyUnavailable, manager: manager)
        }

        package static func chipCopyAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipCopyAction, manager: manager)
        }

        package static func chipOpenAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.chipOpenAction, manager: manager)
        }

        // MARK: - Департаменты, жизненный цикл и изоляция агентов

        /// Возвращает локализованное название департамента специализации агента.
        package static func departmentTitle(
            _ department: AgentDepartmentKind,
            manager: LanguageManager? = nil
        ) -> String {
            switch department {
            case .coordination:
                tr(Keys.departmentCoordination, manager: manager)
            case .researchAndDiscovery:
                tr(Keys.departmentResearchAndDiscovery, manager: manager)
            case .engineering:
                tr(Keys.departmentEngineering, manager: manager)
            case .qaAndAudit:
                tr(Keys.departmentQAAndAudit, manager: manager)
            }
        }

        /// Возвращает локализованную метку состояния жизненного цикла агента.
        package static func lifecycleStateTitle(
            _ state: AgentLifecycleState,
            manager: LanguageManager? = nil
        ) -> String {
            switch state {
            case .working:
                tr(Keys.lifecycleWorking, manager: manager)
            case .standby:
                tr(Keys.lifecycleStandby, manager: manager)
            case .stalled:
                tr(Keys.lifecycleStalled, manager: manager)
            case .dismissed:
                tr(Keys.lifecycleDismissed, manager: manager)
            }
        }

        /// Возвращает локализованную метку режима изоляции файловой системы агента.
        package static func workspaceIsolationModeTitle(
            _ mode: AgentWorkspaceIsolationMode,
            manager: LanguageManager? = nil
        ) -> String {
            switch mode {
            case .sharedDisjointPaths:
                tr(Keys.isolationSharedDisjointPaths, manager: manager)
            case .isolatedCoW:
                tr(Keys.isolationIsolatedCoW, manager: manager)
            }
        }

        // MARK: - Pipeline: пустой отряд и роспуск специалиста

        package static func pipelineEmptySquadTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineEmptySquadTitle, manager: manager)
        }

        package static func pipelineEmptySquadSubtitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineEmptySquadSubtitle, manager: manager)
        }

        package static func pipelineDismissAction(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDismissAction, manager: manager)
        }

        package static func pipelineDismissTooltip(manager: LanguageManager? = nil) -> String {
            tr(Keys.pipelineDismissTooltip, manager: manager)
        }

        // MARK: - Harness: пресет сессии и каталог чертежей ролей

        package static func harnessSessionPresetLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessSessionPresetLabel, manager: manager)
        }

        package static func harnessRootRoleLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessRootRoleLabel, manager: manager)
        }

        package static func harnessMaxDepthLabel(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessMaxDepthLabel, manager: manager)
        }

        package static func harnessRoleBlueprintsHeader(manager: LanguageManager? = nil) -> String {
            tr(Keys.harnessRoleBlueprintsHeader, manager: manager)
        }

        package static func harnessRoleBlueprintsCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.harnessRoleBlueprintsCountFormat, manager: manager, count)
        }

        // MARK: - Chat: панель плана отряда и баннер Watchdog

        package static func chatSquadPlanTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.chatSquadPlanTitle, manager: manager)
        }

        package static func chatSquadPlanStatus(isApproved: Bool, manager: LanguageManager? = nil) -> String {
            tr(isApproved ? Keys.chatSquadPlanApproved : Keys.chatSquadPlanDraft, manager: manager)
        }

        package static func chatSquadPlanMemberCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Keys.chatSquadPlanMemberCountFormat, manager: manager, count)
        }

        package static func chatWatchdogStallTitle(manager: LanguageManager? = nil) -> String {
            tr(Keys.chatWatchdogStallTitle, manager: manager)
        }

        package static func chatWatchdogStallMessage(
            agentName: String,
            manager: LanguageManager? = nil
        ) -> String {
            trFormat(Keys.chatWatchdogStallFormat, manager: manager, agentName)
        }

        // MARK: - Diagnostics: фильтр артефактов хэндоффов

        package static func diagnosticsHandoffsFilter(manager: LanguageManager? = nil) -> String {
            tr(Keys.diagnosticsHandoffsFilter, manager: manager)
        }
    }
}
