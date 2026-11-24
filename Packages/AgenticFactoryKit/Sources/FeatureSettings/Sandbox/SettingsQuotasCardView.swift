// ABOUTME: FeatureSettings/Sandbox/SettingsQuotasCardView.swift
// ROLE: Карточка настройки ресурсных квот песочницы (CPU, RAM, таймаут, лимит вывода и параллелизм).
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; диапазоны и шаги берутся из Domain SSOT.
// CONTEXT: Встраивается в RuntimeSandboxSectionView единого окна настроек.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Карточка конфигурации жёстких ресурсных квот песочницы (Anti-DoS).
struct SettingsQuotasCardView: View {
    private enum Tokens {
        static let cpuStep = 1
        static let memoryStepMB = 256
        static let timeoutStepSeconds = 10
        static let outputStepBytes = 65536
        static let concurrentStep = 1
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var quota: SandboxResourceQuota {
        settingsStore.sandboxResourceQuota
    }

    var body: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(AppStrings.ZeroTrust.quotasSectionTitle(manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                cpuRow
                DSDivider()
                memoryRow
                DSDivider()
                timeoutRow
                DSDivider()
                outputRow
                DSDivider()
                concurrentRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var cpuRow: some View {
        QuotaStepperRow(
            title: AppStrings.ZeroTrust.quotasCPULabel(manager: languageManager),
            valueText: "\(quota.maxCPUCount) vCPU",
            value: quotaBinding(\.maxCPUCount),
            range: SandboxResourceQuota.cpuCountRange,
            step: Tokens.cpuStep,
            accessibilityID: AppAccessibilityIDs.Settings.quotaCPUStepper
        )
    }

    private var memoryRow: some View {
        QuotaStepperRow(
            title: AppStrings.ZeroTrust.quotasMemoryLabel(manager: languageManager),
            valueText: AppStrings.ZeroTrust.formattedMemoryMB(quota.maxMemoryMB, manager: languageManager),
            value: quotaBinding(\.maxMemoryMB),
            range: SandboxResourceQuota.memoryMBRange,
            step: Tokens.memoryStepMB,
            accessibilityID: AppAccessibilityIDs.Settings.quotaMemoryStepper
        )
    }

    private var timeoutRow: some View {
        QuotaStepperRow(
            title: AppStrings.ZeroTrust.quotasTimeoutLabel(manager: languageManager),
            valueText: "\(quota.commandTimeoutSeconds)s",
            value: quotaBinding(\.commandTimeoutSeconds),
            range: SandboxResourceQuota.timeoutSecondsRange,
            step: Tokens.timeoutStepSeconds,
            accessibilityID: AppAccessibilityIDs.Settings.quotaTimeoutStepper
        )
    }

    private var outputRow: some View {
        QuotaStepperRow(
            title: AppStrings.ZeroTrust.quotasOutputLabel(manager: languageManager),
            valueText: AppStrings.ZeroTrust.formattedOutputBytes(quota.maxOutputBytes, manager: languageManager),
            value: quotaBinding(\.maxOutputBytes),
            range: SandboxResourceQuota.outputBytesRange,
            step: Tokens.outputStepBytes,
            accessibilityID: AppAccessibilityIDs.Settings.quotaOutputStepper
        )
    }

    private var concurrentRow: some View {
        QuotaStepperRow(
            title: AppStrings.ZeroTrust.quotasConcurrentLabel(manager: languageManager),
            valueText: "\(quota.maxConcurrentSandboxes)",
            value: quotaBinding(\.maxConcurrentSandboxes),
            range: SandboxResourceQuota.concurrentSandboxesRange,
            step: Tokens.concurrentStep,
            accessibilityID: AppAccessibilityIDs.Settings.quotaConcurrentStepper
        )
    }

    private func quotaBinding(_ keyPath: WritableKeyPath<SandboxResourceQuota, Int>) -> Binding<Int> {
        Binding(
            get: { settingsStore.sandboxResourceQuota[keyPath: keyPath] },
            set: { newValue in
                var updated = settingsStore.sandboxResourceQuota
                updated[keyPath: keyPath] = newValue
                Task { await settingsStore.setSandboxResourceQuota(updated) }
            }
        )
    }
}

/// Изолированная строка stepper-контрола квоты с моноширинным значением.
private struct QuotaStepperRow: View {
    @Environment(\.theme) private var theme

    let title: String
    let valueText: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let accessibilityID: String

    var body: some View {
        SettingsCompactRow(title: title) {
            HStack(spacing: DSSpacing.sm) {
                Text(valueText)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)

                Stepper("", value: $value, in: range, step: step)
                    .labelsHidden()
                    .accessibilityIdentifier(accessibilityID)
            }
        }
    }
}
