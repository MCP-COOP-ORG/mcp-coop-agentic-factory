//
//  InspectorTabScaffoldView.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Components
//  Переиспользуемый каркас вкладки инспектора, список карточек, раскрывающаяся группа и файловые примитивы (SOLID / DRY / Zero Magic Numbers)
//

import SwiftUI

/// Унифицированный каркас любой вкладки внутри панели `Inspector`.
/// Принимает обобщённую `InspectorTabFeatureViewModel<Criterion>` и рендерит:
/// 1) Центрированную капсульную панель сортировки/фильтрации с первой кнопкой «Все» (Сброс),
/// 2) Кастомный список элементов (`InspectorItemStreamListView`) либо дефолтную заглушку (`InspectorTabPlaceholderContentView`).
public struct InspectorTabScaffoldView<Criterion: InspectorSortCriterion, Content: View>: View {
    public let viewModel: InspectorTabFeatureViewModel<Criterion>
    @ViewBuilder public let content: () -> Content

    @Environment(\.theme) private var theme

    public init(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.viewModel = viewModel
        self.content = content
    }

    public var body: some View {
        let dimensions = theme.dimensions

        VStack(alignment: .leading, spacing: .zero) {
            HStack(spacing: .zero) {
                Spacer(minLength: .zero)

                AppSegmentedTabPicker(
                    items: viewModel.options,
                    selectedItem: viewModel.selectedOption,
                    config: viewModel.pickerConfig,
                    accessibilityID: viewModel.sortBarAccessibilityID,
                    onSelect: { option in
                        viewModel.selectSortOption(option)
                    }
                )

                Spacer(minLength: .zero)
            }
            .padding(.horizontal, dimensions.inspectorSortHeaderHorizontalPadding)
            .padding(.vertical, dimensions.inspectorSortHeaderVerticalPadding)

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

public extension InspectorTabScaffoldView {
    /// Конструктор каркаса вкладки инспектора с вертикальным скроллируемым потоком карточек (`Logs`, `Changes`, `Artifacts`).
    /// Автоматически связывает `scrollFadeState` из `InspectorTabFeatureViewModel` со скроллом списка (`100% DRY`).
    init<Item: Identifiable & Equatable, RowContent: View>(
        viewModel: InspectorTabFeatureViewModel<Criterion>,
        items: [Item],
        scrollViewAccessibilityID: String,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) where Content == InspectorItemStreamListView<Item, RowContent> {
        self.init(viewModel: viewModel) {
            InspectorItemStreamListView(
                items: items,
                scrollFadeState: viewModel.scrollFadeState,
                scrollViewAccessibilityID: scrollViewAccessibilityID,
                onScrollFadeChanged: { newState in
                    viewModel.updateScrollFadeState(newState)
                },
                rowContent: rowContent
            )
        }
    }
}

/// Строго типизированная обёртка заглушки вкладки инспектора без стирания типов (`AnyView`).
public struct InspectorTabPlaceholderContentView<Criterion: InspectorSortCriterion>: View {
    public let option: AppSortOption<Criterion>
    public let contentAccessibilityID: String

    public init(
        option: AppSortOption<Criterion>,
        contentAccessibilityID: String
    ) {
        self.option = option
        self.contentAccessibilityID = contentAccessibilityID
    }

    public var body: some View {
        AppTabPlaceholderView(tab: option)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(option.title)
            .accessibilityIdentifier(contentAccessibilityID)
    }
}

public extension InspectorTabScaffoldView where Content == InspectorTabPlaceholderContentView<Criterion> {
    /// Конструктор по умолчанию для вкладок, использующих стандартную центрированную заглушку выбранного фильтра.
    init(viewModel: InspectorTabFeatureViewModel<Criterion>) {
        self.init(viewModel: viewModel) {
            InspectorTabPlaceholderContentView(
                option: viewModel.selectedOption,
                contentAccessibilityID: viewModel.contentAccessibilityID
            )
        }
    }
}

/// Переиспользуемый вертикальный скролл-список карточек инспектора (`Logs`, `Changes`, `Artifacts`)
/// с плавной анимацией фильтрации и адаптивной градиентной маской затухания краёв (`100% DRY`).
/// Использует обычный `VStack` вместо `LazyVStack`, чтобы гарантировать 100% видимость всех элементов в дереве Accessibility (XCUITest).
public struct InspectorItemStreamListView<Item: Identifiable & Equatable, RowContent: View>: View {
    public let items: [Item]
    public let scrollFadeState: ScrollEdgeFadeState
    public let scrollViewAccessibilityID: String
    public let onScrollFadeChanged: (ScrollEdgeFadeState) -> Void
    @ViewBuilder public let rowContent: (Item) -> RowContent

    @Environment(\.theme) private var theme

    public init(
        items: [Item],
        scrollFadeState: ScrollEdgeFadeState,
        scrollViewAccessibilityID: String,
        onScrollFadeChanged: @escaping (ScrollEdgeFadeState) -> Void,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) {
        self.items = items
        self.scrollFadeState = scrollFadeState
        self.scrollViewAccessibilityID = scrollViewAccessibilityID
        self.onScrollFadeChanged = onScrollFadeChanged
        self.rowContent = rowContent
    }

    private var rowTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(
                with: .scale(scale: AppAnimations.logRowTransitionScale, anchor: .top)
            ),
            removal: .opacity.combined(
                with: .scale(scale: AppAnimations.logRowTransitionScale, anchor: .top)
            )
        )
    }

    public var body: some View {
        let dimensions = theme.dimensions

        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: dimensions.inspectorListVerticalSpacing) {
                ForEach(items) { item in
                    rowContent(item)
                        .transition(rowTransition)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, dimensions.inspectorListHorizontalPadding)
            .padding(.vertical, dimensions.inspectorListVerticalPadding)
        }
        .scrollIndicators(.automatic)
        .accessibilityIdentifier(scrollViewAccessibilityID)
        .animation(AppAnimations.logListTransition, value: items.map(\.id))
        .onScrollGeometryChange(
            for: ScrollEdgeFadeState.self,
            of: { geometry in
                ScrollEdgeFadeState.calculate(
                    contentOffsetY: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                    contentHeight: geometry.contentSize.height,
                    viewportHeight: geometry.containerSize.height,
                    threshold: dimensions.layoutSubpixelThreshold
                )
            },
            action: { _, newState in
                onScrollFadeChanged(newState)
            }
        )
        .appScrollEdgeFade(
            state: scrollFadeState,
            fadeHeight: dimensions.inspectorListScrollFadeHeight
        )
    }
}

