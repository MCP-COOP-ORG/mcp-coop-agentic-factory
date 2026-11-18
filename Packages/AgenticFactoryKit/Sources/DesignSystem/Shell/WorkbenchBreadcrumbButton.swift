// ABOUTME: DesignSystem/Shell/WorkbenchBreadcrumbButton.swift
// ROLE: Интерактивная кнопка хлебных крошек для верхней панели окна с усечением по символам, иконкой и hover-подсветкой.
// BOUNDARIES: Чистый презентационный компонент DesignSystem без зависимостей от PresentationState и Feature-модулей.
// CONTEXT: Модуль DesignSystem (Shell) пакета AgenticFactoryKit.

package import SwiftUI

private enum BreadcrumbMetrics {
    static let horizontalPadding: CGFloat = 8
    static let verticalPadding: CGFloat = 5
    static let innerSpacing: CGFloat = 6
    static let iconSize: CGFloat = 14
    static let chevronSize: CGFloat = 10
    static let ellipsis = "…"
}

package extension String {
    /// Усекает строку до `limit` символов с добавлением `…` при превышении лимита.
    func truncatedToCharacterLimit(_ limit: Int) -> (text: String, isTruncated: Bool) {
        guard limit > 0, count > limit else {
            return (self, false)
        }
        let prefixText = String(prefix(limit))
        return (prefixText + BreadcrumbMetrics.ellipsis, true)
    }
}

/// Кнопка элемента хлебных крошек в `WorkbenchHeaderBar` с иконкой слева, эллипсисом по лимиту символов и hover-подсветкой без подложки.
package struct WorkbenchBreadcrumbButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    private let title: String
    private let iconSource: DSIconSource
    private let characterLimit: Int
    private let isInteractive: Bool
    private let accessibilityID: String
    private let action: () -> Void

    package init(
        title: String,
        icon: DSIconSource,
        characterLimit: Int,
        isInteractive: Bool = true,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.iconSource = icon
        self.characterLimit = characterLimit
        self.isInteractive = isInteractive
        self.accessibilityID = accessibilityID
        self.action = action
    }

    package init(
        title: String,
        systemImage: String,
        characterLimit: Int,
        isInteractive: Bool = true,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            icon: .symbol(systemImage),
            characterLimit: characterLimit,
            isInteractive: isInteractive,
            accessibilityID: accessibilityID,
            action: action
        )
    }

    private var truncated: (text: String, isTruncated: Bool) {
        title.truncatedToCharacterLimit(characterLimit)
    }

    private var contentForegroundColor: Color {
        isHovered && isInteractive ? theme.textPrimary : theme.textSecondary
    }

    package var body: some View {
        Button(action: action) {
            HStack(spacing: BreadcrumbMetrics.innerSpacing) {
                DSIconView(source: iconSource, size: BreadcrumbMetrics.iconSize)
                    .foregroundStyle(contentForegroundColor)

                Text(truncated.text)
                    .font(DSTypography.body.weight(.medium))
                    .foregroundStyle(contentForegroundColor)
                    .lineLimit(1)

                if isInteractive {
                    Image(systemName: AppSymbols.chevronDown)
                        .font(.system(size: BreadcrumbMetrics.chevronSize, weight: .semibold))
                        .foregroundStyle(isHovered ? theme.textPrimary : theme.textMuted)
                }
            }
            .padding(.horizontal, BreadcrumbMetrics.horizontalPadding)
            .padding(.vertical, BreadcrumbMetrics.verticalPadding)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!isInteractive)
        .pointingHandCursor(enabled: isInteractive)
        .onHover { isHovered = $0 }
        .optionalHelp(truncated.isTruncated ? title : "")
        .accessibilityIdentifier(accessibilityID)
    }
}
