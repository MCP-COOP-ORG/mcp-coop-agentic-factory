//
//  AppColumnHeaderView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый некликабельный заголовок колонки или компактной секции рабочей области с декоративной иконкой SF Symbols слева (DRY / KISS)
//

import SwiftUI

/// Унифицированный заголовок колонки или компактной секции рабочей области с декоративной некликабельной иконкой SF Symbols слева от текста.
/// Переиспользуется в шапках колонок (`WorkspaceView`, `InspectorView`) и в компактном заголовке панели `Agents` (`WorkspaceTopAreaView`).
public struct AppColumnHeaderView: View {
    /// Визуальный стиль заголовка: основной заголовок колонки (`.columnTitle`) или компактная секция (`.compactSection`).
    public enum Style: Sendable {
        case columnTitle
        case compactSection
    }

    public let title: String
    public let systemImage: String
    public var style: Style
    public var alignment: Alignment
    public var titleAccessibilityID: String

    @Environment(\.theme) private var theme

    public init(
        title: String,
        systemImage: String,
        style: Style = .columnTitle,
        alignment: Alignment = .center,
        titleAccessibilityID: String
    ) {
        self.title = title
        self.systemImage = systemImage
        self.style = style
        self.alignment = alignment
        self.titleAccessibilityID = titleAccessibilityID
    }

    public var body: some View {
        switch style {
        case .columnTitle:
            HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                Image(systemName: systemImage)
                    .font(theme.typography.pageTitle)
                    .foregroundStyle(theme.textSecondary)
                    .accessibilityHidden(true)

                Text(title)
                    .font(theme.typography.pageTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .accessibilityIdentifier(titleAccessibilityID)
            }
            .frame(maxWidth: .infinity, alignment: alignment)

        case .compactSection:
            HStack(spacing: theme.dimensions.workspaceAgentsHeaderIconSpacing) {
                Image(systemName: systemImage)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)

                AppTruncatedTextView(
                    title,
                    font: theme.typography.sectionHeader,
                    foregroundStyle: theme.textSecondary
                )
            }
            .frame(maxWidth: .infinity, alignment: alignment)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(title)
            .accessibilityIdentifier(titleAccessibilityID)
        }
    }
}
