// ABOUTME: DesignSystem/Patterns/TabbedCardContainer.swift
// ROLE: Универсальный составной паттерн карточки с трапециевидными вкладками, внутренней рамкой и слотами контролов.
// BOUNDARIES: Полностью независим от WorkbenchShell и бизнес-сторов; запрещены статические свойства внутри generic-типов.
// CONTEXT: Ключевой карточный контейнер DesignSystem/Patterns для встраивания в слоты WorkbenchShell.

package import SwiftUI

/// Расположение ряда папочных вкладок относительно тела карточки `TabbedCardContainer`.
package nonisolated enum TabbedCardTabPlacement: Sendable, Equatable {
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
package nonisolated enum TabbedCardMetrics {
    package static let bodyPadding: CGFloat = 10
    package static let accessoryBarPadding: CGFloat = 5
    package static let innerContentPadding: CGFloat = 5.5
    package static let innerBorderWidth: CGFloat = 0.5
    package static let innerBorderOpacity: Double = 0.8
    package static let innerCornerRadius: CGFloat = 6
    package static let innerShadowRadius: CGFloat = 2
    package static let innerShadowOpacity: Double = 0.14
    package static let innerShadowOffsetY: CGFloat = 1
    package static let bodyCornerRadius: CGFloat = 10
    package static let bodyTabEdgeCornerRadius: CGFloat = 1
    package static let tabTopCornerRadius: CGFloat = 8
    package static let borderWidth: CGFloat = DSStroke.strong
    package static let shadowRadius: CGFloat = 10
    package static let shadowOpacity: Double = 0.22
    package static let shadowOffsetY: CGFloat = 4
    package static let tabRowZIndex: Double = 1
    package static let activeTabZIndex: Double = 100
    package static let tabHeight: CGFloat = 30
    package static let tabFontSize: CGFloat = 13
    package static let tabIconSize: CGFloat = 13
    package static let tabSlantWidth: CGFloat = 6
    package static let tabHorizontalPadding: CGFloat = 20
    // periphery:ignore
    package static let tabVerticalPadding: CGFloat = 6
    package static let tabSpacing: CGFloat = -10
    package static let tabContentSpacing: CGFloat = 6
    // periphery:ignore
    package static let tabRowEdgeInset: CGFloat = 0
    package static let inactiveTabUnderlap: CGFloat = 6
    // periphery:ignore
    package static let opaqueAlpha: Double = 1.0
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

private struct TabbedCardBoundsValue<ID: Hashable & Sendable> {
    var tabAnchors: [ID: Anchor<CGRect>] = [:]
    var innerFrameAnchor: Anchor<CGRect>?
}

private struct TabbedCardBoundsPreferenceKey<ID: Hashable & Sendable>: PreferenceKey {
    static var defaultValue: TabbedCardBoundsValue<ID> {
        TabbedCardBoundsValue()
    }

    static func reduce(value: inout TabbedCardBoundsValue<ID>, nextValue: () -> TabbedCardBoundsValue<ID>) {
        let next = nextValue()
        value.tabAnchors.merge(next.tabAnchors, uniquingKeysWith: { _, latest in latest })
        if let inner = next.innerFrameAnchor {
            value.innerFrameAnchor = inner
        }
    }
}

/// Универсальный составной паттерн с папочными вкладками (сверху или снизу), управляемый как через внешний `Binding`,
/// так и автономно.
package struct TabbedCardContainer<
    ID: Hashable & Sendable,
    Content: View,
    TopBar: View,
    BottomBar: View,
    LeadingGutter: View
>: View {
    @Environment(\.theme) private var theme
    @State private var internalSelectedTab: ID

    private let externalSelection: Binding<ID>?
    private let items: [TabbedCardItem<ID>]
    private let tabPlacement: TabbedCardTabPlacement
    private let surfaceConfig: TabbedCardSurfaceConfig
    private let barVisibility: TabbedCardBarVisibility<ID>
    private let innerHorizontalPadding: CGFloat
    private let innerVerticalPadding: CGFloat
    private let topBar: (ID) -> TopBar
    private let bottomBar: (ID) -> BottomBar
    private let leadingGutter: (ID) -> LeadingGutter
    private let content: (ID) -> Content

    private var activeSelection: ID {
        externalSelection?.wrappedValue ?? internalSelectedTab
    }

    private init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID,
        externalSelection: Binding<ID>?,
        tabPlacement: TabbedCardTabPlacement,
        surfaceConfig: TabbedCardSurfaceConfig,
        barVisibility: TabbedCardBarVisibility<ID>,
        innerHorizontalPadding: CGFloat,
        innerVerticalPadding: CGFloat,
        topBar: @escaping (ID) -> TopBar,
        bottomBar: @escaping (ID) -> BottomBar,
        leadingGutter: @escaping (ID) -> LeadingGutter,
        content: @escaping (ID) -> Content
    ) {
        self.items = items
        self.externalSelection = externalSelection
        self._internalSelectedTab = State(initialValue: initialSelection)
        self.tabPlacement = tabPlacement
        self.surfaceConfig = surfaceConfig
        self.barVisibility = barVisibility
        self.innerHorizontalPadding = innerHorizontalPadding
        self.innerVerticalPadding = innerVerticalPadding
        self.topBar = topBar
        self.bottomBar = bottomBar
        self.leadingGutter = leadingGutter
        self.content = content
    }

    /// Автономный инициализатор без левого гаттера (обратная совместимость).
    package init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        surfaceConfig: TabbedCardSurfaceConfig = .sepia,
        barVisibility: TabbedCardBarVisibility<ID> = .automatic,
        innerHorizontalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        innerVerticalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        @ViewBuilder topBar: @escaping (ID) -> TopBar,
        @ViewBuilder bottomBar: @escaping (ID) -> BottomBar,
        @ViewBuilder content: @escaping (ID) -> Content
    ) where LeadingGutter == EmptyView {
        self.init(
            items: items,
            initialSelection: initialSelection,
            externalSelection: nil,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: barVisibility,
            innerHorizontalPadding: innerHorizontalPadding,
            innerVerticalPadding: innerVerticalPadding,
            topBar: topBar,
            bottomBar: bottomBar,
            leadingGutter: { _ in EmptyView() },
            content: content
        )
    }

    /// Управляемый инициализатор без левого гаттера (обратная совместимость).
    package init(
        items: [TabbedCardItem<ID>],
        selection: Binding<ID>,
        tabPlacement: TabbedCardTabPlacement = .topLeading,
        surfaceConfig: TabbedCardSurfaceConfig = .sepia,
        barVisibility: TabbedCardBarVisibility<ID> = .automatic,
        innerHorizontalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        innerVerticalPadding: CGFloat = TabbedCardMetrics.innerContentPadding,
        @ViewBuilder topBar: @escaping (ID) -> TopBar,
        @ViewBuilder bottomBar: @escaping (ID) -> BottomBar,
        @ViewBuilder content: @escaping (ID) -> Content
    ) where LeadingGutter == EmptyView {
        self.init(
            items: items,
            initialSelection: selection.wrappedValue,
            externalSelection: selection,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: barVisibility,
            innerHorizontalPadding: innerHorizontalPadding,
            innerVerticalPadding: innerVerticalPadding,
            topBar: topBar,
            bottomBar: bottomBar,
            leadingGutter: { _ in EmptyView() },
            content: content
        )
    }

    /// Подключает кастомный слот в левый гаттер карточки между внешним бордером и внутренней рамкой.
    package func leadingGutter<G: View>(
        @ViewBuilder _ gutter: @escaping (ID) -> G
    ) -> TabbedCardContainer<ID, Content, TopBar, BottomBar, G> {
        TabbedCardContainer<ID, Content, TopBar, BottomBar, G>(
            items: items,
            initialSelection: internalSelectedTab,
            externalSelection: externalSelection,
            tabPlacement: tabPlacement,
            surfaceConfig: surfaceConfig,
            barVisibility: barVisibility,
            innerHorizontalPadding: innerHorizontalPadding,
            innerVerticalPadding: innerVerticalPadding,
            topBar: topBar,
            bottomBar: bottomBar,
            leadingGutter: gutter,
            content: content
        )
    }

    package var body: some View {
        let currentTab = activeSelection
        let showsTopBar = barVisibility.showsTop(currentTab, TopBar.self != EmptyView.self)
        let showsBottomBar = barVisibility.showsBottom(currentTab, BottomBar.self != EmptyView.self)

        VStack(spacing: .zero) {
            if !tabPlacement.isBottom {
                interactiveTabRow(currentTab: currentTab)
            }

            VStack(spacing: TabbedCardMetrics.accessoryBarPadding) {
                if showsTopBar {
                    topBar(currentTab)
                }

                innerContentSurface(currentTab: currentTab)

                if showsBottomBar {
                    bottomBar(currentTab)
                }
            }
            .padding(.horizontal, TabbedCardMetrics.bodyPadding)
            .padding(
                .top,
                showsTopBar ? TabbedCardMetrics.accessoryBarPadding : TabbedCardMetrics.bodyPadding
            )
            .padding(
                .bottom,
                showsBottomBar ? TabbedCardMetrics.accessoryBarPadding : TabbedCardMetrics.bodyPadding
            )

            if tabPlacement.isBottom {
                interactiveTabRow(currentTab: currentTab)
            }
        }
        .backgroundPreferenceValue(TabbedCardBoundsPreferenceKey<ID>.self) { bounds in
            GeometryReader { proxy in
                let innerCutoutRect = surfaceConfig.hasRadialFade
                    ? bounds.innerFrameAnchor.map { proxy[$0] }
                    : nil
                ZStack {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if item.id != currentTab, let anchor = bounds.tabAnchors[item.id] {
                            let rect = proxy[anchor]
                            let inactiveZ = tabPlacement.isLeading
                                ? Double(items.count - index)
                                : Double(index + 1)
                            InactiveTabStyledShape(
                                shape: InactiveFolderTabShape(
                                    underlap: TabbedCardMetrics.inactiveTabUnderlap,
                                    isBottom: tabPlacement.isBottom
                                ),
                                borderWidth: TabbedCardMetrics.borderWidth
                            )
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .zIndex(inactiveZ)
                        }
                    }

                    styledShape(
                        UnifiedFolderCardShape(
                            activeTabRect: bounds.tabAnchors[currentTab].map { proxy[$0] } ?? .zero,
                            placement: tabPlacement
                        ),
                        innerCutoutRect: innerCutoutRect
                    )
                    .zIndex(TabbedCardMetrics.activeTabZIndex)
                }
            }
            .allowsHitTesting(false)
        }
        .overlayPreferenceValue(TabbedCardBoundsPreferenceKey<ID>.self) { bounds in
            if LeadingGutter.self != EmptyView.self {
                GeometryReader { proxy in
                    if let anchor = bounds.innerFrameAnchor {
                        let innerRect = proxy[anchor]
                        leadingGutter(currentTab)
                            .frame(width: TabbedCardMetrics.bodyPadding, height: innerRect.height)
                            .position(
                                x: TabbedCardMetrics.bodyPadding / 2,
                                y: innerRect.midY
                            )
                    }
                }
            }
        }
        .compositingGroup()
        .shadow(
            color: theme.cardShadowColor.opacity(TabbedCardMetrics.shadowOpacity),
            radius: TabbedCardMetrics.shadowRadius,
            x: .zero,
            y: TabbedCardMetrics.shadowOffsetY
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func innerContentSurface(currentTab: ID) -> some View {
        content(currentTab)
            .padding(.horizontal, innerHorizontalPadding)
            .padding(.vertical, innerVerticalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                TabbedCardInnerSurface(
                    config: surfaceConfig,
                    cornerRadius: TabbedCardMetrics.innerCornerRadius,
                    innerShadowRadius: TabbedCardMetrics.innerShadowRadius,
                    innerShadowOpacity: TabbedCardMetrics.innerShadowOpacity,
                    innerShadowOffsetY: TabbedCardMetrics.innerShadowOffsetY
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: TabbedCardMetrics.innerCornerRadius, style: .continuous)
                    .strokeBorder(
                        theme.borderStrong.opacity(TabbedCardMetrics.innerBorderOpacity),
                        lineWidth: TabbedCardMetrics.innerBorderWidth
                    )
            )
            .anchorPreference(key: TabbedCardBoundsPreferenceKey<ID>.self, value: .bounds) {
                TabbedCardBoundsValue(innerFrameAnchor: $0)
            }
    }

    private func selectTab(_ id: ID) {
        if let externalSelection {
            externalSelection.wrappedValue = id
        } else {
            internalSelectedTab = id
        }
    }

    private func styledShape(_ shape: some Shape, innerCutoutRect: CGRect? = nil) -> some View {
        EvenOddCutoutShape(
            base: shape,
            cutoutRect: innerCutoutRect,
            cutoutCornerRadius: TabbedCardMetrics.innerCornerRadius
        )
        .fill(theme.surfaceContent, style: FillStyle(eoFill: true))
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
                .anchorPreference(key: TabbedCardBoundsPreferenceKey<ID>.self, value: .bounds) {
                    TabbedCardBoundsValue(tabAnchors: [item.id: $0])
                }
                .zIndex(isActive ? TabbedCardMetrics.activeTabZIndex : inactiveZ)
            }
        }
        .frame(maxWidth: .infinity, alignment: tabPlacement.isLeading ? .leading : .trailing)
        .zIndex(TabbedCardMetrics.tabRowZIndex)
    }
}

private struct FolderTabLabelView: View {
    @Environment(\.theme) private var theme

    let title: String
    let systemImage: String
    let isHighlighted: Bool

    var body: some View {
        HStack(spacing: TabbedCardMetrics.tabContentSpacing) {
            Image(systemName: systemImage)
                .font(.system(size: TabbedCardMetrics.tabIconSize, weight: .medium))
                .foregroundStyle(isHighlighted ? theme.tabActiveIcon : theme.textSecondary)
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: TabbedCardMetrics.tabFontSize, weight: .medium))
                    .foregroundStyle(isHighlighted ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, TabbedCardMetrics.tabHorizontalPadding)
        .frame(height: TabbedCardMetrics.tabHeight)
    }
}

private struct FolderTabButton: View {
    @State private var isHovered = false

    let title: String
    let systemImage: String
    let isActive: Bool
    let isBottom: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            FolderTabLabelView(
                title: title,
                systemImage: systemImage,
                isHighlighted: isActive || isHovered
            )
            .contentShape(InactiveFolderTabShape(underlap: .zero, isBottom: isBottom))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { isHovered = $0 }
        .accessibilityIdentifier(accessibilityID)
    }
}
