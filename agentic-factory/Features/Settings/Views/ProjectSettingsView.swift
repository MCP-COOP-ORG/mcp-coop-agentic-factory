//
//  ProjectSettingsView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Views
//  Контент раздела настроек подключённого проекта: канонический путь папки и переключатель доверия локальному харнесу репозитория (AC-13 / OWASP ASI01 / DRY / Zero Magic)
//

import SwiftUI

/// Представление настроек конкретного подключённого проекта в `Settings -> Projects` (`AC-13`).
/// Позволяет просматривать путь к папке репозитория и управлять статусом доверия (`project.isTrusted`) для загрузки локального харнеса.
@MainActor
struct ProjectSettingsView: View {
    let project: ProjectResourceConfig
    var onSetTrust: ((Bool) -> Void)? = nil

    @Environment(\.theme) private var theme

    var body: some View {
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
}
