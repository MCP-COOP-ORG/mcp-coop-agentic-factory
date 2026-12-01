// ABOUTME: DesignSystem/Primitives/DSSurfaceAndBadgePrimitives.swift
// ROLE: Поверхностные и статусные атомы: DSSurfaceCard, DSBadge, DSChip, DSDivider и DSEmptyState.
// BOUNDARIES: Чистые презентационные примитивы поверх ThemePalette и DSTone без доменных зависимостей.
// CONTEXT: Базовые контейнеры поверхностей, статусные бейджи, чипы и пустые состояния DesignSystem.

package import SwiftUI

/// Вложенная карточка-контейнер на фоне `surfaceElevated` с тонкой обводкой `1pt`.
package struct DSSurfaceCard<Content: View>: View {
    @Environment(\.theme) private var theme

    private let padding: CGFloat
    private let content: () -> Content

    package init(
        padding: CGFloat = DSSpacing.lg,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.padding = padding
        self.content = content
    }

    package var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                    .fill(theme.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.lg, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
            )
    }
}

/// Компактный статусный бейдж с поддержкой семантических тонов `DSTone` и моноширинного режима.
package struct DSBadge: View {
    private enum Tokens {
        static let iconSize: CGFloat = 10
        static let verticalPadding: CGFloat = 2
    }

    @Environment(\.theme) private var theme

    private let text: String
    private let systemImage: String?
    private let tone: DSTone
    private let isMonospaced: Bool
    private let accessibilityID: String?

    package init(
        text: String,
        systemImage: String? = nil,
        tone: DSTone = .neutral,
        isMonospaced: Bool = false,
        accessibilityID: String? = nil
    ) {
        self.text = text
        self.systemImage = systemImage
        self.tone = tone
        self.isMonospaced = isMonospaced
        self.accessibilityID = accessibilityID
    }

    package var body: some View {
        HStack(spacing: DSSpacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: Tokens.iconSize, weight: .semibold))
            }
            Text(text)
                .font(isMonospaced ? DSTypography.monoMicro : DSTypography.microBadge)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(tone == .neutral ? theme.textSecondary : theme.toneColor(for: tone))
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, Tokens.verticalPadding)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .fill(theme.subtleFillColor(for: tone))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
        )
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

/// Интерактивная плашка тега или контекстного вложения с опциональным префиксом кода и кнопкой удаления.
package struct DSChip: View {
    private enum Tokens {
        static let iconSize: CGFloat = 10
        static let removeIconSize: CGFloat = 9
        static let verticalPadding: CGFloat = 3
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let text: String
    private let codePrefix: String?
    private let systemImage: String?
    private let tone: DSTone
    private let accessibilityID: String?
    private let removeAccessibilityID: String?
    private let removeTooltip: String?
    private let onTap: (() -> Void)?
    private let onRemove: (() -> Void)?

    package init(
        text: String,
        codePrefix: String? = nil,
        systemImage: String? = nil,
        tone: DSTone = .neutral,
        accessibilityID: String? = nil,
        removeAccessibilityID: String? = nil,
        removeTooltip: String? = nil,
        onTap: (() -> Void)? = nil,
        onRemove: (() -> Void)? = nil
    ) {
        self.text = text
        self.codePrefix = codePrefix
        self.systemImage = systemImage
        self.tone = tone
        self.accessibilityID = accessibilityID
        self.removeAccessibilityID = removeAccessibilityID
        self.removeTooltip = removeTooltip
        self.onTap = onTap
        self.onRemove = onRemove
    }

    package var body: some View {
        HStack(spacing: DSSpacing.xs) {
            if let onTap {
                Button(action: onTap) {
                    chipLabel
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .pointingHandCursor()
            } else {
                chipLabel
            }

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: AppSymbols.close)
                        .font(.system(size: Tokens.removeIconSize, weight: .bold))
                        .foregroundStyle(theme.textMuted)
                        .padding(DSSpacing.xxs)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .pointingHandCursor()
                .optionalHelp(removeTooltip ?? "")
                .optionalAccessibilityIdentifier(removeAccessibilityID)
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, Tokens.verticalPadding)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(isHovered && onTap != nil ? theme.surfaceHover : theme.subtleFillColor(for: tone))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
        )
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(accessibilityID)
    }

    private var chipLabel: some View {
        HStack(spacing: DSSpacing.xs) {
            if let codePrefix, !codePrefix.isEmpty {
                Text(codePrefix)
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(tone == .neutral ? theme.accentPrimary : theme.toneColor(for: tone))
            }
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: Tokens.iconSize, weight: .medium))
                    .foregroundStyle(tone == .neutral ? theme.textSecondary : theme.toneColor(for: tone))
            }
            Text(text)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
        }
    }
}

