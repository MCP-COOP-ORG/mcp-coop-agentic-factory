// ABOUTME: DesignSystem/Components/TabbedCardContainer.swift
// ROLE: Универсальный переиспользуемый контейнер с папочными вкладками сверху и карточкой контента.
// BOUNDARIES: Полностью независим от WorkbenchShell и WorkbenchLayoutState; запрещены статические свойства внутри generic-типов.
// CONTEXT: Общий UI-компонент DesignSystem для любых вкладочных карточек в приложении.

package import SwiftUI

/// Токены геометрии и тени универсального контейнера `TabbedCardContainer`.
package enum TabbedCardMetrics {
    package static let bodyPadding: CGFloat = 20
    package static let bodyCornerRadius: CGFloat = 12
    package static let tabTopCornerRadius: CGFloat = 8
    package static let borderWidth: CGFloat = 2
    package static let shadowRadius: CGFloat = 16
    package static let shadowOpacity: Double = 0.35
    package static let tabRowZIndex: Double = 1
    package static let tabHeight: CGFloat = 30
    package static let tabFontSize: CGFloat = 13
    package static let tabIconSize: CGFloat = 13
    package static let bridgeHeightMultiplier: CGFloat = 2
    package static let tabHorizontalPadding: CGFloat = 12
    package static let tabVerticalPadding: CGFloat = 6
    package static let tabSpacing: CGFloat = 4
    package static let tabContentSpacing: CGFloat = 6
}

/// Дескриптор вкладки для `TabbedCardContainer`.
package struct TabbedCardItem<ID: Hashable & Sendable>: Identifiable, Sendable {
    package let id: ID
    package let title: String
    package let systemImage: String
    package let accessibilityID: String

    package init(
        id: ID,
        title: String,
        systemImage: String,
        accessibilityID: String
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.accessibilityID = accessibilityID
    }
}

/// Универсальный контейнер с отцентрованными папочными вкладками сверху и карточкой контента во всю область.
package struct TabbedCardContainer<ID: Hashable & Sendable, Content: View>: View {
    @Environment(\.theme) private var theme
    @State private var selectedTab: ID

    private let items: [TabbedCardItem<ID>]
    private let content: (ID) -> Content

    package init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.items = items
        self._selectedTab = State(initialValue: initialSelection)
        self.content = content
    }

    package var body: some View {
        VStack(spacing: .zero) {
            HStack(alignment: .bottom, spacing: TabbedCardMetrics.tabSpacing) {
                ForEach(items) { item in
                    FolderTabButton(
                        title: item.title,
                        systemImage: item.systemImage,
                        isActive: item.id == selectedTab,
                        accessibilityID: item.accessibilityID,
                        action: { selectedTab = item.id }
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .zIndex(TabbedCardMetrics.tabRowZIndex)

            content(selectedTab)
                .padding(TabbedCardMetrics.bodyPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    theme.surfaceContent,
                    in: RoundedRectangle(
                        cornerRadius: TabbedCardMetrics.bodyCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TabbedCardMetrics.bodyCornerRadius,
                        style: .continuous
                    )
                    .strokeBorder(
                        theme.textPrimary,
                        lineWidth: TabbedCardMetrics.borderWidth
                    )
                )
        }
        .compositingGroup()
        .shadow(
            color: Color.black.opacity(TabbedCardMetrics.shadowOpacity),
            radius: TabbedCardMetrics.shadowRadius,
            x: .zero,
            y: .zero
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FolderTabButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let title: String
    let systemImage: String
    let isActive: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: TabbedCardMetrics.tabContentSpacing) {
                Image(systemName: systemImage)
                    .font(.system(size: TabbedCardMetrics.tabIconSize, weight: .medium))

                Text(title)
                    .font(.system(size: TabbedCardMetrics.tabFontSize, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive || isHovered ? .primary : .secondary)
            .padding(.horizontal, TabbedCardMetrics.tabHorizontalPadding)
            .frame(height: TabbedCardMetrics.tabHeight)
            .background(
                theme.surfaceContent,
                in: UnevenRoundedRectangle(
                    topLeadingRadius: TabbedCardMetrics.tabTopCornerRadius,
                    bottomLeadingRadius: .zero,
                    bottomTrailingRadius: .zero,
                    topTrailingRadius: TabbedCardMetrics.tabTopCornerRadius,
                    style: .continuous
                )
            )
            .overlay(alignment: .bottom) {
                if isActive {
                    Rectangle()
                        .fill(theme.surfaceContent)
                        .frame(height: TabbedCardMetrics.borderWidth * TabbedCardMetrics.bridgeHeightMultiplier)
                        .padding(.horizontal, TabbedCardMetrics.borderWidth)
                        .offset(y: TabbedCardMetrics.borderWidth)
                }
            }
            .overlay(
                FolderTabOpenBorderShape(
                    cornerRadius: TabbedCardMetrics.tabTopCornerRadius,
                    lineWidth: TabbedCardMetrics.borderWidth,
                    extraBottomExtension: isActive ? TabbedCardMetrics.borderWidth : .zero
                )
                .stroke(
                    theme.textPrimary,
                    lineWidth: TabbedCardMetrics.borderWidth
                )
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { isHovered = $0 }
        .accessibilityIdentifier(accessibilityID)
    }
}

private struct FolderTabOpenBorderShape: Shape {
    private nonisolated enum AngleTokens {
        static let leftStart: Double = 180
        static let topMid: Double = 270
        static let rightEnd: Double = 0
        static let halfDivisor: CGFloat = 2
    }

    let cornerRadius: CGFloat
    let lineWidth: CGFloat
    let extraBottomExtension: CGFloat

    nonisolated func path(in rect: CGRect) -> Path {
        let inset = lineWidth / AngleTokens.halfDivisor
        let radius = min(
            cornerRadius,
            (rect.width - lineWidth) / AngleTokens.halfDivisor,
            rect.height - inset
        )
        let bottomY = rect.maxY + extraBottomExtension

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset, y: bottomY))
        path.addLine(to: CGPoint(x: rect.minX + inset, y: rect.minY + inset + radius))
        path.addArc(
            center: CGPoint(x: rect.minX + inset + radius, y: rect.minY + inset + radius),
            radius: radius,
            startAngle: .degrees(AngleTokens.leftStart),
            endAngle: .degrees(AngleTokens.topMid),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX - inset - radius, y: rect.minY + inset))
        path.addArc(
            center: CGPoint(x: rect.maxX - inset - radius, y: rect.minY + inset + radius),
            radius: radius,
            startAngle: .degrees(AngleTokens.topMid),
            endAngle: .degrees(AngleTokens.rightEnd),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: bottomY))
        return path
    }
}
