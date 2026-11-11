//
//  ProjectSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Контент раздела настроек подключённого проекта: канонический путь папки, переключатель доверия локальному харнесу репозитория и белый список исходящих сетевых доменов прокси (AC-8, AC-13 / OWASP ASI01 / DRY / Zero Magic)
//

import SwiftUI

/// Представление настроек конкретного подключённого проекта в `Settings -> Projects` (`AC-8`, `AC-13`).
/// Позволяет просматривать путь к папке репозитория, управлять статусом доверия (`project.isTrusted`)
/// и редактировать белый список разрешённых исходящих сетевых доменов (`project.allowedNetworkDomains`).
@MainActor
struct ProjectSettingsView: View {
    let project: ProjectResourceConfig
    var onSetTrust: ((Bool) -> Void)? = nil
    var onAddAllowedDomain: ((String) -> Void)? = nil
    var onRemoveAllowedDomain: ((String) -> Void)? = nil

    @Environment(\.theme) private var theme
    @State private var newDomainDraft: String = ""

    private var normalizedDraftDomain: String {
        LocalPermissionTokens.normalizeDomain(newDomainDraft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsContentSpacing) {
            trustSectionCard
            allowedDomainsSectionCard
        }
    }

    // MARK: - Карточка доверия репозиторию (AC-13)

    private var trustSectionCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsProjectTrustSectionTitle) {
            SettingsRowView(title: AppStrings.settingsProjectPathLabel) {
                Text(project.rootDirectoryPath)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectPathText)
            }

            AppDivider(.horizontal)

            VStack(alignment: .leading, spacing: theme.dimensions.settingsHeaderSubtitleSpacing) {
                HStack {
                    Image(
                        systemName: project.isTrusted
                            ? AppSymbols.workspaceTrustShield
                            : AppSymbols.workspaceUntrustedShield
                    )
                    .foregroundStyle(project.isTrusted ? theme.textPrimary : theme.statusWarning)

                    Text(AppStrings.settingsProjectTrustToggleTitle)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.textPrimary)

                    Spacer()

                    Toggle(
                        AppStrings.settingsProjectTrustToggleTitle,
                        isOn: Binding(
                            get: { project.isTrusted },
                            set: { newValue in onSetTrust?(newValue) }
                        )
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectTrustToggle)
                }

                Text(AppStrings.settingsProjectTrustDescription)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
            .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectTrustCard)
    }

    // MARK: - Карточка белого списка сетевых доменов прокси (con-runtime-local-permissions AC-8)

    private var allowedDomainsSectionCard: some View {
        SettingsSectionCardView(title: AppStrings.settingsProjectAllowedDomainsTitle) {
            VStack(alignment: .leading, spacing: theme.dimensions.settings.modelFormFieldSpacing) {
                Text(AppStrings.settingsProjectAllowedDomainsDescription)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: theme.dimensions.settings.modelTableColumnSpacing) {
                    TextField(AppStrings.settingsProjectDomainInputPlaceholder, text: $newDomainDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(theme.typography.body)
                        .onSubmit(submitNewDomain)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectDomainInputField)

                    Button(AppStrings.settingsProjectDomainAddButton, action: submitNewDomain)
                        .buttonStyle(.borderedProminent)
                        .disabled(normalizedDraftDomain.isEmpty)
                        .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectDomainAddButton)
                }
            }
            .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
            .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)

            AppDivider(.horizontal)

            if project.allowedNetworkDomains.isEmpty {
                Text(AppStrings.settingsProjectAllowedDomainsEmptyPlaceholder)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
                    .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectAllowedDomainsEmptyPlaceholder)
            } else {
                ForEach(Array(project.allowedNetworkDomains.enumerated()), id: \.element) { index, domain in
                    if index > 0 {
                        AppDivider(.horizontal)
                    }
                    ProjectAllowedDomainRowView(
                        domain: domain,
                        onDelete: { onRemoveAllowedDomain?(domain) }
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectAllowedDomainsCard)
    }

    private func submitNewDomain() {
        let candidate = normalizedDraftDomain
        guard !candidate.isEmpty else { return }
        newDomainDraft = ""
        onAddAllowedDomain?(candidate)
    }
}

// MARK: - Отдельная строка сохранённого домена (AttributeGraph-friendly Subview)

/// Строка одного разрешённого домена проекта с моноширинным бейджем и кнопкой удаления (`AC-8`).
private struct ProjectAllowedDomainRowView: View {
    let domain: String
    let onDelete: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
            Image(systemName: AppSymbols.permissionNetworkDomain)
                .font(theme.typography.tileAccessoryIcon)
                .foregroundStyle(theme.accentTeal)

            Text(domain)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)

            Spacer()

            AppIconButton(
                systemImage: AppSymbols.permissionDomainDelete,
                tooltip: AppStrings.settingsProjectDomainDeleteTooltip,
                variant: .minimal,
                controlSize: .small,
                imageScale: .medium,
                action: onDelete
            )
            .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectDomainDeleteButton(domain: domain))
        }
        .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settings.modelTableRowVerticalPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsProjectDomainRow(domain: domain))
    }
}
