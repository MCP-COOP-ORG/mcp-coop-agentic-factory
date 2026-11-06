//
//  WorkspaceBottomControlBarView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Нижняя панель управления над карточкой ввода: селектор чекаута (ветка/worktree/scratch) слева и компактный переключатель режима ввода (Промпт/Терминал) справа (AC-2 / Clean Architecture / 100% DRY / Zero Magic Numbers & Strings)
//

import SwiftUI

// MARK: - WorkspaceBottomInputMode + AppSegmentedTabItem

extension WorkspaceBottomInputMode: AppSegmentedTabItem {
    public var title: String {
        switch self {
        case .prompt:
            return AppStrings.workspaceInputModePromptTitle
        case .terminal:
            return AppStrings.workspaceInputModeTerminalTitle
        }
    }

    public var systemImage: String? {
        switch self {
        case .prompt:
            return AppSymbols.workspaceInputModePrompt
        case .terminal:
            return AppSymbols.workspaceInputModeTerminal
        }
    }

    public var tooltip: String {
        switch self {
        case .prompt:
            return AppStrings.workspaceInputModePromptTooltip
        case .terminal:
            return AppStrings.workspaceInputModeTerminalTooltip
        }
    }

    public var accessibilityID: String {
        switch self {
        case .prompt:
            return AppAccessibilityIDs.workspaceBottomModePrompt
        case .terminal:
            return AppAccessibilityIDs.workspaceBottomModeTerminal
        }
    }
}

// MARK: - WorkspaceBottomControlBarView

/// Компактная панель управления над нижним слотом ввода:
/// - Слева: селектор ветки и режима изоляции рабочей области (`WorkspaceCheckoutSelectorView`);
/// - Посередине: гибкий отступ (`Spacer`);
/// - Справа: компактный сегментированный переключатель режимов `[Промпт | Терминал]` (`AppSegmentedTabPicker`, `⌘J`).
public struct WorkspaceBottomControlBarView: View {
    public let authority: WorkspaceAuthority?
    public let availableProjects: [ProjectResourceConfig]
    @Binding public var isPopoverPresented: Bool
    public let availableInputModes: [WorkspaceBottomInputMode]
    public let selectedInputMode: WorkspaceBottomInputMode
    public let onSelectIsolationMode: (WorkspaceIsolationMode) -> Void
    public let onPromoteScratchToProject: (ProjectResourceConfig) -> Void
    public let onSelectInputMode: (WorkspaceBottomInputMode) -> Void

    public init(
        authority: WorkspaceAuthority?,
        availableProjects: [ProjectResourceConfig] = [],
        isPopoverPresented: Binding<Bool>,
        availableInputModes: [WorkspaceBottomInputMode],
        selectedInputMode: WorkspaceBottomInputMode,
        onSelectIsolationMode: @escaping (WorkspaceIsolationMode) -> Void,
        onPromoteScratchToProject: @escaping (ProjectResourceConfig) -> Void,
        onSelectInputMode: @escaping (WorkspaceBottomInputMode) -> Void
    ) {
        self.authority = authority
        self.availableProjects = availableProjects
        self._isPopoverPresented = isPopoverPresented
        self.availableInputModes = availableInputModes
        self.selectedInputMode = selectedInputMode
        self.onSelectIsolationMode = onSelectIsolationMode
        self.onPromoteScratchToProject = onPromoteScratchToProject
        self.onSelectInputMode = onSelectInputMode
    }

    public var body: some View {
        HStack(alignment: .center, spacing: .zero) {
            WorkspaceCheckoutSelectorView(
                authority: authority,
                availableProjects: availableProjects,
                isPopoverPresented: $isPopoverPresented,
                onSelectIsolationMode: onSelectIsolationMode,
                onPromoteScratchToProject: onPromoteScratchToProject
            )

            Spacer(minLength: .zero)

            AppSegmentedTabPicker(
                items: availableInputModes,
                selectedItem: selectedInputMode,
                config: .sortBarIconOnly,
                accessibilityID: AppAccessibilityIDs.workspaceBottomModePicker,
                onSelect: onSelectInputMode
            )
        }
    }
}
