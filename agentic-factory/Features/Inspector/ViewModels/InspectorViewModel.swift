//
//  InspectorViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/ViewModels
//  Управление состоянием панели инспектора (Logs / Changes / Artifacts) на главном экране
//

import Foundation
import Observation

/// ViewModel независимой колонки инспектора (`Features/Inspector`),
/// занимающей 30% (но не менее `inspectorColumnMinWidth = 200pt`) рабочей области.
/// Управляет вкладками `Logs`, `Changes`, `Artifacts` через единый `SegmentedTabState<InspectorTab>` (DRY).
@Observable
@MainActor
public final class InspectorViewModel {
    private var tabState: SegmentedTabState<InspectorTab>

    public var availableTabs: [InspectorTab] { tabState.availableTabs }
    public var selectedTab: InspectorTab { tabState.selectedTab }
    public var title: String { selectedTab.title }

    public var onTabSelected: ((InspectorTab) -> Void)? {
        get { tabState.onTabSelected }
        set { tabState.onTabSelected = newValue }
    }

    public init(
        availableTabs: [InspectorTab] = InspectorTab.allCases,
        initialTab: InspectorTab = .logs,
        onTabSelected: ((InspectorTab) -> Void)? = nil
    ) {
        self.tabState = SegmentedTabState(
            availableTabs: availableTabs,
            initialTab: initialTab,
            onTabSelected: onTabSelected
        )
    }

    public func selectTab(_ tab: InspectorTab) {
        tabState.select(tab)
    }

    public func configureTabs(_ tabs: [InspectorTab]) {
        tabState.configure(tabs)
    }
}
