//
//  AppModelCatalogTableView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Универсальная таблица каталога моделей LLM и конформность когнитивных модулей ([THK], [DEC], [EXC]) протоколу AppSegmentedTabItem (AC-1..AC-4 / Clean Architecture / DRY)
//

import Foundation
import SwiftUI

// MARK: - Конформность AgentModelModuleKind протоколу AppSegmentedTabItem (AC-3)

extension AgentModelModuleKind: AppSegmentedTabItem {
    public var title: String {
        bracketedBadge
    }

    public var systemImage: String? {
        nil
    }

    @MainActor
    public var tooltip: String {
        switch self {
        case .thinking:
            return AppStrings.workspaceModelModuleThinkingTitle
        case .decision:
            return AppStrings.workspaceModelModuleDecisionTitle
        case .execution:
            return AppStrings.workspaceModelModuleExecutionTitle
        }
    }

    public var accessibilityID: String {
        AppAccessibilityIDs.settingsModelsTagSegment(id: rawValue.lowercased())
    }
}

// MARK: - Унифицированный бейдж кода когнитивного модуля ([THK] / [DEC] / [EXC] — DRY)

/// Единый компонент отображения акцентного бейджа когнитивного модуля (`[THK]`, `[DEC]`, `[EXC]`),
/// переиспользуемый в `AppModelCatalogTableView` и шапке `WorkspaceModelModulePopoverView`.
public struct AppModelModuleCodeBadgeView: View {
    public let module: AgentModelModuleKind
    public let overrideBadgeText: String?

    @Environment(\.theme) private var theme

    public init(module: AgentModelModuleKind, overrideBadgeText: String? = nil) {
        self.module = module
        self.overrideBadgeText = overrideBadgeText
    }

    public var body: some View {
        Text(overrideBadgeText ?? module.bracketedBadge)
            .font(theme.typography.tileCodeBadge)
            .foregroundStyle(theme.accentTeal)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, theme.dimensions.tile.codeBadgeHorizontalPadding)
            .padding(.vertical, theme.dimensions.tile.codeBadgeVerticalPadding)
            .background(
                RoundedRectangle(cornerRadius: theme.dimensions.tile.codeBadgeCornerRadius, style: .continuous)
                    .fill(theme.accentTeal.opacity(AppAnimations.tileCodeBadgeFillOpacity))
            )
    }
}

// MARK: - Универсальная таблица каталога моделей LLM (AppModelCatalogTableView)

/// Единый компонент рендеринга каталога моделей LLM, переиспользуемый между вкладкой `Settings -> Models` и поповером привязки модулей рабочей области `WorkspaceModelModulePopoverView` (100% DRY / Zero Duplication).
public struct AppModelCatalogTableView<TrailingAccessory: View>: View {
    public let models: [LLMModelDescriptor]
    public let shouldShowDefaultBadge: (LLMModelDescriptor) -> Bool
    @ViewBuilder public let trailingAccessory: (LLMModelDescriptor) -> TrailingAccessory

    @Environment(\.theme) private var theme

    public init(
        models: [LLMModelDescriptor],
        shouldShowDefaultBadge: @escaping (LLMModelDescriptor) -> Bool = \.isDefault,
        @ViewBuilder trailingAccessory: @escaping (LLMModelDescriptor) -> TrailingAccessory
    ) {
        self.models = models
        self.shouldShowDefaultBadge = shouldShowDefaultBadge
        self.trailingAccessory = trailingAccessory
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: .zero) {
            if models.isEmpty {
                emptyStateView
            } else {
                ForEach(Array(models.enumerated()), id: \.element.id) { index, model in
                    if index > 0 {
                        AppDivider(.horizontal)
                    }
                    modelRowView(for: model)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsCatalogTable)
    }

    // MARK: - Плейсхолдер пустого каталога

    private var emptyStateView: some View {
        Text(AppStrings.settingsModelsEmptyPlaceholder)
            .font(theme.typography.body)
            .foregroundStyle(theme.textMuted)
            .padding(.horizontal, theme.dimensions.settings.cardRowHorizontalPadding)
            .padding(.vertical, theme.dimensions.settings.cardRowVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsEmptyState)
    }

    // MARK: - Строка модели

    private func modelRowView(for model: LLMModelDescriptor) -> some View {
        HStack(alignment: .center, spacing: theme.dimensions.settings.modelTableColumnSpacing) {
            // 1. Бейдж рекомендованного когнитивного модуля ([THK] / [DEC] / [EXC])
            AppModelModuleCodeBadgeView(module: model.recommendedTag)

            // 2. Название модели и метаданные провайдера/идентификатора
            VStack(alignment: .leading, spacing: theme.dimensions.tile.tagVerticalSpacing) {
                HStack(spacing: theme.dimensions.tile.topRowItemSpacing) {
                    Text(model.title)
                        .font(theme.typography.tileTitle)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)

                    if shouldShowDefaultBadge(model) {
                        Text(AppStrings.settingsModelsDefaultBadge)
                            .font(theme.typography.tileCodeBadge)
                            .foregroundStyle(theme.statusInfo)
                            .padding(.horizontal, theme.dimensions.tile.codeBadgeHorizontalPadding)
                            .padding(.vertical, theme.dimensions.tile.codeBadgeVerticalPadding)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(theme.statusInfo.opacity(AppAnimations.tileCodeBadgeFillOpacity))
                            )
                    }
                }

                Text("\(model.provider)\(InfoTileSyntaxTokens.metadataBulletSeparator)\(model.modelIdentifier)")
                    .font(theme.typography.logMessage)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }

            // 3. Распорка до правого края
            Spacer(minLength: .zero)

            // 4. Трейлинг-аксессуар (кнопки управления или свитч включения в цепочку)
            trailingAccessory(model)
        }
        .padding(.horizontal, theme.dimensions.settings.cardRowHorizontalPadding)
        .padding(.vertical, theme.dimensions.settings.modelTableRowVerticalPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.settingsModelsRow(id: model.id.uuidString))
    }
}
