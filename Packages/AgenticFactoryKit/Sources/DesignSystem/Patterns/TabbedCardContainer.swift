// ABOUTME: DesignSystem/Patterns/TabbedCardContainer.swift
// ROLE: Универсальный карточный паттерн с Liquid Glass рамкой, бесшовными трапециевидными вкладками и утопленной областью.
// BOUNDARIES: Полностью независим от WorkbenchShell и бизнес-сторов; без PreferenceKey/GeometryReader для синхронной анимации.
// CONTEXT: Ключевой карточный контейнер DesignSystem/Patterns для встраивания в четыре слота WorkbenchShell.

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

/// Токены геометрии универсального паттерна `TabbedCardContainer`.
package nonisolated enum TabbedCardMetrics {
    package static let bodyPadding: CGFloat = 18
    package static let sidebarInnerPadding: CGFloat = 10
    package static let accessoryBarPadding: CGFloat = 10
    package static let innerContentPadding: CGFloat = 5.5
    package static let innerCornerRadius: CGFloat = DSRadius.sm
    package static let bodyCornerRadius: CGFloat = DSRadius.lg
    package static let bodyTabEdgeCornerRadius: CGFloat = 1
    package static let tabTopCornerRadius: CGFloat = DSRadius.md
    package static let tabRowZIndex: Double = 1
    package static let activeTabZIndex: Double = 100
    package static let tabHeight: CGFloat = 30
    package static let tabFontSize: CGFloat = 13
    package static let tabIconSize: CGFloat = 13
    package static let tabSlantWidth: CGFloat = 6
    package static let tabHorizontalPadding: CGFloat = 20
    package static let tabSpacing: CGFloat = -10
    package static let tabContentSpacing: CGFloat = DSSpacing.sm
    package static let tabRowEdgeInset: CGFloat = 0
    static let inactiveTabSeamBleed: CGFloat = 12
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

/// Универсальный составной паттерн с папочными Liquid Glass вкладками (сверху или снизу), управляемый как через внешний
/// `Binding`, так и автономно.
package struct TabbedCardContainer<
    ID: Hashable & Sendable,
    Content: View,
    TopBar: View,
    BottomBar: View,
    LeadingGutter: View
>: View {
    @State private var internalSelectedTab: ID?
    @State private var tabWidths: [ID: CGFloat] = [:]

    private let externalSelection: Binding<ID>?
    private let initialSelection: ID?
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

    private var activeSelection: ID? {
        externalSelection?.wrappedValue
            ?? internalSelectedTab
            ?? Self.defaultEdgeTabID(in: items, placement: tabPlacement)
    }

    package static func defaultEdgeTabID(
        in items: [TabbedCardItem<ID>],
        placement: TabbedCardTabPlacement
    ) -> ID? {
        placement.isLeading ? items.first?.id : items.last?.id
    }

    private init(
        items: [TabbedCardItem<ID>],
        initialSelection: ID?,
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
        self.initialSelection = initialSelection
        self.externalSelection = externalSelection
        let resolvedInitial = initialSelection ?? Self.defaultEdgeTabID(in: items, placement: tabPlacement)
        self._internalSelectedTab = State(initialValue: resolvedInitial)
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
        initialSelection: ID? = nil,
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

    /// Подключает кастомный слот в левый гаттер карточки между внешним краем и внутренней рамкой.
    package func leadingGutter<G: View>(
        @ViewBuilder _ gutter: @escaping (ID) -> G
    ) -> TabbedCardContainer<ID, Content, TopBar, BottomBar, G> {
        TabbedCardContainer<ID, Content, TopBar, BottomBar, G>(
            items: items,
            initialSelection: initialSelection,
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
        if let currentTab = activeSelection {
            bodyContent(for: currentTab)
        }
    }

    private func bodyContent(for currentTab: ID) -> some View {
        let showsTopBar = barVisibility.showsTop(currentTab, TopBar.self != EmptyView.self)
        let showsBottomBar = barVisibility.showsBottom(currentTab, BottomBar.self != EmptyView.self)
        let activeMetrics = activeTabLayoutMetrics(for: currentTab)

        return VStack(spacing: .zero) {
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
        .background {
            ZStack(alignment: tabPlacement.isBottom ? .bottom : .top) {
                inactiveTabsBackgroundRow(currentTab: currentTab)
                    .zIndex(TabbedCardMetrics.tabRowZIndex)

                Color.clear
                    .dsLiquidGlassSurface(
                        in: UnifiedFolderCardShape(
                            activeTabEdgeOffset: activeMetrics.edgeOffset,
                            activeTabWidth: activeMetrics.width,
                            placement: tabPlacement
                        )
                    )
                    .zIndex(TabbedCardMetrics.activeTabZIndex)
            }
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func inactiveTabsBackgroundRow(currentTab: ID) -> some View {
        let bleed = TabbedCardMetrics.inactiveTabSeamBleed
        return HStack(
            alignment: tabPlacement.isBottom ? .top : .bottom,
            spacing: TabbedCardMetrics.tabSpacing
        ) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let width = tabWidths[item.id] ?? .zero
                let inactiveZ = tabPlacement.isLeading ? Double(items.count - index) : Double(index + 1)
                let flatLeading = tabPlacement.isLeading && index == 0
                let flatTrailing = !tabPlacement.isLeading && index == items.count - 1
                let tabShape = InactiveFolderTabShape(
                    isBottom: tabPlacement.isBottom,
                    seamBleed: bleed,
                    flatLeading: flatLeading,
                    flatTrailing: flatTrailing
                )
                if item.id == currentTab || width <= .zero {
                    Color.clear
                        .frame(width: width, height: TabbedCardMetrics.tabHeight)
                } else {
                    Color.clear
                        .frame(width: width, height: TabbedCardMetrics.tabHeight + bleed)
                        .dsLiquidGlassSurface(in: tabShape, tintOpacity: DSOpacity.glassTintSubtle)
                        .frame(
                            width: width,
                            height: TabbedCardMetrics.tabHeight,
                            alignment: tabPlacement.isBottom ? .bottom : .top
                        )
                        .clipped()
                        .zIndex(inactiveZ)
                }
            }
        }
        .padding(.horizontal, TabbedCardMetrics.tabRowEdgeInset)
        .frame(maxWidth: .infinity, alignment: tabPlacement.isLeading ? .leading : .trailing)
    }

    private func activeTabLayoutMetrics(for currentTab: ID) -> (edgeOffset: CGFloat, width: CGFloat) {
        let activeWidth = tabWidths[currentTab] ?? .zero
        guard let activeIndex = items.firstIndex(where: { $0.id == currentTab }) else {
            return (.zero, activeWidth)
        }

        var offset = TabbedCardMetrics.tabRowEdgeInset
        if tabPlacement.isLeading {
            for index in 0 ..< activeIndex {
                offset += (tabWidths[items[index].id] ?? .zero) + TabbedCardMetrics.tabSpacing
            }
        } else {
            for index in (activeIndex + 1) ..< items.count {
                offset += (tabWidths[items[index].id] ?? .zero) + TabbedCardMetrics.tabSpacing
            }
        }
        return (offset, activeWidth)
    }

    private func innerContentSurface(currentTab: ID) -> some View {
        let shape = RoundedRectangle(cornerRadius: TabbedCardMetrics.innerCornerRadius, style: .continuous)
        return content(currentTab)
            .padding(.horizontal, innerHorizontalPadding)
            .padding(.vertical, innerVerticalPadding)
            .frame(minWidth: .zero, maxWidth: .infinity, minHeight: .zero, maxHeight: .infinity, alignment: .topLeading)
            .background(
                TabbedCardInnerSurface(
                    config: surfaceConfig,
                    cornerRadius: TabbedCardMetrics.innerCornerRadius
                )
            )
            .clipShape(shape)
            .overlay(alignment: .leading) {
                if LeadingGutter.self != EmptyView.self {
                    leadingGutter(currentTab)
                        .frame(width: TabbedCardMetrics.bodyPadding)
                        .frame(maxHeight: .infinity)
                        .offset(x: -TabbedCardMetrics.bodyPadding)
                }
            }
    }

    private func selectTab(_ id: ID) {
        if let externalSelection {
            externalSelection.wrappedValue = id
        } else {
            internalSelectedTab = id
        }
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
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if tabWidths[item.id] != newWidth {
                        tabWidths[item.id] = newWidth
                    }
                }
                .zIndex(isActive ? TabbedCardMetrics.activeTabZIndex : inactiveZ)
            }
        }
        .padding(.horizontal, TabbedCardMetrics.tabRowEdgeInset)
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
        let shape = InactiveFolderTabShape(isBottom: isBottom)
        Button(action: action) {
            FolderTabLabelView(
                title: title,
                systemImage: systemImage,
                isHighlighted: isActive || isHovered
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(accessibilityID)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { isHovered = $0 }
    }
}
