// ABOUTME: FeatureSettings/Sandbox/SettingsNetworkAndBrowserCardView.swift
// ROLE: Карточка управления Egress-доменами проекта, read-only привязками Zero-Secret и политикой [SA-4] браузера.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; секреты Keychain никогда не отображаются и не запрашиваются.
// CONTEXT: Встраивается в RuntimeSandboxSectionView единого окна настроек.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Карточка сетевого периметра проекта, Zero-Secret сервисов и правил `[SA-4]` браузера.
struct SettingsNetworkAndBrowserCardView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var allowedDomainDraft = ""
    @State private var blockedDomainDraft = ""

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var policy: ProjectSecurityPolicy {
        settingsStore.projectSecurityPolicy
    }

    private var downloadPolicyBinding: Binding<BrowserDownloadPolicy> {
        Binding(
            get: { policy.browserDownloadPolicy },
            set: { newPolicy in
                Task {
                    await settingsStore.setBrowserPolicy(
                        allowedDomains: policy.browserAllowedDomains,
                        blockedDomains: policy.browserBlockedDomains,
                        downloadPolicy: newPolicy
                    )
                }
            }
        )
    }

    private var downloadPolicyItems: [DSSegmentItem<BrowserDownloadPolicy>] {
        BrowserDownloadPolicy.allCases.map { item in
            DSSegmentItem(
                id: item,
                title: AppStrings.ZeroTrust.browserDownloadPolicyTitle(item, manager: languageManager)
            )
        }
    }

    var body: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                egressDomainsSection
                DSDivider()
                zeroSecretSection
                DSDivider()
                browserPolicySection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task {
            await settingsStore.refreshZeroSecretBindings()
        }
    }

    private var egressDomainsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Label(
                AppStrings.Settings.projectSettingsNetworkSectionTitle(manager: languageManager),
                systemImage: AppSymbols.network
            )
            .font(DSTypography.cardTitle)
            .foregroundStyle(theme.textPrimary)

            if policy.allowedEgressDomains.isEmpty {
                Text(AppStrings.Settings.projectSettingsNoDomains(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
            } else {
                ForEach(policy.allowedEgressDomains, id: \.self) { domain in
                    DomainChipRow(
                        domain: domain,
                        removeAccessibilityID: AppAccessibilityIDs.Settings.projectRemoveAllowedDomainButton(domain)
                    ) {
                        Task { await settingsStore.revokeEgressDomain(domain) }
                    }
                }
            }
        }
    }

    private var zeroSecretSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Label(
                AppStrings.ZeroTrust.zeroSecretSectionTitle(manager: languageManager),
                systemImage: AppSymbols.key
            )
            .font(DSTypography.cardTitle)
            .foregroundStyle(theme.textPrimary)

            if settingsStore.zeroSecretBindings.isEmpty {
                Text(AppStrings.ZeroTrust.zeroSecretEmptyState(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
            } else {
                ForEach(settingsStore.zeroSecretBindings) { binding in
                    ZeroSecretBindingRow(binding: binding, languageManager: languageManager)
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.zeroSecretSection)
    }

    private var browserPolicySection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Label(
                AppStrings.ZeroTrust.browserPolicySectionTitle(manager: languageManager),
                systemImage: AppSymbols.globe
            )
            .font(DSTypography.cardTitle)
            .foregroundStyle(theme.textPrimary)

            browserDownloadControl
            browserAllowedDomainsEditor
            browserBlockedDomainsEditor
        }
    }

    private var browserDownloadControl: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.ZeroTrust.browserDownloadPolicyLabel(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            DSSegmentedControl(
                items: downloadPolicyItems,
                selection: downloadPolicyBinding,
                size: .regular,
                accessibilityID: AppAccessibilityIDs.Settings.browserDownloadPolicyControl
            )

            Text(AppStrings.ZeroTrust.browserDownloadPolicyDescription(
                policy.browserDownloadPolicy,
                manager: languageManager
            ))
            .font(DSTypography.caption)
            .foregroundStyle(theme.textMuted)
        }
    }

    private var browserAllowedDomainsEditor: some View {
        BrowserDomainListEditor(
            title: AppStrings.ZeroTrust.browserAllowedDomainsLabel(manager: languageManager),
            placeholder: AppStrings.Settings.projectSettingsDomainPlaceholder(manager: languageManager),
            addButtonTitle: AppStrings.Settings.projectSettingsAddDomain(manager: languageManager),
            domains: policy.browserAllowedDomains,
            draftText: $allowedDomainDraft,
            fieldAccessibilityID: AppAccessibilityIDs.Settings.browserAllowedDomainField,
            addAccessibilityID: AppAccessibilityIDs.Settings.browserAddAllowedDomainButton,
            removeAccessibilityID: { AppAccessibilityIDs.Settings.browserRemoveAllowedDomainButton($0) },
            onAdd: addAllowedBrowserDomain,
            onRemove: removeAllowedBrowserDomain
        )
    }

    private var browserBlockedDomainsEditor: some View {
        BrowserDomainListEditor(
            title: AppStrings.ZeroTrust.browserBlockedDomainsLabel(manager: languageManager),
            placeholder: AppStrings.Settings.projectSettingsDomainPlaceholder(manager: languageManager),
            addButtonTitle: AppStrings.Settings.projectSettingsAddDomain(manager: languageManager),
            domains: policy.browserBlockedDomains,
            draftText: $blockedDomainDraft,
            fieldAccessibilityID: AppAccessibilityIDs.Settings.browserBlockedDomainField,
            addAccessibilityID: AppAccessibilityIDs.Settings.browserAddBlockedDomainButton,
            removeAccessibilityID: { AppAccessibilityIDs.Settings.browserRemoveBlockedDomainButton($0) },
            onAdd: addBlockedBrowserDomain,
            onRemove: removeBlockedBrowserDomain
        )
    }

    private func addAllowedBrowserDomain() {
        let normalized = LocalPermissionTokens.normalizeDomain(allowedDomainDraft)
        guard !normalized.isEmpty else { return }
        allowedDomainDraft = ""
        let updated = policy.browserAllowedDomains + [normalized]
        Task {
            await settingsStore.setBrowserPolicy(
                allowedDomains: updated,
                blockedDomains: policy.browserBlockedDomains,
                downloadPolicy: policy.browserDownloadPolicy
            )
        }
    }

    private func removeAllowedBrowserDomain(_ domain: String) {
        let updated = policy.browserAllowedDomains.filter { $0 != domain }
        Task {
            await settingsStore.setBrowserPolicy(
                allowedDomains: updated,
                blockedDomains: policy.browserBlockedDomains,
                downloadPolicy: policy.browserDownloadPolicy
            )
        }
    }

    private func addBlockedBrowserDomain() {
        let normalized = LocalPermissionTokens.normalizeDomain(blockedDomainDraft)
        guard !normalized.isEmpty else { return }
        blockedDomainDraft = ""
        let updated = policy.browserBlockedDomains + [normalized]
        Task {
            await settingsStore.setBrowserPolicy(
                allowedDomains: policy.browserAllowedDomains,
                blockedDomains: updated,
                downloadPolicy: policy.browserDownloadPolicy
            )
        }
    }

    private func removeBlockedBrowserDomain(_ domain: String) {
        let updated = policy.browserBlockedDomains.filter { $0 != domain }
        Task {
            await settingsStore.setBrowserPolicy(
                allowedDomains: policy.browserAllowedDomains,
                blockedDomains: updated,
                downloadPolicy: policy.browserDownloadPolicy
            )
        }
    }
}

