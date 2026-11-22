// ABOUTME: DesignSystem/Patterns/DSModalFrame.swift
// ROLE: Унифицированный конфигурируемый модальный контейнер с токенами размеров (S/M/L/adaptive), позиционированием и Liquid Glass.
// BOUNDARIES: Чистый UI-компонент DesignSystem; не содержит бизнес-логики и не импортирует PresentationState.
// CONTEXT: Единый модальный каркас с пресетами размеров, привязкой к краям окна и фактурным внутренним блоком.

package import SwiftUI

private enum ModalFrameTokens {
    static let cornerRadius: CGFloat = DSRadius.card
    static let adaptiveMinWidth: CGFloat = 360
    static let adaptiveMaxWidth: CGFloat = 1024
    static let adaptiveMinHeight: CGFloat = 160
    static let adaptiveMaxHeight: CGFloat = 768
    static let smallWidth: CGFloat = 480
    static let smallHeight: CGFloat = 360
    static let mediumWidth: CGFloat = 680
    static let mediumHeight: CGFloat = 520
    static let largeWidth: CGFloat = 920
    static let largeHeight: CGFloat = 680
    static let smallSize = CGSize(width: smallWidth, height: smallHeight)
    static let mediumSize = CGSize(width: mediumWidth, height: mediumHeight)
    static let largeSize = CGSize(width: largeWidth, height: largeHeight)
    static let glassTintOpacity: Double = 0.35
    static let contentPadding: CGFloat = 20
    static let innerPadding: CGFloat = 5
    static let innerCornerRadius: CGFloat = DSRadius.sm
    static let innerShadowRadius: CGFloat = 3
    static let innerShadowY: CGFloat = 1
    static let innerShadowOpacity: Double = 0.45
    static let grainIntensity: Float = 0.025
    static let closeButtonSize: CGFloat = 18
    static let headerIconSize: CGFloat = 14
    static let headerTitleSize: CGFloat = 16
    static let closeBarPadding: CGFloat = 10
    static let glassContainerSpacing: CGFloat = 8
    static let edgePlacementInset: CGFloat = 48
    static let headerShadowOpacity: Double = 0.25
    static let headerShadowRadius: CGFloat = 1.5
    static let headerShadowY: CGFloat = 1
}

/// Пресеты размеров модального контейнера `DSModalFrame`.
package enum DSModalSize: Sendable, Equatable {
    case adaptive
    case small
    case medium
    case large

    var fixedSize: CGSize? {
        switch self {
        case .adaptive: nil
        case .small: ModalFrameTokens.smallSize
        case .medium: ModalFrameTokens.mediumSize
        case .large: ModalFrameTokens.largeSize
        }
    }
}

/// Привязка модального контейнера по вертикали в окне.
package enum DSModalPlacement: Sendable, Equatable {
    case top
    case center
    case bottom
}

/// Конфигурация поведения, размера и позиционирования модального контейнера `DSModalFrame`.
package struct DSModalConfiguration: Sendable {
    package var size: DSModalSize
    package var placement: DSModalPlacement
    package var cornerRadius: CGFloat

    package init(
        size: DSModalSize = .adaptive,
        placement: DSModalPlacement = .center,
        cornerRadius: CGFloat = ModalFrameTokens.cornerRadius
    ) {
        self.size = size
        self.placement = placement
        self.cornerRadius = cornerRadius
    }
}

