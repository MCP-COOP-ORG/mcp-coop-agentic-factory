// ABOUTME: DesignSystem/Patterns/TabbedCardContainer.swift
// ROLE: Универсальный составной паттерн карточки с трапециевидными папочными вкладками сверху или снизу и поддержкой Binding.
// BOUNDARIES: Полностью независим от WorkbenchShell и бизнес-сторов; запрещены статические свойства внутри generic-типов.
// CONTEXT: Ключевой карточный контейнер DesignSystem/Patterns для встраивания в слоты WorkbenchShell.

package import SwiftUI

/// Расположение ряда папочных вкладок относительно тела карточки `TabbedCardContainer`.
nonisolated package enum TabbedCardTabPlacement: Sendable, Equatable {
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing

    package var isBottom: Bool {
        self == .bottomLeading || self == .bottomTrailing
    }

    package var isLeading: Bool {
        self == .topLeading || self == .bottomLeading
    }
}

/// Токены геометрии и тени универсального паттерна `TabbedCardContainer`.
nonisolated package enum TabbedCardMetrics {
    package static let bodyPadding: CGFloat = 20
    package static let bodyCornerRadius: CGFloat = DSRadius.card
    package static let bodyTabEdgeCornerRadius: CGFloat = 1
    package static let tabTopCornerRadius: CGFloat = 8
    package static let borderWidth: CGFloat = DSStroke.strong
    package static let shadowRadius: CGFloat = 16
    package static let shadowOpacity: Double = 0.35
    package static let tabRowZIndex: Double = 1
    package static let activeTabZIndex: Double = 100
    package static let tabHeight: CGFloat = 30
    package static let tabFontSize: CGFloat = 13
    package static let tabIconSize: CGFloat = 13
    package static let tabSlantWidth: CGFloat = 14
    package static let tabHorizontalPadding: CGFloat = 20
    package static let tabVerticalPadding: CGFloat = 6
    package static let tabSpacing: CGFloat = -10
    package static let tabContentSpacing: CGFloat = 6
    package static let tabRowEdgeInset: CGFloat = 0
    package static let inactiveTabUnderlap: CGFloat = 6
}

/// Дескриптор вкладки для `TabbedCardContainer`.
package struct TabbedCardItem<ID: Hashable & Sendable>: Identifiable, Sendable {
    package let id: ID
    package let title: String
    package let systemImage: String
    package let accessibilityID: String

    package init(id: ID, title: String, systemImage: String, accessibilityID: String) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.accessibilityID = accessibilityID
    }
}

