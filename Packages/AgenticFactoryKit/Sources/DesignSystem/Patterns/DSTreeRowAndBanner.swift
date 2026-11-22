// ABOUTME: DesignSystem/Patterns/DSTreeRowAndBanner.swift
// ROLE: Составные паттерны иерархических строк дерева (DSTreeRow) и неблокирующих карточных баннеров (DSBanner).
// BOUNDARIES: Принимают только чистые презентационные параметры и ViewBuilder-слоты без привязки к сторам состояния.
// CONTEXT: Переиспользуемые молекулы DesignSystem/Patterns для деревьев навигации, диффов, инлайновых и системных уведомлений.

package import SwiftUI

private enum TreeRowTokens {
    static let iconSize: CGFloat = 13
    static let chevronSize: CGFloat = 10
    static let chevronSlotWidth: CGFloat = 16
}

/// Универсальная строка иерархического списка/дерева для проектов, графа контекста и Git-диффов.
package struct DSTreeRow<TrailingActions: View>: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let title: String
    private let subtitle: String?
    private let systemImage: String
    private let indentLevel: Int
    private let isExpandable: Bool
    private let isExpanded: Bool
    private let isSelected: Bool
    private let badgeText: String?
    private let tone: DSTone
    private let accessibilityID: String?
    private let onToggleExpand: (() -> Void)?
    private let onSelect: () -> Void
    private let trailingActions: () -> TrailingActions

    package init(
        title: String,
        subtitle: String? = nil,
        systemImage: String,
        indentLevel: Int = 0,
        isExpandable: Bool = false,
        isExpanded: Bool = false,
        isSelected: Bool = false,
        badgeText: String? = nil,
        tone: DSTone = .neutral,
        accessibilityID: String? = nil,
        onToggleExpand: (() -> Void)? = nil,
        onSelect: @escaping () -> Void,
        @ViewBuilder trailingActions: @escaping () -> TrailingActions
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.indentLevel = indentLevel
        self.isExpandable = isExpandable
        self.isExpanded = isExpanded
        self.isSelected = isSelected
        self.badgeText = badgeText
        self.tone = tone
        self.accessibilityID = accessibilityID
        self.onToggleExpand = onToggleExpand
        self.onSelect = onSelect
        self.trailingActions = trailingActions
    }

    package var body: some View {
        HStack(spacing: DSSpacing.sm) {
            if isExpandable {
                Button {
                    onToggleExpand?()
                } label: {
                    Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                        .font(.system(size: TreeRowTokens.chevronSize, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: TreeRowTokens.chevronSlotWidth, height: DSControlMetrics.compactHeight)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .pointingHandCursor()
            } else {
                Spacer()
                    .frame(width: TreeRowTokens.chevronSlotWidth)
            }

            Image(systemName: systemImage)
                .font(.system(size: TreeRowTokens.iconSize, weight: .medium))
                .foregroundStyle(
                    tone == .neutral
                        ? (isSelected ? theme.accentPrimary : theme.textSecondary)
                        : theme.toneColor(for: tone)
                )

            VStack(alignment: .leading, spacing: .zero) {
                Text(title)
                    .font(DSTypography.callout.weight(isSelected ? .medium : .regular))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: DSSpacing.sm)

            if let badgeText, !badgeText.isEmpty {
                DSBadge(text: badgeText, tone: tone, isMonospaced: true)
            }

            trailingActions()
        }
        .padding(.leading, DSSpacing.sm + CGFloat(max(0, indentLevel)) * DSControlMetrics.treeIndentStep)
        .padding(.trailing, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .frame(minHeight: DSControlMetrics.treeRowHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(isSelected ? theme.surfaceSelected : (isHovered ? theme.surfaceHover : .clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .strokeBorder(
                    isSelected ? theme.accentPrimary.opacity(DSOpacity.borderTint) : .clear,
                    lineWidth: DSStroke.subtle
                )
        )
        .contentShape(.rect(cornerRadius: DSRadius.sm))
        .onTapGesture(perform: onSelect)
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

package extension DSTreeRow where TrailingActions == EmptyView {
    /// Упрощённый инициализатор строки дерева без правых кнопок действий.
    init(
        title: String,
        subtitle: String? = nil,
        systemImage: String,
        indentLevel: Int = 0,
        isExpandable: Bool = false,
        isExpanded: Bool = false,
        isSelected: Bool = false,
        badgeText: String? = nil,
        tone: DSTone = .neutral,
        accessibilityID: String? = nil,
        onToggleExpand: (() -> Void)? = nil,
        onSelect: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            systemImage: systemImage,
            indentLevel: indentLevel,
            isExpandable: isExpandable,
            isExpanded: isExpanded,
            isSelected: isSelected,
            badgeText: badgeText,
            tone: tone,
            accessibilityID: accessibilityID,
            onToggleExpand: onToggleExpand,
            onSelect: onSelect,
            trailingActions: { EmptyView() }
        )
    }
}

private enum BannerTokens {
    static let iconSize: CGFloat = 15
}

/// Универсальный информационный или предупреждающий баннер в стиле `surfaceElevated`.
package struct DSBanner<ActionsContent: View, DetailContent: View>: View {
    @Environment(\.theme) private var theme

    private let tone: DSTone
    private let leadingSymbol: String?
    private let code: String?
    private let title: String
    private let message: String
    private let accessibilityID: String?
    private let dismissAccessibilityID: String?
    private let dismissTooltip: String
    private let onDismiss: (() -> Void)?
    private let actions: () -> ActionsContent
    private let detail: () -> DetailContent

    package init(
        tone: DSTone = .info,
        leadingSymbol: String? = nil,
        code: String? = nil,
        title: String,
        message: String,
        accessibilityID: String? = nil,
        dismissAccessibilityID: String? = nil,
        dismissTooltip: String = "",
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder actions: @escaping () -> ActionsContent,
        @ViewBuilder detail: @escaping () -> DetailContent
    ) {
        self.tone = tone
        self.leadingSymbol = leadingSymbol
        self.code = code
        self.title = title
        self.message = message
        self.accessibilityID = accessibilityID
        self.dismissAccessibilityID = dismissAccessibilityID
        self.dismissTooltip = dismissTooltip
        self.onDismiss = onDismiss
        self.actions = actions
        self.detail = detail
    }

    private var effectiveSymbol: String {
        if let leadingSymbol {
            return leadingSymbol
        }
        switch tone {
        case .success:
            return AppSymbols.statusSuccess
        case .warning:
            return AppSymbols.statusWarning
        case .danger:
            return AppSymbols.statusError
        default:
            return AppSymbols.statusInfo
        }
    }

    package var body: some View {
        HStack(alignment: .top, spacing: DSSpacing.md) {
            Image(systemName: effectiveSymbol)
                .font(.system(size: BannerTokens.iconSize, weight: .semibold))
                .foregroundStyle(theme.toneColor(for: tone))
                .padding(.top, DSSpacing.xxs)

            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.sm) {
                    Text(title)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)

                    if let code, !code.isEmpty {
                        DSBadge(text: code, tone: tone, isMonospaced: true)
                    }
                }

                Text(message)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                detail()
                actions()
            }

            Spacer(minLength: DSSpacing.sm)

            if let onDismiss {
                Button(action: onDismiss) {
                    DSButtonLabel(leadingSymbol: AppSymbols.close)
                }
                .buttonStyle(.ds(.bare(
                    tone: .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(tooltip: dismissTooltip)
                )))
                .optionalAccessibilityIdentifier(dismissAccessibilityID)
            }
        }
        .padding(DSSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
        )
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

package extension DSBanner where DetailContent == EmptyView {
    /// Инициализатор баннера со слотом кнопок действий и без дополнительного блока деталей.
    init(
        tone: DSTone = .info,
        leadingSymbol: String? = nil,
        code: String? = nil,
        title: String,
        message: String,
        accessibilityID: String? = nil,
        dismissAccessibilityID: String? = nil,
        dismissTooltip: String = "",
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder actions: @escaping () -> ActionsContent
    ) {
        self.init(
            tone: tone,
            leadingSymbol: leadingSymbol,
            code: code,
            title: title,
            message: message,
            accessibilityID: accessibilityID,
            dismissAccessibilityID: dismissAccessibilityID,
            dismissTooltip: dismissTooltip,
            onDismiss: onDismiss,
            actions: actions,
            detail: { EmptyView() }
        )
    }
}

package extension DSBanner where ActionsContent == EmptyView, DetailContent == EmptyView {
    /// Компактный информационный баннер без дополнительных слотов действий и деталей.
    init(
        tone: DSTone = .info,
        leadingSymbol: String? = nil,
        code: String? = nil,
        title: String,
        message: String,
        accessibilityID: String? = nil,
        dismissAccessibilityID: String? = nil,
        dismissTooltip: String = "",
        onDismiss: (() -> Void)? = nil
    ) {
        self.init(
            tone: tone,
            leadingSymbol: leadingSymbol,
            code: code,
            title: title,
            message: message,
            accessibilityID: accessibilityID,
            dismissAccessibilityID: dismissAccessibilityID,
            dismissTooltip: dismissTooltip,
            onDismiss: onDismiss,
            actions: { EmptyView() },
            detail: { EmptyView() }
        )
    }
}
