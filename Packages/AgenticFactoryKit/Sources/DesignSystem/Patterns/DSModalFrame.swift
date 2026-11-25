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
    static let extraLargeWidth: CGFloat = 1160
    static let extraLargeHeight: CGFloat = 740
    static let smallSize = CGSize(width: smallWidth, height: smallHeight)
    static let mediumSize = CGSize(width: mediumWidth, height: mediumHeight)
    static let largeSize = CGSize(width: largeWidth, height: largeHeight)
    static let extraLargeSize = CGSize(width: extraLargeWidth, height: extraLargeHeight)
    static let contentPadding: CGFloat = DSSpacing.xxl
    static let innerPadding: CGFloat = 5
    static let headerIconSize: CGFloat = 14
    static let headerTitleSize: CGFloat = 16
    static let closeBarPadding: CGFloat = 10
    static let closeButtonReserve: CGFloat = DSControlMetrics.buttonSizeL + DSSpacing.sm
    static let edgePlacementInset: CGFloat = 48
}

/// Пресеты размеров модального контейнера `DSModalFrame`.
package enum DSModalSize: Sendable, Equatable {
    case adaptive
    case small
    case medium
    case large
    case extraLarge

    var fixedSize: CGSize? {
        switch self {
        case .adaptive: nil
        case .small: ModalFrameTokens.smallSize
        case .medium: ModalFrameTokens.mediumSize
        case .large: ModalFrameTokens.largeSize
        case .extraLarge: ModalFrameTokens.extraLargeSize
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
    package var scrollsContent: Bool
    package var closeButtonTone: DSTone

    package init(
        size: DSModalSize = .adaptive,
        placement: DSModalPlacement = .center,
        cornerRadius: CGFloat = ModalFrameTokens.cornerRadius,
        scrollsContent: Bool = true,
        closeButtonTone: DSTone = .neutral
    ) {
        self.size = size
        self.placement = placement
        self.cornerRadius = cornerRadius
        self.scrollsContent = scrollsContent
        self.closeButtonTone = closeButtonTone
    }
}

/// Унифицированный конфигурируемый модальный контейнер (v2) с Liquid Glass подложкой.
package struct DSModalFrame<Content: View>: View {
    @Environment(\.theme) private var theme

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
        let hasHeader = title != nil || systemImage != nil || onClose != nil
        return ModalCardLayout(spacing: ModalFrameTokens.closeBarPadding) {
            if hasHeader {
                headerBar
            }

            innerContentBlock
                .padding(.horizontal, ModalFrameTokens.contentPadding)
                .padding(.bottom, ModalFrameTokens.contentPadding)
                .padding(.top, hasHeader ? 0 : ModalFrameTokens.contentPadding)
        }
        .dsLiquidGlassSurface(
            in: RoundedRectangle(cornerRadius: configuration.cornerRadius, style: .continuous)
        )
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
                            .truncationMode(.tail)
                    }
                }
                .padding(.horizontal, onClose != nil ? ModalFrameTokens.closeButtonReserve : 0)
            }

            if let onClose {
                HStack {
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        DSButtonLabel(leadingSymbol: AppSymbols.close)
                    }
                    .buttonStyle(.ds(.bare(tone: configuration.closeButtonTone, size: .l)))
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
                Group {
                    if configuration.scrollsContent {
                        ScrollView {
                            content()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        content()
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .clipped()
                    }
                }
                .padding(ModalFrameTokens.innerPadding)
                .frame(maxWidth: fixed.width - padding2, maxHeight: fixed.height - padding2)
            } else {
                AdaptiveModalContentLayout(
                    minWidth: ModalFrameTokens.adaptiveMinWidth - padding2,
                    maxWidth: ModalFrameTokens.adaptiveMaxWidth - padding2,
                    minHeight: ModalFrameTokens.adaptiveMinHeight - padding2,
                    maxHeight: ModalFrameTokens.adaptiveMaxHeight - padding2
                ) {
                    adaptiveContent
                }
            }
        }
        .dsRecessedSurface()
    }

    @ViewBuilder
    private var adaptiveContent: some View {
        if configuration.scrollsContent {
            ViewThatFits(in: .vertical) {
                adaptiveContentStack
                    .fixedSize(horizontal: false, vertical: true)

                ScrollView(.vertical) {
                    adaptiveContentStack
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        } else {
            adaptiveContentStack
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var adaptiveContentStack: some View {
        VStack {
            content()
        }
        .padding(ModalFrameTokens.innerPadding)
    }
}

/// Двухфазный Layout для карточки модального окна: сначала измеряет контент, затем подгоняет шапку точно под его
/// ширину.
private nonisolated struct ModalCardLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) -> CGSize {
        guard let contentView = subviews.last else { return .zero }
        let hasHeader = subviews.count > 1

        let preliminaryHeaderHeight: CGFloat = if hasHeader {
            subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height + spacing
        } else {
            0
        }

        let contentHeightProposal = proposal.height.map { max(0, $0 - preliminaryHeaderHeight) }
        let contentSize = contentView.sizeThatFits(
            ProposedViewSize(width: proposal.width, height: contentHeightProposal)
        )

        guard hasHeader else { return contentSize }

        let headerSize = subviews[0].sizeThatFits(
            ProposedViewSize(width: contentSize.width, height: nil)
        )
        return CGSize(
            width: contentSize.width,
            height: headerSize.height + spacing + contentSize.height
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) {
        guard let contentView = subviews.last else { return }
        let hasHeader = subviews.count > 1
        var currentY = bounds.minY

        if hasHeader {
            let headerView = subviews[0]
            let headerSize = headerView.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            headerView.place(
                at: CGPoint(x: bounds.minX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: bounds.width, height: headerSize.height)
            )
            currentY += headerSize.height + spacing
        }

        let remainingHeight = max(0, bounds.maxY - currentY)
        contentView.place(
            at: CGPoint(x: bounds.minX, y: currentY),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: remainingHeight)
        )
    }
}

/// Двухфазный Layout адаптивного контента: сначала вычисляет ширину, затем перемеряет точную высоту с учётом переносов
/// строк.
private nonisolated struct AdaptiveModalContentLayout: Layout {
    let minWidth: CGFloat
    let maxWidth: CGFloat
    let minHeight: CGFloat
    let maxHeight: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) -> CGSize {
        guard let subview = subviews.first else {
            return CGSize(width: minWidth, height: minHeight)
        }
        let upperWidth = min(maxWidth, proposal.width ?? maxWidth)
        let upperHeight = min(maxHeight, proposal.height ?? maxHeight)

        let idealSize = subview.sizeThatFits(ProposedViewSize(width: nil, height: upperHeight))
        let resolvedWidth = min(max(idealSize.width, minWidth), upperWidth)

        let finalSize = subview.sizeThatFits(ProposedViewSize(width: resolvedWidth, height: upperHeight))
        let resolvedHeight = min(max(finalSize.height, minHeight), upperHeight)

        return CGSize(width: resolvedWidth, height: resolvedHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout ()
    ) {
        guard let subview = subviews.first else { return }
        subview.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY),
            anchor: .center,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}
