// ABOUTME: FeatureOrchestration/Context/ContextGraphBottomControlBarView.swift
// ROLE: Правый нижний плавающий контроллер карты контекста (линзы, фильтры, камера Zoom/Fit, Refresh и переключатель ContextGraphMode).
// BOUNDARIES: Чистый SwiftUI View поверх OrchestrationStore и SettingsStore без импортов Engine*.
// CONTEXT: Выдержан в стиле контроллеров промпта и закрепляется в правом нижнем углу ContextGraphWidget.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Правый нижний плавающий контроллер управления линзами, фильтрами, камерой и режимом графа.
struct ContextGraphBottomControlBarView: View {
    private enum Tokens {
        static let activeFilterDotSize: CGFloat = 6
        static let dividerHeight: CGFloat = 16
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var isLensPopoverPresented = false
    @State private var isFilterPopoverPresented = false
    let onCameraAction: (ContextGraphCameraAction) -> Void

    init(onCameraAction: @escaping (ContextGraphCameraAction) -> Void) {
        self.onCameraAction = onCameraAction
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            lensMenu

            filterButton

            DSDivider(axis: .vertical)
                .frame(height: Tokens.dividerHeight)

            cameraControlButtons

            DSDivider(axis: .vertical)
                .frame(height: Tokens.dividerHeight)

            Button {
                Task {
                    await orchestrationStore.refreshContextGraph()
                }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.refresh)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Orchestration.contextRefreshButton(manager: languageManager)
                )
            )))
            .disabled(orchestrationStore.isLoading)
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextRefreshButton)

            contextModeToggleChip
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
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphBottomBar)
    }

    private var cameraControlButtons: some View {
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

    private var lensMenu: some View {
        DSChip(
            text: lensTitle(for: orchestrationStore.contextGraphLens),
            systemImage: lensSymbol(for: orchestrationStore.contextGraphLens),
            tone: isLensPopoverPresented ? .accent : .neutral,
            accessibilityID: AppAccessibilityIDs.Orchestration.contextGraphLensPicker,
            onTap: {
                isLensPopoverPresented.toggle()
            }
        )
        .popover(isPresented: $isLensPopoverPresented, arrowEdge: .top) {
            DSPopoverContainer(surface: .nativeGlass) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    ForEach(ContextGraphLensMode.allCases) { mode in
                        DSPopoverOptionRow(
                            title: lensTitle(for: mode),
                            systemImage: lensSymbol(for: mode),
                            isSelected: mode == orchestrationStore.contextGraphLens
                        ) {
                            orchestrationStore.setContextGraphLens(mode)
                            isLensPopoverPresented = false
                        }
                    }
                }
            }
        }
    }

    private var filterButton: some View {
        let isFilterActive = orchestrationStore.contextGraphFilter.isActive
        return ZStack(alignment: .topTrailing) {
            Button {
                isFilterPopoverPresented.toggle()
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.filter)
            }
            .buttonStyle(.ds(.bare(
                tone: (isFilterActive || isFilterPopoverPresented) ? .accent : .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: isFilterActive || isFilterPopoverPresented,
                    tooltip: AppStrings.ContextGraph.filterButton(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphFilterButton)

            if isFilterActive {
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

    private var contextModeToggleChip: some View {
        let isEnabled = settingsStore.contextGraphMode.isEnabled
        return DSChip(
            text: isEnabled
                ? AppStrings.ContextGraph.modeEnabled(manager: languageManager)
                : AppStrings.ContextGraph.modeDisabled(manager: languageManager),
            tone: isEnabled ? .success : .neutral,
            accessibilityID: AppAccessibilityIDs.Orchestration.contextGraphModeToggle,
            onTap: {
                let nextMode: AgentContextGraphMode = isEnabled ? .disabled : .enabled
                Task {
                    await settingsStore.setContextGraphMode(nextMode)
                }
            }
        )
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
}
