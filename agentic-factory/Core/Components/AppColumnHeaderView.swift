//
//  AppColumnHeaderView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый некликабельный заголовок колонки рабочей области с декоративной иконкой SF Symbols слева (DRY / KISS)
//

import SwiftUI

/// Унифицированный заголовок колонки рабочей области с декоративной некликабельной иконкой SF Symbols слева от текста.
/// Переиспользуется в центральной колонке Проекта (`DetailView`) и колонке Пайплайна (`PipelineView`).
public struct AppColumnHeaderView: View {
    public let title: String
    public let systemImage: String
    public var alignment: Alignment
    public var titleAccessibilityID: String

    @Environment(\.theme) private var theme

    public init(
        title: String,
        systemImage: String,
        alignment: Alignment = .center,
        titleAccessibilityID: String
    ) {
        self.title = title
        self.systemImage = systemImage
        self.alignment = alignment
        self.titleAccessibilityID = titleAccessibilityID
    }

    public var body: some View {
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
    }
}