private struct TabItemBoundsPreferenceKey<ID: Hashable & Sendable>: PreferenceKey {
    static var defaultValue: [ID: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [ID: Anchor<CGRect>], nextValue: () -> [ID: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

/// Универсальный составной паттерн с папочными вкладками (сверху или снизу), управляемый как через внешний `Binding`, так и автономно.
package struct TabbedCardContainer<ID: Hashable & Sendable, Content: View>: View {
    @Environment(\.theme) private var theme
    @State private var internalSelectedTab: ID

    private let externalSelection: Binding<ID>?
    private let items: [TabbedCardItem<ID>]
    private let tabPlacement: TabbedCardTabPlacement
    private let content: (ID) -> Content

    private var activeSelection: ID {
        externalSelection?.wrappedValue ?? internalSelectedTab
    }

    /// Автономный инициализатор с внутренним `@State`-выбором начальной вкладки.
    package init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.items = items
        self.externalSelection = nil
        self._internalSelectedTab = State(initialValue: initialSelection)
        self.tabPlacement = tabPlacement
        self.content = content
    }

    /// Управляемый инициализатор с двусторонним `Binding<ID>` (для хоткеев и программной навигации между слотами).
    package init(
        items: [TabbedCardItem<ID>],
        selection: Binding<ID>,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        @ViewBuilder content: @escaping (ID) -> Content
    ) {
        self.items = items
        self.externalSelection = selection
        self._internalSelectedTab = State(initialValue: selection.wrappedValue)
        self.tabPlacement = tabPlacement
        self.content = content
    }

    package var body: some View {
        let currentTab = activeSelection

        VStack(spacing: .zero) {
            if !tabPlacement.isBottom { interactiveTabRow(currentTab: currentTab) }

            content(currentTab)
                .padding(TabbedCardMetrics.bodyPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if tabPlacement.isBottom { interactiveTabRow(currentTab: currentTab) }
        }
        .backgroundPreferenceValue(TabItemBoundsPreferenceKey<ID>.self) { tabAnchors in
            GeometryReader { proxy in
                ZStack {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if item.id != currentTab, let anchor = tabAnchors[item.id] {
                            let rect = proxy[anchor]
                            let inactiveZ = tabPlacement.isLeading
                                ? Double(items.count - index)
                                : Double(index + 1)
                            styledShape(
                                InactiveFolderTabShape(
                                    underlap: TabbedCardMetrics.inactiveTabUnderlap,
                                    isBottom: tabPlacement.isBottom
                                )
                            )
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .zIndex(inactiveZ)
                        }
                    }

                    styledShape(
                        UnifiedFolderCardShape(
                            activeTabRect: tabAnchors[currentTab].map { proxy[$0] } ?? .zero,
                            placement: tabPlacement
                        )
                    )
                    .zIndex(TabbedCardMetrics.activeTabZIndex)
                }
            }
            .allowsHitTesting(false)
        }
        .compositingGroup()
        .shadow(
            color: theme.cardShadowColor.opacity(TabbedCardMetrics.shadowOpacity),
            radius: TabbedCardMetrics.shadowRadius,
            x: .zero,
            y: .zero
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func selectTab(_ id: ID) {
        if let externalSelection {
            externalSelection.wrappedValue = id
        } else {
            internalSelectedTab = id
        }
    }

    private func styledShape(_ shape: some Shape) -> some View {
        shape
            .fill(theme.surfaceContent)
            .overlay(
                shape.stroke(
                    theme.borderStrong,
                    style: StrokeStyle(
                        lineWidth: TabbedCardMetrics.borderWidth,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            )
    }

    private func interactiveTabRow(currentTab: ID) -> some View {
        HStack(
            alignment: tabPlacement.isBottom ? .top : .bottom,
            spacing: TabbedCardMetrics.tabSpacing
        ) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let isActive = item.id == currentTab
                let inactiveZ = tabPlacement.isLeading ? Double(items.count - index) : Double(index + 1)
                FolderTabButton(
                    title: item.title,
                    systemImage: item.systemImage,
                    isActive: isActive,
                    isBottom: tabPlacement.isBottom,
                    accessibilityID: item.accessibilityID,
                    action: { selectTab(item.id) }
                )
                .anchorPreference(key: TabItemBoundsPreferenceKey<ID>.self, value: .bounds) {
                    [item.id: $0]
                }
                .zIndex(isActive ? TabbedCardMetrics.activeTabZIndex : inactiveZ)
            }
        }
        .frame(maxWidth: .infinity, alignment: tabPlacement.isLeading ? .leading : .trailing)
        .zIndex(TabbedCardMetrics.tabRowZIndex)
    }
}

private struct FolderTabLabelView: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: TabbedCardMetrics.tabContentSpacing) {
            Image(systemName: systemImage)
                .font(.system(size: TabbedCardMetrics.tabIconSize, weight: .medium))
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: TabbedCardMetrics.tabFontSize, weight: .medium))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, TabbedCardMetrics.tabHorizontalPadding)
        .frame(height: TabbedCardMetrics.tabHeight)
    }
}

private struct FolderTabButton: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let title: String
    let systemImage: String
    let isActive: Bool
    let isBottom: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            FolderTabLabelView(title: title, systemImage: systemImage)
                .foregroundStyle(isActive || isHovered ? theme.textPrimary : theme.textSecondary)
                .contentShape(InactiveFolderTabShape(underlap: .zero, isBottom: isBottom))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { isHovered = $0 }
        .accessibilityIdentifier(accessibilityID)
    }
}

private struct InactiveFolderTabShape: Shape {
    private nonisolated enum GeometryTokens {
        static let halfDivisor: CGFloat = 2
        static let maxSlantWidthRatio: CGFloat = 0.28
        static let flipScaleY: CGFloat = -1
        static let unitScaleX: CGFloat = 1
    }

    let underlap: CGFloat
    let isBottom: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        let inset = TabbedCardMetrics.borderWidth / GeometryTokens.halfDivisor
        let slant = min(TabbedCardMetrics.tabSlantWidth, rect.width * GeometryTokens.maxSlantWidthRatio)
        let radius = min(
            TabbedCardMetrics.tabTopCornerRadius,
            (rect.width - TabbedCardMetrics.borderWidth - slant * GeometryTokens.halfDivisor) / GeometryTokens.halfDivisor,
            rect.height - inset
        )
        let seamY = rect.maxY + inset
        let underlapY = seamY + underlap
        let topY = rect.minY + inset

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset, y: underlapY))
        path.addLine(to: CGPoint(x: rect.minX + inset, y: seamY))
        path.addArc(
            tangent1End: CGPoint(x: rect.minX + inset + slant, y: topY),
            tangent2End: CGPoint(x: rect.midX, y: topY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.maxX - inset - slant, y: topY),
            tangent2End: CGPoint(x: rect.maxX - inset, y: seamY),
            radius: radius
        )
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: seamY))
        path.addLine(to: CGPoint(x: rect.maxX - inset, y: underlapY))
        path.closeSubpath()

        guard isBottom else { return path }
        let flip = CGAffineTransform(translationX: .zero, y: rect.minY + rect.maxY)
            .scaledBy(x: GeometryTokens.unitScaleX, y: GeometryTokens.flipScaleY)
        return path.applying(flip)
    }
}

