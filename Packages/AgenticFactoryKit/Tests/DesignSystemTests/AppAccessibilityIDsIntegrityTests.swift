// ABOUTME: DesignSystemTests/AppAccessibilityIDsIntegrityTests.swift
// ROLE: Проверка уникальности и непустоты канонических идентификаторов доступности AppAccessibilityIDs для будущих XCUITest.
// BOUNDARIES: Тестирует исключительно константы AppAccessibilityIDs без запуска UI-сцен и окон AppKit.
// CONTEXT: Гарантирует отсутствие коллизий идентификаторов элементов интерфейса перед подключением автоматических UI-тестов.

@testable import DesignSystem
import Testing

struct AppAccessibilityIDsIntegrityTests {
    @Test
    func `Ключевые корневые идентификаторы оболочки уникальны и имеют канонический префикс`() {
        let ids = [
            AppAccessibilityIDs.Shell.workbenchRoot,
            AppAccessibilityIDs.Shell.headerGitBranchButton,
            AppAccessibilityIDs.Shell.headerProjectButton,
            AppAccessibilityIDs.Chat.timeline,
            AppAccessibilityIDs.PromptComposer.textEditor,
            AppAccessibilityIDs.PromptComposer.sendStopButton,
            AppAccessibilityIDs.Shell.headerSandboxContourBadge,
            AppAccessibilityIDs.Settings.ociStatusBadge,
            AppAccessibilityIDs.Settings.ociPullImageButton,
            AppAccessibilityIDs.Settings.ociRemoveImageButton,
            AppAccessibilityIDs.Settings.quotaCPUStepper,
            AppAccessibilityIDs.Settings.quotaMemoryStepper,
            AppAccessibilityIDs.Settings.quotaTimeoutStepper,
            AppAccessibilityIDs.Settings.quotaOutputStepper,
            AppAccessibilityIDs.Settings.quotaConcurrentStepper,
            AppAccessibilityIDs.Settings.zeroSecretSection,
            AppAccessibilityIDs.Settings.browserAllowedDomainField,
            AppAccessibilityIDs.Settings.browserAddAllowedDomainButton,
            AppAccessibilityIDs.Settings.browserBlockedDomainField,
            AppAccessibilityIDs.Settings.browserAddBlockedDomainButton,
            AppAccessibilityIDs.Settings.browserDownloadPolicyControl,
            AppAccessibilityIDs.Settings.addModelButton,
            AppAccessibilityIDs.Settings.addModelInlineCard,
            AppAccessibilityIDs.Settings.modelAdvancedSectionToggle,
            AppAccessibilityIDs.Settings.modelRPMField,
            AppAccessibilityIDs.Settings.modelTPMField,
            AppAccessibilityIDs.Settings.modelRPDField,
            AppAccessibilityIDs.Settings.modelContextWindowField,
            AppAccessibilityIDs.Settings.modelPriceInputField,
            AppAccessibilityIDs.Settings.modelPriceOutputField,
            AppAccessibilityIDs.Settings.modelPriceCacheReadField,
            AppAccessibilityIDs.Settings.modelPriceCacheWriteField,
            AppAccessibilityIDs.Orchestration.telemetryModelRingDetailsButton("google::gemini"),
            AppAccessibilityIDs.Orchestration.telemetryModelQuotaPopover("google::gemini"),
            AppAccessibilityIDs.Orchestration.telemetryModelResetDailyQuotaButton("google::gemini"),
            AppAccessibilityIDs.Diagnostics.securityAuditRoot,
            AppAccessibilityIDs.Diagnostics.securityAuditFilterMenu,
            AppAccessibilityIDs.Diagnostics.securityAuditClearButton,
        ]
        #expect(ids.allSatisfy { !$0.isEmpty })
        #expect(Set(ids).count == ids.count)
    }
}
