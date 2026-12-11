// ABOUTME: FeatureChat/Composer/PromptComposerSteeringBarView.swift
// ROLE: Компактная плашка активного контекстного скоупа миссии над полем ввода композера с кнопкой очистки.
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem и Domain; полностью изолирован от FeatureOrchestration и Engine*.
// CONTEXT: Отображает активные политики узлов графа для текущей сессии и сбрасывает их через WorkbenchEventDispatcher.

import DesignSystem
import Domain
import SwiftUI

/// Компактная строка активного контекстного скоупа над текстовым полем композера промпта.
struct PromptComposerSteeringBarView: View {
    @Environment(\.theme) private var theme

    let steeringScope: ContextSteeringScope
    let languageManager: LanguageManager
    let onClear: () -> Void

    private var modeCounts: (writable: Int, readOnly: Int, frozen: Int) {
        var writable = 0
        var readOnly = 0
        var frozen = 0
        for mode in steeringScope.nodePolicies.values {
            switch mode {
            case .writable: writable += 1
            case .readOnly: readOnly += 1
            case .frozen: frozen += 1
            }
        }
        return (writable, readOnly, frozen)
    }

    var body: some View {
        let counts = modeCounts
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.contextGraph)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.accentPrimary)

            Text(
                AppStrings.PromptComposer.steeringScopeTitle(
                    nodeCount: steeringScope.nodePolicies.count,
                    manager: languageManager
                )
            )
            .font(DSTypography.captionMedium)
            .foregroundStyle(theme.textPrimary)

            if counts.writable > 0 {
                DSBadge(
                    text: AppStrings.PromptComposer.steeringScopeWriteCount(counts.writable, manager: languageManager),
                    tone: .success,
                    isMonospaced: true
                )
            }
            if counts.readOnly > 0 {
                DSBadge(
                    text: AppStrings.PromptComposer.steeringScopeReadCount(counts.readOnly, manager: languageManager),
                    tone: .info,
                    isMonospaced: true
                )
            }
            if counts.frozen > 0 {
                DSBadge(
                    text: AppStrings.PromptComposer.steeringScopeFreezeCount(counts.frozen, manager: languageManager),
                    tone: .warning,
                    isMonospaced: true
                )
            }

            Spacer(minLength: DSSpacing.xs)

            Button(action: onClear) {
                DSButtonLabel(leadingSymbol: AppSymbols.clearText)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .s,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.PromptComposer.steeringScopeClearTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.steeringScopeClearButton)
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.steeringScopeBar)
    }
}