/// Разделитель в стиле `ThemePalette.divider` (или `borderSubtle`) с настраиваемой толщиной.
package struct DSDivider: View {
    @Environment(\.theme) private var theme

    private let axis: Axis
    private let thickness: CGFloat

    package init(axis: Axis = .horizontal, thickness: CGFloat = DSStroke.subtle) {
        self.axis = axis
        self.thickness = thickness
    }

    package var body: some View {
        Rectangle()
            .fill(thickness >= DSStroke.strong ? theme.borderSubtle : theme.divider)
            .frame(
                width: axis == .vertical ? thickness : nil,
                height: axis == .horizontal ? thickness : nil
            )
    }
}

/// Универсальная заглушка пустого состояния с иконкой или графическим ассетом, заголовком, подзаголовком и действием.
package struct DSEmptyState: View {
    private enum Tokens {
        static let iconSize: CGFloat = DSControlMetrics.iconSlot
        static let maxTextWidth: CGFloat = 320
    }

    private enum Visual {
        case systemIcon(String)
        case brandAsset(name: String, maxWidth: CGFloat)
    }

    @Environment(\.theme) private var theme

    private let visual: Visual
    private let title: String?
    private let subtitle: String?
    private let actionTitle: String?
    private let onAction: (() -> Void)?
    private let accessibilityID: String?

    package init(
        systemImage: String,
        title: String,
        subtitle: String? = nil,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil,
        accessibilityID: String? = nil
    ) {
        self.visual = .systemIcon(systemImage)
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = actionTitle
        self.onAction = onAction
        self.accessibilityID = accessibilityID
    }

    package init(
        assetImageName: String,
        maxImageWidth: CGFloat,
        title: String? = nil,
        subtitle: String? = nil,
        accessibilityID: String? = nil
    ) {
        self.visual = .brandAsset(name: assetImageName, maxWidth: maxImageWidth)
        self.title = title
        self.subtitle = subtitle
        self.actionTitle = nil
        self.onAction = nil
        self.accessibilityID = accessibilityID
    }

    package var body: some View {
        VStack(spacing: DSSpacing.md) {
            visualHeader

            if hasTextBlock {
                VStack(spacing: DSSpacing.xs) {
                    if let title, !title.isEmpty {
                        Text(title)
                            .font(titleFont)
                            .foregroundStyle(titleColor)
                            .multilineTextAlignment(.center)
                    }

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: Tokens.maxTextWidth)
            }

            if let actionTitle, let onAction {
                Button(action: onAction) {
                    DSButtonLabel(actionTitle)
                }
                .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            }
        }
        .padding(DSSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .accessibilityElement(children: hasTextBlock || actionTitle != nil ? .contain : .ignore)
        .accessibilityAddTraits(hasTextBlock || actionTitle != nil ? [] : .isImage)
        .optionalAccessibilityIdentifier(accessibilityID)
    }

    @ViewBuilder
    private var visualHeader: some View {
        switch visual {
        case let .systemIcon(systemImage):
            Image(systemName: systemImage)
                .font(.system(size: Tokens.iconSize, weight: .regular))
                .foregroundStyle(theme.textMuted)
        case let .brandAsset(name, maxWidth):
            Image(name, bundle: .module)
                .renderingMode(.template)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: maxWidth)
                .foregroundStyle(theme.textSecondary)
                .opacity(DSChatMetrics.welcomeLogoOpacity)
        }
    }

    private var hasTextBlock: Bool {
        !(title?.isEmpty ?? true) || !(subtitle?.isEmpty ?? true)
    }

    private var titleFont: Font {
        switch visual {
        case .systemIcon:
            DSTypography.cardTitle
        case .brandAsset:
            DSTypography.caption
        }
    }

    private var titleColor: Color {
        switch visual {
        case .systemIcon:
            theme.textPrimary
        case .brandAsset:
            theme.textSecondary
        }
    }
}
