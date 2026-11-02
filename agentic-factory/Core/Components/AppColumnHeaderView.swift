//
//  AppColumnHeaderView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Переиспользуемая шапка структурной колонки экрана или компактного подзаголовка секции
//

import SwiftUI

/// Универсальная шапка колонки интерфейса с поддержкой двух визуальных режимов:
/// - `.columnTitle`: крупный заголовок колонки (`Workspace` / `Inspector`) с опциональной иконкой и trailing-контентом;
/// - `.compactSection`: компактный подзаголовок секции с иконкой (`Agents`, `Hooks`, `MCP`, `Models`, `Rules / Skills`, `Context`).
public struct AppColumnHeaderView<TrailingContent: View>: View {
    /// Визуальный режим отображения шапки.
    public enum Style: Sendable {
        /// Основной заголовок колонки (`pageTitle` + `textPrimary`).
        case columnTitle
        /// Компактный подзаголовок панели с иконкой (`sectionHeader` + `textSecondary`).
        case compactSection
    }

    @Environment(\.theme) private var theme

    private let title: String
    private let systemImage: String?
    private let style: Style
    private let alignment: Alignment
    private let count: Int?
    private let titleAccessibilityID: String
    private let trailingContent: TrailingContent

    public init(
        title: String,
        systemImage: String? = nil,
        style: Style = .columnTitle,
        alignment: Alignment = .center,
        count: Int? = nil,
        titleAccessibilityID: String,
        @ViewBuilder trailingContent: () -> TrailingContent
    ) {
        self.title = title
        self.systemImage = systemImage
        self.style = style
        self.alignment = alignment
        self.count = count
        self.titleAccessibilityID = titleAccessibilityID
        self.trailingContent = trailingContent()
    }

    public var body: some View {
        switch style {
        case .columnTitle:
            HStack(alignment: .center, spacing: theme.dimensions.sidebar.rowIconTextSpacing) {
                HStack(spacing: theme.dimensions.sidebar.rowIconTextSpacing) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(theme.typography.pageTitle)
                            .foregroundStyle(theme.textSecondary)
                            .accessibilityHidden(true)
                    }

                    AppTruncatedTextView(
                        title,
                        font: theme.typography.pageTitle,
                        foregroundStyle: theme.textPrimary,
                        accessibilityID: titleAccessibilityID,
                        expandsToFullWidth: false
                    )
                }
                .frame(maxWidth: .infinity, alignment: alignment)

                trailingContent
            }

        case .compactSection:
            HStack(spacing: theme.dimensions.workspace.topColumnHeaderIconSpacing) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(theme.typography.chevron)
                        .foregroundStyle(theme.textMuted)
                        .accessibilityHidden(true)
                }

                AppTruncatedTextView(
                    title,
                    font: theme.typography.sectionHeader,
                    foregroundStyle: theme.textSecondary,
                    accessibilityID: titleAccessibilityID,
                    expandsToFullWidth: false
                )

                if let count, count > 0 {
                    Text(verbatim: InfoTileSyntaxTokens.formatCountSuffix(count))
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                        .fixedSize()
                }

                trailingContent
            }
            .frame(maxWidth: .infinity, alignment: alignment)
        }
    }
}

public extension AppColumnHeaderView where TrailingContent == EmptyView {
    /// Упрощённый инициализатор для заголовка без дополнительных элементов справа.
    init(
        title: String,
        systemImage: String? = nil,
        style: Style = .columnTitle,
        alignment: Alignment = .center,
        count: Int? = nil,
        titleAccessibilityID: String
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            style: style,
            alignment: alignment,
            count: count,
            titleAccessibilityID: titleAccessibilityID
        ) {
            EmptyView()
        }
    }
}
