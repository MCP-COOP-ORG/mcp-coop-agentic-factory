// ABOUTME: DesignSystem/Primitives/DSButtonStyle.swift
// ROLE: Нативная стратегия ButtonStyle поверх DSButtonTokenResolver и PointerHoverBridge для представлений Bare и Pill.
// BOUNDARIES: Не содержит локализованных строк и доменных моделей; читает только DSButtonConfiguration и ThemePalette.
// CONTEXT: Единый нативный стиль кнопок DesignSystem, подключаемый через .buttonStyle(.ds(...)).

package import SwiftUI

/// Нативная стратегия `ButtonStyle` для единых кнопок `DesignSystem` (`.bare` и `.pill`).
package struct DSButtonStyle: ButtonStyle {
    private let configuration: DSButtonConfiguration

    package init(_ configuration: DSButtonConfiguration = DSButtonConfiguration()) {
        self.configuration = configuration
    }

    package func makeBody(configuration buttonConfiguration: Configuration) -> some View {
        BodyView(styleConfig: configuration, buttonConfiguration: buttonConfiguration)
    }
}

private extension DSButtonStyle {
    struct BodyView: View {
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        let styleConfig: DSButtonConfiguration
        let buttonConfiguration: DSButtonStyle.Configuration

        var body: some View {
            let tokens = DSButtonTokenResolver.resolve(
                theme: theme,
                configuration: styleConfig,
                state: DSButtonInteractionState(
                    isHovered: isHovered,
                    isPressed: buttonConfiguration.isPressed,
                    isActive: styleConfig.behavior.isActive,
                    isDisabled: !isEnabled
                )
            )
            let isCircle = styleConfig.presentation == .circleFilled
            let iconPointSize = isCircle ? styleConfig.size.circleIconSize : styleConfig.size.pointSize
            let minDimension = isCircle ? styleConfig.size.circleDiameter : styleConfig.size.pointSize

            buttonConfiguration.label
                .font(.system(size: iconPointSize, weight: isCircle ? .bold : .semibold))
                .foregroundStyle(tokens.iconForeground)
                .environment(\.dsButtonForeground, tokens.foreground)
                .environment(\.dsButtonIconSize, iconPointSize)
                .padding(.horizontal, styleConfig.horizontalPadding)
                .padding(.vertical, styleConfig.verticalPadding)
                .frame(
                    minWidth: minDimension,
                    minHeight: minDimension
                )
                .background(presentationBackground(tokens))
                .overlay(presentationBorder(tokens))
                .shadow(
                    color: tokens.shadowColor,
                    radius: tokens.shadowRadius,
                    x: .zero,
                    y: tokens.shadowYOffset
                )
                .opacity(tokens.opacity)
                .scaleEffect(tokens.scale)
                .animation(DSAnimation.hover, value: isHovered)
                .animation(DSAnimation.micro, value: buttonConfiguration.isPressed)
                .animation(DSAnimation.micro, value: styleConfig.behavior.isActive)
                .applyPresentationContentShape(styleConfig.presentation)
                .focusEffectDisabled()
                .pointingHandCursor(enabled: isEnabled)
                .onHover { hovering in
                    isHovered = isEnabled && hovering
                }
                .onChange(of: isEnabled) { _, active in
                    if !active {
                        isHovered = false
                    }
                }
                .optionalHelp(styleConfig.behavior.tooltip)
        }

        @ViewBuilder
        private func presentationBackground(_ tokens: DSButtonResolvedTokens) -> some View {
            if let shape = presentationShape {
                shape.fill(tokens.background)
            }
        }

        @ViewBuilder
        private func presentationBorder(_ tokens: DSButtonResolvedTokens) -> some View {
            if let shape = presentationShape {
                shape.stroke(tokens.border, lineWidth: tokens.borderWidth)
            }
        }

