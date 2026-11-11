//
//  WorkspaceModelModulePopoverView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Всплывающее окно (Popover) привязки активных моделей LLM и цепочки фолбэка к когнитивному модулю ([THK], [DEC], [EXC]) выбранного агента (AC-1, AC-4 / Clean Architecture / DRY)
//

import SwiftUI

/// Всплывающее окно (Popover), открывающееся по нажатию на `+` в плитке когнитивного модуля (`[THK]`, `[DEC]`, `[EXC]`).
/// Переиспользует базовую таблицу `AppModelCatalogTableView` (`Core/Components`) с переключателем включения модели в цепочку фолбэка (`AC-4`)
/// и предоставляет кнопку быстрого перехода в настройки «Settings -> Models» для добавления новых моделей.
public struct WorkspaceModelModulePopoverView: View {
    public let module: AgentModelModuleKind
    public let models: [LLMModelDescriptor]
    public let headerBadgeOverride: String?
    public let headerTitleOverride: String?
    public let shouldShowDefaultBadge: (LLMModelDescriptor) -> Bool
    public let isModelEnabled: (UUID) -> Bool
    public let onToggleModel: (UUID, Bool) -> Void
    public let onAddModelInSettings: () -> Void

    @Environment(\.theme) private var theme

    public init(
        module: AgentModelModuleKind,
        models: [LLMModelDescriptor],
        headerBadgeOverride: String? = nil,
        headerTitleOverride: String? = nil,
        shouldShowDefaultBadge: @escaping (LLMModelDescriptor) -> Bool = \.isDefault,
        isModelEnabled: @escaping (UUID) -> Bool,
        onToggleModel: @escaping (UUID, Bool) -> Void,
        onAddModelInSettings: @escaping () -> Void
    ) {
        self.module = module
        self.models = models
        self.headerBadgeOverride = headerBadgeOverride
        self.headerTitleOverride = headerTitleOverride
        self.shouldShowDefaultBadge = shouldShowDefaultBadge
        self.isModelEnabled = isModelEnabled
        self.onToggleModel = onToggleModel
        self.onAddModelInSettings = onAddModelInSettings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.workspace.modelPopoverSectionSpacing) {
            headerSection
            catalogListSection
            bottomActionBar
        }
        .frame(width: theme.dimensions.workspace.modelPopoverWidth)
        .frame(
            minHeight: theme.dimensions.workspace.modelPopoverMinHeight,
            maxHeight: theme.dimensions.workspace.modelPopoverMaxHeight
        )
        .padding(theme.dimensions.workspace.modelPopoverPadding)
        .background(theme.surfaceContent)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceModelPopover)
    }

    // MARK: - Шапка поповера ([THK]/[LOOP] + Название модуля + Подзаголовок)

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.settings.headerSubtitleSpacing) {
            HStack(spacing: theme.dimensions.tile.topRowItemSpacing) {
                AppModelModuleCodeBadgeView(module: module, overrideBadgeText: headerBadgeOverride)

                Text(headerTitleOverride ?? module.tooltip)
                    .font(theme.typography.sectionHeader)
                    .foregroundStyle(theme.textPrimary)
            }
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceModelPopoverHeader)

            Text(AppStrings.workspaceModelPopoverSubtitle)
                .font(theme.typography.logMessage)
                .foregroundStyle(theme.textSecondary)
        }
    }

    // MARK: - Список моделей в карточке с переключателями

    private var catalogListSection: some View {
        ScrollView(.vertical) {
            AppSurfaceCardView {
                AppModelCatalogTableView(
                    models: models,
                    shouldShowDefaultBadge: shouldShowDefaultBadge
                ) { model in
                    Toggle("", isOn: Binding(
                        get: { isModelEnabled(model.id) },
                        set: { onToggleModel(model.id, $0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRowToggle(id: model.id.uuidString))
                }
            }
        }
    }

    // MARK: - Нижняя панель действий (Переход в настройки)

    private var bottomActionBar: some View {
        VStack(alignment: .leading, spacing: theme.dimensions.workspace.modelPopoverSectionSpacing) {
            AppDivider(.horizontal)

            Button(action: onAddModelInSettings) {
                Label(AppStrings.workspaceModelPopoverAddModelButton, systemImage: AppSymbols.plus)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.statusInfo)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceModelPopoverAddButton)
        }
    }
}