private struct UnifiedFolderCardShape: Shape {
    private nonisolated enum GeometryTokens {
        static let halfDivisor: CGFloat = 2
        static let maxSlantWidthRatio: CGFloat = 0.28
        static let edgeSnapTolerance: CGFloat = 2
        static let flipScaleY: CGFloat = -1
        static let unitScaleX: CGFloat = 1
    }

    let activeTabRect: CGRect
    let placement: TabbedCardTabPlacement

    nonisolated func path(in rect: CGRect) -> Path {
        let inset = TabbedCardMetrics.borderWidth / GeometryTokens.halfDivisor
        let bodyLeft = rect.minX + inset
        let bodyRight = rect.maxX - inset
        let bodyTop = rect.minY + TabbedCardMetrics.tabHeight + inset
        let bodyBottom = rect.maxY - inset
        let bodyRadius = TabbedCardMetrics.bodyCornerRadius
        let edgeRadius = TabbedCardMetrics.bodyTabEdgeCornerRadius

        let topLeftRadius = placement.isLeading ? edgeRadius : bodyRadius
        let topRightRadius = placement.isLeading ? bodyRadius : edgeRadius

        let hasActiveTab = activeTabRect.width > TabbedCardMetrics.borderWidth
        let slant = hasActiveTab
            ? min(TabbedCardMetrics.tabSlantWidth, activeTabRect.width * GeometryTokens.maxSlantWidthRatio)
            : .zero
        let tRadius = hasActiveTab
            ? min(
                TabbedCardMetrics.tabTopCornerRadius,
                (activeTabRect.width - TabbedCardMetrics.borderWidth - slant * GeometryTokens.halfDivisor) / GeometryTokens.halfDivisor,
                TabbedCardMetrics.tabHeight - inset
            )
            : .zero

        let rawTabLeft = max(bodyLeft, activeTabRect.minX + inset)
        let rawTabRight = min(bodyRight, activeTabRect.maxX - inset)
        let tabLeft = abs(rawTabLeft - bodyLeft) <= GeometryTokens.edgeSnapTolerance ? bodyLeft : rawTabLeft
        let tabRight = abs(rawTabRight - bodyRight) <= GeometryTokens.edgeSnapTolerance ? bodyRight : rawTabRight
        let tabTopY = rect.minY + inset

        var path = Path()
        path.move(to: CGPoint(x: bodyLeft, y: (bodyTop + bodyBottom) / GeometryTokens.halfDivisor))

        if hasActiveTab && tabLeft <= bodyLeft {
            path.addLine(to: CGPoint(x: bodyLeft, y: bodyTop))
        } else {
            path.addArc(
                tangent1End: CGPoint(x: bodyLeft, y: bodyTop),
                tangent2End: CGPoint(x: hasActiveTab ? tabLeft : bodyRight, y: bodyTop),
                radius: topLeftRadius
            )
            if hasActiveTab {
                path.addLine(to: CGPoint(x: tabLeft, y: bodyTop))
            }
        }

        if hasActiveTab {
            path.addArc(
                tangent1End: CGPoint(x: tabLeft + slant, y: tabTopY),
                tangent2End: CGPoint(x: (tabLeft + tabRight) / GeometryTokens.halfDivisor, y: tabTopY),
                radius: tRadius
            )
            path.addArc(
                tangent1End: CGPoint(x: tabRight - slant, y: tabTopY),
                tangent2End: CGPoint(x: tabRight, y: bodyTop),
                radius: tRadius
            )
            path.addLine(to: CGPoint(x: tabRight, y: bodyTop))
        }

        if hasActiveTab && tabRight >= bodyRight {
            path.addLine(to: CGPoint(x: bodyRight, y: bodyBottom - bodyRadius))
        } else {
            path.addArc(
                tangent1End: CGPoint(x: bodyRight, y: bodyTop),
                tangent2End: CGPoint(x: bodyRight, y: bodyBottom),
                radius: topRightRadius
            )
        }

        path.addArc(
            tangent1End: CGPoint(x: bodyRight, y: bodyBottom),
            tangent2End: CGPoint(x: bodyLeft, y: bodyBottom),
            radius: bodyRadius
        )
        path.addArc(
            tangent1End: CGPoint(x: bodyLeft, y: bodyBottom),
            tangent2End: CGPoint(x: bodyLeft, y: bodyTop),
            radius: bodyRadius
        )
        path.closeSubpath()

        guard placement.isBottom else { return path }
        let flip = CGAffineTransform(translationX: .zero, y: rect.minY + rect.maxY)
            .scaledBy(x: GeometryTokens.unitScaleX, y: GeometryTokens.flipScaleY)
        return path.applying(flip)
    }
}