/// Единый переиспользуемый компонент раскрывающейся группы инспектора без рамок (`Changes` — папки, `Artifacts` — категории артефактов) (`100% DRY`).
/// Рендерит кликабельную шапку (иконка слева, заголовок с `AppTruncatedTextView`, шеврон справа, подсветка при ховере)
/// и вложенный список дочерних строк с отступом иерархии (`settingsSidebarGroupItemsLeadingIndent = 8pt`).
public struct InspectorCollapsibleGroupView<Content: View>: View {
    public let systemImage: String
    public let title: String
    public let titleTruncationMode: Text.TruncationMode
    public let isExpanded: Bool
    public let headerAccessibilityID: String
    public let onToggleExpand: () -> Void
    @ViewBuilder public let content: () -> Content

    @Environment(\.theme) private var theme
    @State private var isHeaderHovered = false

    public init(
        systemImage: String,
        title: String,
        titleTruncationMode: Text.TruncationMode = .tail,
        isExpanded: Bool,
        headerAccessibilityID: String,
        onToggleExpand: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.systemImage = systemImage
        self.title = title
        self.titleTruncationMode = titleTruncationMode
        self.isExpanded = isExpanded
        self.headerAccessibilityID = headerAccessibilityID
        self.onToggleExpand = onToggleExpand
        self.content = content
    }

    public var body: some View {
        let dimensions = theme.dimensions

        VStack(alignment: .leading, spacing: dimensions.sectionHeaderVerticalPadding) {
            Button(action: {
                withAnimation(AppAnimations.sidebarTransition) {
                    onToggleExpand()
                }
            }) {
                HStack(alignment: .center, spacing: dimensions.inspectorLogRowItemSpacing) {
                    Image(systemName: systemImage)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(isHeaderHovered ? theme.textPrimary : theme.textSecondary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: dimensions.inspectorChangesFileIconWidth, alignment: .center)
                        .accessibilityHidden(true)

                    AppTruncatedTextView(
                        title,
                        font: theme.typography.sectionHeader,
                        foregroundStyle: isHeaderHovered ? theme.textPrimary : theme.textSecondary,
                        truncationMode: titleTruncationMode
                    )

                    Image(systemName: AppSymbols.chevronRight)
                        .font(theme.typography.chevron)
                        .foregroundStyle(isHeaderHovered ? theme.textSecondary : theme.textMuted)
                        .rotationEffect(
                            .degrees(
                                isExpanded
                                    ? AppAnimations.chevronExpandedDegrees
                                    : AppAnimations.chevronCollapsedDegrees
                            )
                        )
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, dimensions.sidebarRowInnerHorizontalPadding)
                .padding(.vertical, dimensions.sidebarRowVerticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(
                        cornerRadius: dimensions.buttonCornerRadius,
                        style: .continuous
                    )
                    .fill(isHeaderHovered ? theme.surfaceHover : Color.clear)
                )
                .contentShape(
                    RoundedRectangle(
                        cornerRadius: dimensions.buttonCornerRadius,
                        style: .continuous
                    )
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(headerAccessibilityID)
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHeaderHovered = hovering
                }
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: .zero) {
                    content()
                }
                .padding(.leading, dimensions.settingsSidebarGroupItemsLeadingIndent)
            }
        }
    }
}

