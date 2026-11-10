//
//  WorkspaceLearnProposalBannerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Неблокирующий баннер подтверждения сохранения навыка или правила (/learn) на базе общего каркаса AppActionBannerCardView (AC-9 / Zero-Trust Host Persistence / DRY / SRP / Zero Magic)
//

import SwiftUI

/// Неблокирующий интерактивный баннер рабочей области для подтверждения сохранения выученного навыка или правила `/learn` (`AC-9`).
/// Построен строго на переиспользуемом каркасе `AppActionBannerCardView` (`100% DRY`).
/// Позволяет пользователю:
/// 1. Выбрать целевой скоуп сохранения: `Local (.agents/)` или `Global (~/.mcp-coop/)` (с автоматическим дизейблом Local в Scratch-режиме).
/// 2. Раскрыть предпросмотр Markdown-кода сгенерированного артефакта.
/// 3. Отклонить предложение (`Dismiss`) или атомарно сохранить его на диск (`Save`).
public struct WorkspaceLearnProposalBannerView: View {
    public let proposal: HarnessLearnProposal
    public let canSaveLocally: Bool
    public let onSave: (HarnessScope) -> Void
    public let onDismiss: () -> Void

    @Environment(\.theme) private var theme
    @State private var selectedScope: HarnessScope
    @State private var isPreviewExpanded: Bool = false

    public init(
        proposal: HarnessLearnProposal,
        canSaveLocally: Bool = true,
        onSave: @escaping (HarnessScope) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.proposal = proposal
        self.canSaveLocally = canSaveLocally
        self.onSave = onSave
        self.onDismiss = onDismiss
        let initialScope = canSaveLocally ? proposal.recommendedScope : .global
        self._selectedScope = State(initialValue: initialScope)
    }

    public var body: some View {
        AppActionBannerCardView(
            leadingSymbol: AppSymbols.slashCommandLearn,
            accentColor: theme.accentTeal,
            title: AppStrings.slashLearnBannerTitle(kind: proposal.kind, slug: proposal.suggestedSlug),
            subtitle: proposal.summary,
            subtitleLineLimit: theme.dimensions.workspace.mcpEscalationBannerMaxLines,
            accessibilityID: AppAccessibilityIDs.workspaceLearnProposalBanner
        ) {
            // Переключатель скоупа сохранения (Local vs Global)
            scopePickerView

            // Кнопка переключения предпросмотра Markdown-кода
            Button(action: {
                withAnimation(AppAnimations.microInteraction) {
                    isPreviewExpanded.toggle()
                }
            }) {
                HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                    Text(AppStrings.slashLearnPreviewButtonTitle)
                        .font(theme.typography.tileTag)

                    Image(systemName: isPreviewExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                        .font(theme.typography.chevron)
                }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceLearnProposalPreviewToggle)

            // Кнопка отклонения
            Button(AppStrings.slashLearnDismissButtonTitle, action: onDismiss)
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceLearnProposalCancelButton)

            // Кнопка подтверждения и сохранения на диск хоста
            Button(AppStrings.slashLearnSaveButtonTitle) {
                onSave(selectedScope)
            }
            .buttonStyle(.borderedProminent)
            .font(theme.typography.tileTag)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceLearnProposalSaveButton)
        } detail: {
            if isPreviewExpanded {
                markdownPreviewDetailView
            }
        }
        .onChange(of: proposal.id) { _, _ in
            selectedScope = canSaveLocally ? proposal.recommendedScope : .global
            isPreviewExpanded = false
        }
    }

    // MARK: - Подкомпоненты

    @ViewBuilder
    private func scopeButton(for scope: HarnessScope, tileMetrics: ThemeDimensions.Tile) -> some View {
        let isSelected = selectedScope == scope
        let isDisabled = (scope == .local && !canSaveLocally)

        Button(action: {
            selectedScope = scope
        }) {
            HStack(spacing: tileMetrics.chipContentSpacing) {
                Image(systemName: scope == .local ? AppSymbols.tileTagScopeLocal : AppSymbols.tileTagScopeGlobal)
                    .font(theme.typography.chevron)

                Text(scope == .local ? AppStrings.slashLearnScopeLocalLabel : AppStrings.slashLearnScopeGlobalLabel)
                    .font(theme.typography.tileTag)
            }
            .padding(.horizontal, tileMetrics.chipHorizontalPadding)
            .padding(.vertical, tileMetrics.codeBadgeVerticalPadding)
            .background(isSelected ? theme.accentTeal.opacity(AppAnimations.tileChipFillOpacity) : theme.surfaceContent)
            .foregroundStyle(isSelected ? theme.accentTeal : (isDisabled ? theme.textMuted : theme.textSecondary))
            .clipShape(RoundedRectangle(cornerRadius: tileMetrics.chipCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tileMetrics.chipCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accentTeal.opacity(AppAnimations.tileChipBorderOpacity) : theme.borderSubtle,
                        lineWidth: theme.dimensions.dividerThickness
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceLearnProposalScopeSegment(id: scope.rawValue))
    }

    @ViewBuilder
    private var scopePickerView: some View {
        let tileMetrics = theme.dimensions.tile
        HStack(spacing: tileMetrics.chipContentSpacing) {
            ForEach(HarnessScope.allCases) { scope in
                scopeButton(for: scope, tileMetrics: tileMetrics)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceLearnProposalScopePicker)
    }

    @ViewBuilder
    private var markdownPreviewDetailView: some View {
        let tileMetrics = theme.dimensions.tile

        ScrollView(.vertical, showsIndicators: true) {
            Text(proposal.markdownContent)
                .font(theme.typography.logActorBadge)
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(tileMetrics.rowHorizontalPadding)
        }
        .frame(maxHeight: theme.dimensions.workspace.learnProposalPreviewMaxHeight)
        .background(theme.surfaceContent)
        .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
    }
}