/// Унифицированный конфигурируемый модальный контейнер (v2) с Liquid Glass подложкой.
package struct DSModalFrame<Content: View>: View {
    @Environment(\.theme) private var theme
    @State private var isCloseHovered = false

    private let title: String?
    private let systemImage: String?
    private let configuration: DSModalConfiguration
    private let onClose: (() -> Void)?
    private let content: () -> Content

    package init(
        title: String? = nil,
        systemImage: String? = nil,
        configuration: DSModalConfiguration = DSModalConfiguration(),
        onClose: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.configuration = configuration
        self.onClose = onClose
        self.content = content
    }

    package var body: some View {
        VStack(spacing: 0) {
            if configuration.placement == .bottom {
                Spacer(minLength: 0)
            }

            modalCard

            if configuration.placement == .top {
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, configuration.placement == .center ? 0 : ModalFrameTokens.edgePlacementInset)
    }

    private var modalCard: some View {
        GlassEffectContainer(spacing: ModalFrameTokens.glassContainerSpacing) {
            VStack(alignment: .trailing, spacing: ModalFrameTokens.closeBarPadding) {
                if title != nil || systemImage != nil || onClose != nil {
                    headerBar
                }

                innerContentBlock
                    .padding(.horizontal, ModalFrameTokens.contentPadding)
                    .padding(.bottom, ModalFrameTokens.contentPadding)
                    .padding(
                        .top,
                        (title == nil && systemImage == nil && onClose == nil) ? ModalFrameTokens.contentPadding : 0
                    )
            }
            .glassEffect(
                .clear.tint(theme.surfaceContent.opacity(ModalFrameTokens.glassTintOpacity)),
                in: RoundedRectangle(cornerRadius: configuration.cornerRadius, style: .continuous)
            )
        }
        .fixedSize()
    }

    private var headerBar: some View {
        ZStack {
            if title != nil || systemImage != nil {
                HStack(alignment: .center, spacing: DSSpacing.xs) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: ModalFrameTokens.headerIconSize, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                    }
                    if let title {
                        Text(title)
                            .font(.system(size: ModalFrameTokens.headerTitleSize, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                    }
                }
                .shadow(
                    color: Color(red: 0, green: 0, blue: 0).opacity(ModalFrameTokens.headerShadowOpacity),
                    radius: ModalFrameTokens.headerShadowRadius,
                    x: 0,
                    y: ModalFrameTokens.headerShadowY
                )
                .padding(.horizontal, DSSpacing.md)
                .padding(.vertical, DSSpacing.xxs)
                .background(.thinMaterial, in: Capsule())
            }

            if let onClose {
                HStack {
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        Image(systemName: AppSymbols.close)
                            .font(.system(size: ModalFrameTokens.closeButtonSize, weight: .semibold))
                            .foregroundStyle(isCloseHovered ? theme.textPrimary : theme.textSecondary)
                            .frame(
                                width: ModalFrameTokens.closeButtonSize,
                                height: ModalFrameTokens.closeButtonSize
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { isCloseHovered = $0 }
                    .pointerStyle(.link)
                }
            }
        }
        .padding(.top, ModalFrameTokens.closeBarPadding)
        .padding(.horizontal, ModalFrameTokens.closeBarPadding)
    }

    @ViewBuilder
    private var innerContentBlock: some View {
        let padding2 = ModalFrameTokens.contentPadding * 2
        Group {
            if let fixed = configuration.size.fixedSize {
                ScrollView {
                    content()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(ModalFrameTokens.innerPadding)
                .frame(width: fixed.width - padding2, height: fixed.height - padding2)
            } else {
                VStack {
                    content()
                }
                .padding(ModalFrameTokens.innerPadding)
                .frame(
                    minWidth: ModalFrameTokens.adaptiveMinWidth - padding2,
                    minHeight: ModalFrameTokens.adaptiveMinHeight - padding2
                )
                .fixedSize(horizontal: true, vertical: true)
                .frame(
                    maxWidth: ModalFrameTokens.adaptiveMaxWidth - padding2,
                    maxHeight: ModalFrameTokens.adaptiveMaxHeight - padding2
                )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: ModalFrameTokens.innerCornerRadius, style: .continuous)
                .fill(
                    theme.surfaceContent.shadow(
                        .inner(
                            color: Color(red: 0, green: 0, blue: 0).opacity(ModalFrameTokens.innerShadowOpacity),
                            radius: ModalFrameTokens.innerShadowRadius,
                            x: 0,
                            y: ModalFrameTokens.innerShadowY
                        )
                    )
                )
                .colorEffect(
                    ShaderLibrary.bundle(.module).fineGrainNoise(
                        .float(ModalFrameTokens.grainIntensity)
                    )
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: ModalFrameTokens.innerCornerRadius, style: .continuous))
    }
}
