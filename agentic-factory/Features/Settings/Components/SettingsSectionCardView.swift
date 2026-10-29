//
//  SettingsSectionCardView.swift
//  MCP Coop: Agentic Factory
//  Features/Settings/Components
//  Универсальная шапка вкладки, карточка секции настроек и переиспользуемая строка параметра (DRY / KISS / Zero Magic Numbers)
//

import SwiftUI

/// Единая переиспользуемая шапка раздела настроек (заголовок + описание под ним).
struct SettingsPageHeaderView: View {
    let section: SettingsSection

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsHeaderSubtitleSpacing) {
            Text(section.title)
                .font(theme.typography.pageTitle)
                .foregroundStyle(theme.textPrimary)
                .accessibilityIdentifier(section.pageTitleAccessibilityID)

            Text(section.subtitle)
                .font(theme.typography.body)
                .foregroundStyle(theme.textSecondary)
        }
    }
}

/// Универсальный контейнер группы настроек со скруглённой рамкой `theme.borderSubtle` и опциональным подзаголовком группы.
struct SettingsSectionCardView<Content: View>: View {
    var title: String? = nil
    @ViewBuilder let content: () -> Content

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settingsSectionTitleSpacing) {
            if let title {
                Text(title)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.textPrimary)
            }

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: theme.dimensions.settingsCardCornerRadius, style: .continuous)
                    .fill(theme.surfaceContent)
            )
            .overlay(
                RoundedRectangle(cornerRadius: theme.dimensions.settingsCardCornerRadius, style: .continuous)
                    .stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
            )
        }
    }
}

/// Универсальная строка параметра внутри `SettingsSectionCardView` (слева заголовок, справа любой SwiftUI-контрол).
struct SettingsRowView<Control: View>: View {
    let title: String
    @ViewBuilder let control: () -> Control

    @Environment(\.theme) private var theme

    var body: some View {
        HStack {
            Text(title)
                .font(theme.typography.body)
                .foregroundStyle(theme.textPrimary)

            Spacer()

            control()
        }
        .padding(.horizontal, theme.dimensions.settingsCardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settingsCardRowVerticalPadding)
    }
}