        private var presentationShape: AnyShape? {
            switch styleConfig.presentation {
            case .bare: nil
            case .pill: AnyShape(Capsule(style: .continuous))
            case .circleFilled: AnyShape(Circle())
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func applyPresentationContentShape(_ presentation: DSButtonPresentation) -> some View {
        switch presentation {
        case .bare: contentShape(.rect)
        case .pill: contentShape(Capsule(style: .continuous))
        case .circleFilled: contentShape(.circle)
        }
    }

    @ViewBuilder
    func optionalForegroundStyle(_ color: Color?) -> some View {
        if let color {
            foregroundStyle(color)
        } else {
            self
        }
    }
}

package extension EnvironmentValues {
    /// Цвет текста внутри `DSButtonStyle` (отличается от `iconForeground` для активного `.neutral`).
    @Entry var dsButtonForeground: Color?
    /// Размер ведущей векторной иконки внутри `DSButtonStyle`.
    @Entry var dsButtonIconSize: CGFloat = DSControlMetrics.buttonSizeL
}

/// Лейбл кнопки с опциональными слотами `leadingIcon`/`leadingSymbol`, `title` и `trailingSymbol`, разделяющий цвет
/// ведущей иконки и текста.
package struct DSButtonLabel: View {
    @Environment(\.dsButtonForeground) private var textForeground
    @Environment(\.dsButtonIconSize) private var iconSize

    private let title: String?
    private let leadingIcon: DSIconSource?
    private let trailingSymbol: String?

    package init(
        _ title: String? = nil,
        leadingSymbol: String? = nil,
        trailingSymbol: String? = nil
    ) {
        self.init(
            title,
            leadingIcon: leadingSymbol.map(DSIconSource.symbol),
            trailingSymbol: trailingSymbol
        )
    }

    package init(
        _ title: String? = nil,
        leadingIcon: DSIconSource?,
        trailingSymbol: String? = nil
    ) {
        self.title = title
        self.leadingIcon = leadingIcon
        self.trailingSymbol = trailingSymbol
    }

    package var body: some View {
        HStack(spacing: DSSpacing.xs) {
            if let leadingIcon {
                switch leadingIcon {
                case let .symbol(name):
                    Image(systemName: name)
                case .gitBranch:
                    DSGitBranchIcon()
                        .frame(width: iconSize, height: iconSize)
                }
            }
            if let title {
                Text(title)
                    .lineLimit(1)
                    .optionalForegroundStyle(textForeground)
            }
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .scaleEffect(DSControlMetrics.trailingChevronScale)
                    .optionalForegroundStyle(textForeground)
            }
        }
    }
}

package extension ButtonStyle where Self == DSButtonStyle {
    /// Единая нативная стратегия кнопки `DesignSystem` на базе `DSButtonConfiguration`.
    static func ds(_ configuration: DSButtonConfiguration = DSButtonConfiguration()) -> DSButtonStyle {
        DSButtonStyle(configuration)
    }
}

/// Пункт выпадающего `Menu` с опциональной галочкой выбранного состояния.
package struct DSMenuOptionButton: View {
    private let title: String
    private let isSelected: Bool
    private let accessibilityID: String?
    private let action: () -> Void

    package init(
        title: String,
        isSelected: Bool,
        accessibilityID: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isSelected = isSelected
        self.accessibilityID = accessibilityID
        self.action = action
    }

    package var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if isSelected {
                    Image(systemName: AppSymbols.checkmark)
                }
            }
        }
        .optionalAccessibilityIdentifier(accessibilityID)
    }
}

package extension View {
    /// Применяет `.accessibilityIdentifier`, только если передан непустой идентификатор.
    @ViewBuilder
    func optionalAccessibilityIdentifier(_ id: String?) -> some View {
        if let id, !id.isEmpty {
            accessibilityIdentifier(id)
        } else {
            self
        }
    }

    /// Применяет `.help(...)`, только если передана непустая подсказка.
    @ViewBuilder
    func optionalHelp(_ tooltip: String) -> some View {
        if tooltip.isEmpty {
            self
        } else {
            help(tooltip)
        }
    }
}
