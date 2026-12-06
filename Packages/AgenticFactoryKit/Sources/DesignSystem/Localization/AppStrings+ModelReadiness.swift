// ABOUTME: DesignSystem/Localization/AppStrings+ModelReadiness.swift
// ROLE: Типизированные EN/RU строки локализации для проверки готовности LLM-моделей, шагов, ошибок и бейджей каталога.
// BOUNDARIES: Чистые обёртки над AppStrings.tr / trFormat поверх Bundle.module; без логики рантайма.
// CONTEXT: Локализует панель ModelReadinessProbePanelView и статусные бейджи в ModelsCatalogSectionView.

package import Domain
import Foundation

package extension AppStrings.Settings {
    private enum ReadinessKeys {
        static let checkingHeaderFormat = "settings.models.readiness.checkingHeaderFormat"
        static let verdictPassedFormat = "settings.models.readiness.verdict.passedFormat"
        static let verdictWarning = "settings.models.readiness.verdict.warning"
        static let verdictFailed = "settings.models.readiness.verdict.failed"

        static let stepConnectivity = "settings.models.readiness.step.connectivity"
        static let stepDecisionRouting = "settings.models.readiness.step.decisionRouting"
        static let stepToolSchemaCompliance = "settings.models.readiness.step.toolSchemaCompliance"
        static let stepParallelToolCalling = "settings.models.readiness.step.parallelToolCalling"
        static let stepStructuredPlanning = "settings.models.readiness.step.structuredPlanning"

        static let failureMissingAPIKey = "settings.models.readiness.failure.missingAPIKey"
        static let failureInvalidEndpoint = "settings.models.readiness.failure.invalidEndpoint"
        static let failureAuthenticationFailed = "settings.models.readiness.failure.authenticationFailed"
        static let failureRateLimited = "settings.models.readiness.failure.rateLimited"
        static let failureTimeout = "settings.models.readiness.failure.timeout"
        static let failureNetworkError = "settings.models.readiness.failure.networkError"
        static let failureEmptyResponse = "settings.models.readiness.failure.emptyResponse"
        static let failureInvalidToolArguments = "settings.models.readiness.failure.invalidToolArguments"
        static let failureMissingParallelToolCalls = "settings.models.readiness.failure.missingParallelToolCalls"
        static let failureInvalidDecisionOutput = "settings.models.readiness.failure.invalidDecisionOutput"
        static let failureInvalidPlanFormat = "settings.models.readiness.failure.invalidPlanFormat"
        static let failureCancelled = "settings.models.readiness.failure.cancelled"
        static let failureProviderError = "settings.models.readiness.failure.providerError"

        static let applyButton = "settings.models.readiness.button.apply"
        static let applyAnywayButton = "settings.models.readiness.button.applyAnyway"
        static let retryButton = "settings.models.readiness.button.retry"
        static let verifyButton = "settings.models.readiness.button.verify"
        static let verifyTooltip = "settings.models.readiness.verifyTooltip"
        static let detailsToggle = "settings.models.readiness.detailsToggle"
        static let latencyMsFormat = "settings.models.readiness.latencyMsFormat"

        static let badgeVerified = "settings.models.readiness.badge.verified"
        static let badgeVerifiedLatencyFormat = "settings.models.readiness.badge.verifiedLatencyFormat"
        static let badgeWarning = "settings.models.readiness.badge.warning"
        static let badgeFailed = "settings.models.readiness.badge.failed"
        static let badgeNotVerified = "settings.models.readiness.badge.notVerified"
    }

    static func readinessCheckingHeader(_ roleTitle: String, manager: LanguageManager? = nil) -> String {
        AppStrings.trFormat(ReadinessKeys.checkingHeaderFormat, manager: manager, roleTitle)
    }

    static func readinessVerdictTitle(
        status: ModelReadinessStatus,
        roleTitle: String,
        manager: LanguageManager? = nil
    ) -> String {
        switch status {
        case .passed:
            AppStrings.trFormat(ReadinessKeys.verdictPassedFormat, manager: manager, roleTitle)
        case .warning:
            AppStrings.tr(ReadinessKeys.verdictWarning, manager: manager)
        case .failed:
            AppStrings.tr(ReadinessKeys.verdictFailed, manager: manager)
        }
    }

    static func readinessStepTitle(
        _ kind: ModelReadinessProbeStepKind,
        manager: LanguageManager? = nil
    ) -> String {
        switch kind {
        case .connectivity:
            AppStrings.tr(ReadinessKeys.stepConnectivity, manager: manager)
        case .decisionRouting:
            AppStrings.tr(ReadinessKeys.stepDecisionRouting, manager: manager)
        case .toolSchemaCompliance:
            AppStrings.tr(ReadinessKeys.stepToolSchemaCompliance, manager: manager)
        case .parallelToolCalling:
            AppStrings.tr(ReadinessKeys.stepParallelToolCalling, manager: manager)
        case .structuredPlanning:
            AppStrings.tr(ReadinessKeys.stepStructuredPlanning, manager: manager)
        }
    }

    static func readinessFailureReason(
        _ code: ModelReadinessProbeFailureCode,
        manager: LanguageManager? = nil
    ) -> String {
        switch code {
        case .missingAPIKey:
            AppStrings.tr(ReadinessKeys.failureMissingAPIKey, manager: manager)
        case .invalidEndpoint:
            AppStrings.tr(ReadinessKeys.failureInvalidEndpoint, manager: manager)
        case .authenticationFailed:
            AppStrings.tr(ReadinessKeys.failureAuthenticationFailed, manager: manager)
        case .rateLimited:
            AppStrings.tr(ReadinessKeys.failureRateLimited, manager: manager)
        case .timeout:
            AppStrings.tr(ReadinessKeys.failureTimeout, manager: manager)
        case .networkError:
            AppStrings.tr(ReadinessKeys.failureNetworkError, manager: manager)
        case .emptyResponse:
            AppStrings.tr(ReadinessKeys.failureEmptyResponse, manager: manager)
        case .invalidToolArguments:
            AppStrings.tr(ReadinessKeys.failureInvalidToolArguments, manager: manager)
        case .missingParallelToolCalls:
            AppStrings.tr(ReadinessKeys.failureMissingParallelToolCalls, manager: manager)
        case .invalidDecisionOutput:
            AppStrings.tr(ReadinessKeys.failureInvalidDecisionOutput, manager: manager)
        case .invalidPlanFormat:
            AppStrings.tr(ReadinessKeys.failureInvalidPlanFormat, manager: manager)
        case .cancelled:
            AppStrings.tr(ReadinessKeys.failureCancelled, manager: manager)
        case .providerError:
            AppStrings.tr(ReadinessKeys.failureProviderError, manager: manager)
        }
    }

    static func readinessApplyButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.applyButton, manager: manager)
    }

    static func readinessApplyAnywayButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.applyAnywayButton, manager: manager)
    }

    static func readinessRetryButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.retryButton, manager: manager)
    }

    static func readinessVerifyButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.verifyButton, manager: manager)
    }

    static func readinessVerifyTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.verifyTooltip, manager: manager)
    }

    static func readinessDetailsToggle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.detailsToggle, manager: manager)
    }

    static func readinessLatencyMs(_ milliseconds: Int, manager: LanguageManager? = nil) -> String {
        AppStrings.trFormat(ReadinessKeys.latencyMsFormat, manager: manager, Int64(milliseconds))
    }

    static func readinessCatalogVerified(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.badgeVerified, manager: manager)
    }

    static func readinessCatalogVerifiedLatency(
        _ milliseconds: Int,
        manager: LanguageManager? = nil
    ) -> String {
        AppStrings.trFormat(ReadinessKeys.badgeVerifiedLatencyFormat, manager: manager, Int64(milliseconds))
    }

    static func readinessCatalogWarning(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.badgeWarning, manager: manager)
    }

    static func readinessCatalogFailed(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.badgeFailed, manager: manager)
    }

    static func readinessCatalogNotVerified(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(ReadinessKeys.badgeNotVerified, manager: manager)
    }
}