public extension InspectorCollapsibleGroupView {
    /// Удобный конструктор раскрывающейся группы инспектора для коллекции элементов `items` (`Changes` / `Artifacts`) без ручного `ForEach` (`100% DRY`).
    init<Item: Identifiable, RowContent: View>(
        systemImage: String,
        title: String,
        titleTruncationMode: Text.TruncationMode = .tail,
        isExpanded: Bool,
        headerAccessibilityID: String,
        items: [Item],
        onToggleExpand: @escaping () -> Void,
        @ViewBuilder rowContent: @escaping (Item) -> RowContent
    ) where Content == ForEach<[Item], Item.ID, RowContent> {
        self.init(
            systemImage: systemImage,
            title: title,
            titleTruncationMode: titleTruncationMode,
            isExpanded: isExpanded,
            headerAccessibilityID: headerAccessibilityID,
            onToggleExpand: onToggleExpand
        ) {
            ForEach(items) { item in
                rowContent(item)
            }
        }
    }
}

/// Единый `Equatable`-компонент рендеринга имени файла инспектора (`Changes` / `Artifacts`)
/// с переходом цвета `textSecondary -> textPrimary` при ховере, подсветкой расширения `.ext` цветом `statusWarning` и тултипом при усечении (`100% DRY`).
public struct InspectorFileNameTextView: View, Equatable {
    public let fileName: String
    public let fileExtensionWithDot: String?
    public let isHovered: Bool
    public let tooltipText: String
    public let accessibilityID: String

    @Environment(\.theme) private var theme

    public init(
        fileName: String,
        fileExtensionWithDot: String?,
        isHovered: Bool,
        tooltipText: String,
        accessibilityID: String
    ) {
        self.fileName = fileName
        self.fileExtensionWithDot = fileExtensionWithDot
        self.isHovered = isHovered
        self.tooltipText = tooltipText
        self.accessibilityID = accessibilityID
    }

    public static func == (lhs: InspectorFileNameTextView, rhs: InspectorFileNameTextView) -> Bool {
        lhs.fileName == rhs.fileName &&
        lhs.fileExtensionWithDot == rhs.fileExtensionWithDot &&
        lhs.isHovered == rhs.isHovered &&
        lhs.tooltipText == rhs.tooltipText &&
        lhs.accessibilityID == rhs.accessibilityID
    }

    private var activeExtensionOpacity: Double {
        isHovered
            ? AppAnimations.statusIconActiveOpacity
            : AppAnimations.statusIconInactiveOpacity
    }

    public var body: some View {
        AppTruncatedTextView(
            fileName,
            font: theme.typography.logMessage,
            foregroundStyle: isHovered ? theme.textPrimary : theme.textSecondary,
            truncationMode: .tail,
            highlightedSuffix: fileExtensionWithDot,
            highlightedSuffixColor: theme.statusWarning.opacity(activeExtensionOpacity),
            tooltipText: tooltipText,
            accessibilityID: accessibilityID
        )
    }
}

/// Модификатор интерактивной строки файла внутри раскрывающейся группы инспектора (`Changes` / `Artifacts`) (`100% DRY`).
private struct InspectorInteractiveFileRowModifier: ViewModifier {
    @Binding var isHovered: Bool

    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let dimensions = theme.dimensions

        content
            .padding(.horizontal, dimensions.sidebarRowInnerHorizontalPadding)
            .padding(.vertical, dimensions.inspectorChangesFileRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(
                    cornerRadius: dimensions.buttonCornerRadius,
                    style: .continuous
                )
                .fill(isHovered ? theme.surfaceHover : Color.clear)
            )
            .contentShape(
                RoundedRectangle(
                    cornerRadius: dimensions.buttonCornerRadius,
                    style: .continuous
                )
            )
            .onHover { hovering in
                withAnimation(AppAnimations.microInteraction) {
                    isHovered = hovering
                }
            }
    }
}

public extension View {
    /// Применяет единые внутренние отступы, плашку `surfaceHover` и отслеживание курсора для строки файла в инспекторе (`100% DRY`).
    func inspectorInteractiveFileRowChrome(isHovered: Binding<Bool>) -> some View {
        modifier(InspectorInteractiveFileRowModifier(isHovered: isHovered))
    }
}
