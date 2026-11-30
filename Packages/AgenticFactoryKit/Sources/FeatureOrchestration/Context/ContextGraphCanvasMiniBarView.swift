// ABOUTME: FeatureOrchestration/Context/ContextGraphCanvasMiniBarView.swift
// ROLE: Компактная плавающая мини-капсула управления камерой карты контекста (Zoom Out, Fit to Screen, Zoom In).
// BOUNDARIES: Чистый SwiftUI View без зависимостей от OrchestrationStore, SettingsStore и Engine*.
// CONTEXT: Закрепляется в правом нижнем углу канваса ContextGraphWidget поверх графа.

import DesignSystem
import SwiftUI

/// Компактная плавающая мини-капсула управления камерой (`− / Fit / +`) на канвасе карты контекста.
struct ContextGraphCanvasMiniBarView: View {
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let onCameraAction: (ContextGraphCameraAction) -> Void

    init(onCameraAction: @escaping (ContextGraphCameraAction) -> Void) {
        self.onCameraAction = onCameraAction
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        HStack(spacing: DSSpacing.md) {
            cameraButton(
                systemImage: AppSymbols.zoomOut,
                tooltip: AppStrings.ContextGraph.zoomOut(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Orchestration.contextGraphZoomOutButton,
                action: { onCameraAction(.zoomOut) }
            )
            cameraButton(
                systemImage: AppSymbols.fitToScreen,
                tooltip: AppStrings.ContextGraph.fitToScreen(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Orchestration.contextGraphFitButton,
                action: { onCameraAction(.fitToScreen) }
            )
            cameraButton(
                systemImage: AppSymbols.zoomIn,
                tooltip: AppStrings.ContextGraph.zoomIn(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Orchestration.contextGraphZoomInButton,
                action: { onCameraAction(.zoomIn) }
            )
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(
            Capsule(style: .continuous)
                .fill(theme.surfaceElevated)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
        .shadow(
            color: theme.cardShadowColor.opacity(DSOpacity.popoverShadow),
            radius: DSRadius.md,
            y: DSSpacing.xxs
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphBottomBar)
    }

    private func cameraButton(
        systemImage: String,
        tooltip: String,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            DSButtonLabel(leadingSymbol: systemImage)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(tooltip: tooltip)
        )))
        .accessibilityIdentifier(accessibilityID)
    }
}
