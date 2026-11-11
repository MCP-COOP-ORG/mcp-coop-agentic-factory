//
//  AppActionBannerCardView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Переиспользуемый неблокирующий карточный баннер рабочей области (MCP Escalation, /learn Review и др.): единый каркас иконки, заголовка, описания, опционального раскрываемого блока деталей и слота кнопок действий (100% DRY / SRP / Zero Magic)
//

import SwiftUI

/// Унифицированный неблокирующий баннер рабочей области с акцентной рамкой и опциональной нижней секцией предпросмотра (`100% DRY`).
public struct AppActionBannerCardView<ActionsContent: View, DetailContent: View>: View {
    public static var defaultSubtitleLineLimit: Int { 2 }

    public let leadingSymbol: String
    public let accentColor: Color
    public let title: String
    public let subtitle: String
    public let subtitleLineLimit: Int
    public let accessibilityID: String
    private let actionsContent: ActionsContent
    private let detailContent: DetailContent

    @Environment(\.theme) private var theme

    public init(
        leadingSymbol: String,
        accentColor: Color,
        title: String,
        subtitle: String,
        subtitleLineLimit: Int = Self.defaultSubtitleLineLimit,
        accessibilityID: String,
        @ViewBuilder actions: () -> ActionsContent,
        @ViewBuilder detail: () -> DetailContent
    ) {
        self.leadingSymbol = leadingSymbol
        self.accentColor = accentColor
        self.title = title
        self.subtitle = subtitle
        self.subtitleLineLimit = subtitleLineLimit
        self.accessibilityID = accessibilityID
        self.actionsContent = actions()
        self.detailContent = detail()
    }

    public var body: some View {
        let tileMetrics = theme.dimensions.tile
        VStack(alignment: .leading, spacing: tileMetrics.listSpacing) {
            HStack(spacing: tileMetrics.rowHorizontalPadding) {
                Image(systemName: leadingSymbol)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(accentColor)

                VStack(alignment: .leading, spacing: tileMetrics.tagVerticalSpacing) {
                    Text(title)
                        .font(theme.typography.tileTitle)
                        .foregroundStyle(theme.textPrimary)

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(theme.typography.tileTag)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(subtitleLineLimit)
                    }
                }

                Spacer(minLength: tileMetrics.rowHorizontalPadding)

                HStack(spacing: tileMetrics.topRowItemSpacing) {
                    actionsContent
                }
            }

            detailContent
        }
        .padding(.horizontal, tileMetrics.rowHorizontalPadding)
        .padding(.vertical, tileMetrics.listSpacing)
        .background(theme.surfaceSidebar)
        .clipShape(RoundedRectangle(cornerRadius: tileMetrics.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: tileMetrics.cornerRadius, style: .continuous)
                .stroke(accentColor.opacity(AppAnimations.tileActiveBorderOpacity), lineWidth: theme.dimensions.dividerThickness)
        )
        .padding(.bottom, theme.dimensions.workspace.checkoutBarBottomSpacing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityID)
    }
}

public extension AppActionBannerCardView where DetailContent == EmptyView {
    init(
        leadingSymbol: String,
        accentColor: Color,
        title: String,
        subtitle: String,
        subtitleLineLimit: Int = Self.defaultSubtitleLineLimit,
        accessibilityID: String,
        @ViewBuilder actions: () -> ActionsContent
    ) {
        self.init(
            leadingSymbol: leadingSymbol,
            accentColor: accentColor,
            title: title,
            subtitle: subtitle,
            subtitleLineLimit: subtitleLineLimit,
            accessibilityID: accessibilityID,
            actions: actions,
            detail: { EmptyView() }
        )
    }
}
