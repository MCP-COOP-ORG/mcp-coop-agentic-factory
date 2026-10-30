//
//  WorkspaceViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Управление состоянием рабочей области (Workspace): постоянный заголовок, вкладки верхней секции и сплит-пропорции (70%/30% по горизонтали, 30%/70% по вертикали)
//

import CoreGraphics
import Foundation
import Observation

/// ViewModel центральной рабочей области (`WorkspaceView`), отвечающая за:
/// 1. Постоянный локализованный заголовок `Workspace` / `Рабочая область` (`AppStrings.workspaceTitle`).
/// 2. Управление вкладками верхней секции через единый `SegmentedTabState<WorkspaceTopTab>` (DRY).
/// 3. Горизонтальное разбиение экрана `70% Workspace / 30% Inspector (min 200pt)`.
/// 4. Вертикальное разбиение внутри `Workspace` под единой верхней шапкой:
///    верхняя область `30% (min 220pt)` и нижняя область `70% (min 300pt)`.
@Observable
@MainActor
public final class WorkspaceViewModel {
    private var tabState: SegmentedTabState<WorkspaceTopTab>

    public var availableTabs: [WorkspaceTopTab] { tabState.availableTabs }
    public var selectedTab: WorkspaceTopTab { tabState.selectedTab }
    public var title: String { AppStrings.workspaceTitle }

    public var onTabSelected: ((WorkspaceTopTab) -> Void)? {
        get { tabState.onTabSelected }
        set { tabState.onTabSelected = newValue }
    }

    public init(
        availableTabs: [WorkspaceTopTab] = WorkspaceTopTab.allCases,
        initialTab: WorkspaceTopTab = .pipeline,
        onTabSelected: ((WorkspaceTopTab) -> Void)? = nil
    ) {
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
    }

    public func selectTab(_ tab: WorkspaceTopTab) {
        tabState.select(tab)
    }

    public func configureTabs(_ tabs: [WorkspaceTopTab]) {
        tabState.configure(tabs)
    }

    /// Вычисляет ширину центральной колонки `Workspace` (70%) и колонки `Inspector` (30%, но не менее `inspectorColumnMinWidth = 200pt`).
    public func columnWidths(
        forTotalWidth totalWidth: CGFloat,
        dimensions: ThemeDimensions
    ) -> (workspaceWidth: CGFloat, auxiliaryWidth: CGFloat) {
        let usableWidth = max(0, totalWidth - dimensions.workspaceColumnSpacing)
        let rawAuxiliaryWidth = (usableWidth * dimensions.inspectorColumnRatio).rounded(.down)
        let auxiliaryWidth = min(
            usableWidth,
            max(dimensions.inspectorColumnMinWidth, rawAuxiliaryWidth)
        )
        let workspaceWidth = max(0, usableWidth - auxiliaryWidth)
        return (workspaceWidth, auxiliaryWidth)
    }

    /// Вычисляет высоты верхней (максимум 30%, минимум `220pt`) и нижней (70%, минимум `300pt`) областей внутри `WorkspaceView`.
    public func sectionHeights(
        forAvailableHeight availableHeight: CGFloat,
        dimensions: ThemeDimensions
    ) -> (topHeight: CGFloat, bottomHeight: CGFloat) {
        let usableHeight = max(0, availableHeight - dimensions.dividerThickness)
        let unclampedTop = (usableHeight * dimensions.workspaceTopHeightRatio).rounded(.down)
        let maxTopAllowingBottomMin = max(
            dimensions.workspaceTopMinHeight,
            usableHeight - dimensions.workspaceBottomMinHeight
        )
        let topHeight = max(
            dimensions.workspaceTopMinHeight,
            min(unclampedTop, maxTopAllowingBottomMin)
        )
        let bottomHeight = max(
            dimensions.workspaceBottomMinHeight,
            usableHeight - topHeight
        )
        return (topHeight, bottomHeight)
    }
}
