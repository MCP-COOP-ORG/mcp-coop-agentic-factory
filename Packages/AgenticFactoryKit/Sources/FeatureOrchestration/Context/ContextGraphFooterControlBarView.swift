// ABOUTME: FeatureOrchestration/Context/ContextGraphFooterControlBarView.swift
// ROLE: Нижняя панель навигации и фильтрации Context Graph Mission Map в слоте bottomBar карточки centerMain.
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore и DesignSystem; без зависимостей от Engine* и SettingsStore.
// CONTEXT: Разделяет управление картой контекста по аналогии с PromptComposerControlBarView (линза, фильтры, Issues, глубина, Reset & Refresh).

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Нижняя панель управления картой контекста в слоте `TabbedCardContainer.bottomBar`.
package struct ContextGraphFooterControlBarView: View {
    private enum Tokens {
        static let activeFilterDotSize: CGFloat = 6
        static let dividerHeight: CGFloat = 16
        static let depthMin = 1
        static let depthMax = 4
        static let depthOptions: [Int] = Array(depthMin ... depthMax)
        static let allDepthAccessibilityValue = "all"
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var isLensPopoverPresented = false
    @State private var isFilterPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isGraphEmpty: Bool {
        orchestrationStore.contextGraph == nil || orchestrationStore.contextGraph?.isEmpty == true
    }

    private var hasNonDefaultState: Bool {
        orchestrationStore.contextGraphLens != .architecture
            || orchestrationStore.contextGraphFilter.isActive
            || orchestrationStore.contextGraphLocalFocus != nil
    }

    package var body: some View {
        HStack(spacing: DSSpacing.md) {
            Spacer(minLength: DSSpacing.xs)

            HStack(spacing: DSSpacing.md) {
                lensControl
                verticalDivider
                filterAndIssuesGroup
                verticalDivider
                depthSegmentControl
            }
            .disabled(isGraphEmpty)

            verticalDivider
            resetAndRefreshButton
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphFooterBar)
    }

    private var verticalDivider: some View {
        DSDivider(axis: .vertical)
            .frame(height: Tokens.dividerHeight)
    }

    // MARK: - Линза

    private var lensControl: some View {
        let activeLens = orchestrationStore.contextGraphLens
        return Button {
            isLensPopoverPresented.toggle()
        } label: {
            DSButtonLabel(
                lensTitle(for: activeLens),
                leadingSymbol: lensSymbol(for: activeLens),
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .buttonStyle(.ds(.bare(
            tone: lensTone(for: activeLens),
            size: .m,
            behavior: DSButtonBehavior(isActive: isLensPopoverPresented)
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphLensPicker)
        .popover(isPresented: $isLensPopoverPresented, arrowEdge: .top) {
            DSPopoverContainer(surface: .nativeGlass) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(ContextGraphLensMode.allCases) { mode in
                        DSPopoverOptionRow(
                            title: lensTitle(for: mode),
                            systemImage: lensSymbol(for: mode),
                            isSelected: mode == activeLens,
                            useSystemMenuHighlight: true
                        ) {
                            orchestrationStore.setContextGraphLens(mode)
                            isLensPopoverPresented = false
                        }
                    }
                }
            }
        }
    }

    // MARK: - Фильтры и Issues

    private var filterAndIssuesGroup: some View {
        HStack(spacing: DSSpacing.sm) {
            filterButton
            if orchestrationStore.projectedContextGraph.totalIssueCount > 0
                || orchestrationStore.contextGraphFilter.onlyWithIssues {
                issuesToggleButton
            }
        }
    }

    private var filterButton: some View {
        let isPopoverFilterActive = orchestrationStore.contextGraphFilter.hasPopoverFiltersActive
        return ZStack(alignment: .topTrailing) {
            Button {
                isFilterPopoverPresented.toggle()
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.filter)
            }
            .buttonStyle(.ds(.bare(
                tone: (isPopoverFilterActive || isFilterPopoverPresented) ? .accent : .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: isPopoverFilterActive || isFilterPopoverPresented,
                    tooltip: AppStrings.ContextGraph.filterButton(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphFilterButton)

            if isPopoverFilterActive {
                Circle()
                    .fill(theme.accentPrimary)
                    .frame(width: Tokens.activeFilterDotSize, height: Tokens.activeFilterDotSize)
                    .allowsHitTesting(false)
            }
        }
        .popover(isPresented: $isFilterPopoverPresented, arrowEdge: .top) {
            ContextGraphFilterPopoverView()
                .environment(orchestrationStore)
                .environment(languageManager)
                .environment(\.theme, theme)
        }
    }

    private var issuesToggleButton: some View {
        let onlyIssues = orchestrationStore.contextGraphFilter.onlyWithIssues
        let scene = orchestrationStore.projectedContextGraph
        let issueCount = scene.totalIssueCount
        let issuesTone: DSTone = onlyIssues ? (scene.hasCriticalErrors ? .danger : .warning) : .neutral
        let title = issueCount > 0
            ? AppStrings.ContextGraph.footerIssues(issueCount, manager: languageManager)
            : AppStrings.ContextGraph.footerIssues(manager: languageManager)

        return Button {
            var updated = orchestrationStore.contextGraphFilter
            updated.onlyWithIssues.toggle()
            orchestrationStore.updateContextGraphFilter(updated)
        } label: {
            DSButtonLabel(title, leadingSymbol: AppSymbols.statusWarning)
        }
        .buttonStyle(.ds(.bare(
            tone: issuesTone,
            size: .m,
            behavior: DSButtonBehavior(isActive: onlyIssues)
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphIssuesToggle)
    }

    // MARK: - Глубина и Reset & Refresh

    private var depthSegmentControl: some View {
        let currentDepth = orchestrationStore.contextGraphFilter.maxTreeDepth
        return HStack(spacing: DSSpacing.xs) {
            ForEach(Tokens.depthOptions, id: \.self) { depth in
                let isSelected = currentDepth == depth
                Button {
                    setMaxDepth(depth)
                } label: {
                    DSButtonLabel("\(depth)")
                }
                .buttonStyle(.ds(.bare(
                    tone: isSelected ? .accent : .neutral,
                    size: .m,
                    behavior: DSButtonBehavior(
                        isActive: isSelected,
                        tooltip: AppStrings.ContextGraph.footerDepthTooltip(depth, manager: languageManager)
                    )
                )))
                .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphDepthOption("\(depth)"))
            }

            let isAllSelected = currentDepth == nil
            Button {
                setMaxDepth(nil)
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.contextGraph)
            }
            .buttonStyle(.ds(.bare(
                tone: isAllSelected ? .accent : .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: isAllSelected,
                    tooltip: AppStrings.ContextGraph.filterAllDepths(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphDepthOption(
                Tokens.allDepthAccessibilityValue
            ))
        }
    }

    private var resetAndRefreshButton: some View {
        Button {
            Task {
                await orchestrationStore.resetAndRefreshContextGraph()
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.refresh)
        }
        .buttonStyle(.ds(.bare(
            tone: hasNonDefaultState ? .accent : .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.ContextGraph.footerResetAndRefreshTooltip(manager: languageManager)
            )
        )))
        .disabled(orchestrationStore.isLoading)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextRefreshButton)
    }

    // MARK: - Хелперы

    private func setMaxDepth(_ depth: Int?) {
        var updated = orchestrationStore.contextGraphFilter
        updated.maxTreeDepth = depth
        orchestrationStore.updateContextGraphFilter(updated)
    }

    private func lensTitle(for mode: ContextGraphLensMode) -> String {
        switch mode {
        case .architecture: AppStrings.ContextGraph.lensArchitecture(manager: languageManager)
        case .tokens: AppStrings.ContextGraph.lensTokens(manager: languageManager)
        case .healthAndLive: AppStrings.ContextGraph.lensHealthAndLive(manager: languageManager)
        }
    }

    private func lensSymbol(for mode: ContextGraphLensMode) -> String {
        switch mode {
        case .architecture: AppSymbols.lensArchitecture
        case .tokens: AppSymbols.lensTokens
        case .healthAndLive: AppSymbols.lensHealth
        }
    }

    private func lensTone(for mode: ContextGraphLensMode) -> DSTone {
        switch mode {
        case .architecture: .accent
        case .tokens: .violet
        case .healthAndLive: .teal
        }
    }
}
