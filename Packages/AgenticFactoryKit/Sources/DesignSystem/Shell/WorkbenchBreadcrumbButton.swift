// ABOUTME: DesignSystem/Shell/WorkbenchBreadcrumbButton.swift
// ROLE: Интерактивная кнопка хлебных крошек для верхней панели окна с усечением по символам, иконкой и hover-подсветкой.
// BOUNDARIES: Чистый презентационный компонент DesignSystem без зависимостей от PresentationState и Feature-модулей.
// CONTEXT: Модуль DesignSystem (Shell) пакета AgenticFactoryKit.

package import SwiftUI

private enum BreadcrumbMetrics {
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

/// Кнопка элемента хлебных крошек в `WorkbenchHeaderBar` на едином стиле `DSButtonStyle` (`.bare`, `.neutral`, `.m`).
package struct WorkbenchBreadcrumbButton: View {
    private let title: String
    private let iconSource: DSIconSource
    private let characterLimit: Int
    private let isInteractive: Bool
    private let isActive: Bool
    private let accessibilityID: String
    private let action: () -> Void

    package init(
        title: String,
        icon: DSIconSource,
        characterLimit: Int,
        isInteractive: Bool = true,
        isActive: Bool = false,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.iconSource = icon
        self.characterLimit = characterLimit
        self.isInteractive = isInteractive
        self.isActive = isActive
        self.accessibilityID = accessibilityID
        self.action = action
    }

    package init(
        title: String,
        systemImage: String,
        characterLimit: Int,
        isInteractive: Bool = true,
        isActive: Bool = false,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            icon: .symbol(systemImage),
            characterLimit: characterLimit,
            isInteractive: isInteractive,
            isActive: isActive,
            accessibilityID: accessibilityID,
            action: action
        )
    }

    private var truncated: (text: String, isTruncated: Bool) {
        title.truncatedToCharacterLimit(characterLimit)
    }

    package var body: some View {
        Button(action: action) {
            DSButtonLabel(
                truncated.text,
                leadingIcon: iconSource,
                trailingSymbol: isInteractive ? AppSymbols.chevronDown : nil
            )
            .dsGlassHeaderPill()
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: isActive,
                tooltip: truncated.isTruncated ? title : ""
            )
        )))
        .disabled(!isInteractive)
        .frame(minHeight: DSControlMetrics.compactHeight, alignment: .center)
        .accessibilityIdentifier(accessibilityID)
    }
}