private struct ZeroSecretBindingRow: View {
    @Environment(\.theme) private var theme

    let binding: ZeroSecretServiceBinding
    let languageManager: LanguageManager

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(binding.displayName)
                    .font(DSTypography.callout.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                Text(binding.allowedHost)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
            }
            Spacer(minLength: DSSpacing.xs)
            DSBadge(
                text: binding.isKeychainConfigured
                    ? AppStrings.ZeroTrust.zeroSecretConfiguredBadge(manager: languageManager)
                    : AppStrings.ZeroTrust.zeroSecretMissingBadge(manager: languageManager),
                tone: binding.isKeychainConfigured ? .success : .warning
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.zeroSecretServiceRow(binding.serviceID))
    }
}

private struct BrowserDomainListEditor: View {
    @Environment(\.theme) private var theme

    let title: String
    let placeholder: String
    let addButtonTitle: String
    let domains: [String]
    @Binding var draftText: String
    let fieldAccessibilityID: String
    let addAccessibilityID: String
    let removeAccessibilityID: (String) -> String
    let onAdd: () -> Void
    let onRemove: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(title)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: DSSpacing.sm) {
                DSTextField(
                    placeholder: placeholder,
                    text: $draftText,
                    accessibilityID: fieldAccessibilityID,
                    onSubmit: onAdd
                )

                Button(action: onAdd) {
                    DSButtonLabel(addButtonTitle)
                }
                .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                .disabled(draftText.trimmedNonEmpty == nil)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier(addAccessibilityID)
            }

            ForEach(domains, id: \.self) { domain in
                DomainChipRow(
                    domain: domain,
                    removeAccessibilityID: removeAccessibilityID(domain)
                ) {
                    onRemove(domain)
                }
            }
        }
    }
}

private struct DomainChipRow: View {
    @Environment(\.theme) private var theme

    let domain: String
    let removeAccessibilityID: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            Text(domain)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onRemove) {
                DSButtonLabel(leadingSymbol: AppSymbols.close)
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            .accessibilityIdentifier(removeAccessibilityID)
        }
        .padding(.vertical, DSSpacing.xxs)
    }
}
