// ABOUTME: AppComposition/BootstrapSmokeDiagnosticsView.swift
// ROLE: Базовый экран главного окна MCP COOP с четырёхслотовым WorkbenchShell, SVG-фоном и вкладочными контейнерами.
// BOUNDARIES: Запрещена финальная вёрстка экранов редизайна Фазы 4 и утечка package-типов в public API.
// CONTEXT: Базовый экран оконной сцены поверх WorkbenchShell и AppEnvironmentContainer.

import DesignSystem
import Domain
import PresentationState
public import SwiftUI

/// Корневое представление окна `MCP COOP` поверх `WorkbenchShell` с реактивным SVG-фоном и каркасом всех четырёх вкладочных контейнеров.
public struct BootstrapSmokeDiagnosticsView: View {
    private enum LayoutTokens {
        static let sectionSpacing: CGFloat = 16
        static let itemSpacing: CGFloat = 10
        static let compactSpacing: CGFloat = 6
        static let badgeHorizontalPadding: CGFloat = 10
        static let badgeVerticalPadding: CGFloat = 4
        static let metricSeparator = " • "
        static let readySymbol = "checkmark.circle.fill"
    }

    @State private var appearanceObserver = SystemAppearanceObserver()
    @State private var layoutState = WorkbenchLayoutState()

    private let container: AppEnvironmentContainer

    public init(container: AppEnvironmentContainer) {
        self.container = container
    }

    public var body: some View {
        let manager = container.languageManager
        let workbench = container.workbench
        let activePalette = appearanceObserver.resolvedPalette(for: workbench.settings.themeMode)

        let bottomSlotSelection = Binding<WorkbenchCenterBottomTab>(
            get: {
                workbench.promptComposer.bottomInputMode == .terminal ? .terminal : .prompt
            },
            set: { newTab in
                workbench.promptComposer.bottomInputMode = (newTab == .terminal) ? .terminal : .prompt
            }
        )

        WorkbenchShell(
            layout: layoutState,
            onSettings: {
                workbench.modalRouter.present(.settings)
            },
            leadingSidebar: {
                TabbedCardContainer(
                    items: WorkbenchLeadingSidebarTab.cardItems(manager: manager),
                    initialSelection: .projects,
                    tabPlacement: .topLeading
                ) { activeTab in
                    placeholderLabel(AppStrings.sidebarTabTitle(activeTab, manager: manager), palette: activePalette)
                }
            },
            centerMain: {
                TabbedCardContainer(
                    items: WorkbenchCenterMainTab.cardItems(manager: manager),
                    initialSelection: .telemetry,
                    tabPlacement: .bottomLeading
                ) { activeTab in
                    if activeTab == .telemetry {
                        telemetryDiagnosticsSection(
                            manager: manager,
                            palette: activePalette
                        )
                    } else {
                        placeholderLabel(AppStrings.centerMainTabTitle(activeTab, manager: manager), palette: activePalette)
                    }
                }
            },
            centerBottom: {
                TabbedCardContainer(
                    items: WorkbenchCenterBottomTab.cardItems(),
                    selection: bottomSlotSelection,
                    tabPlacement: .topTrailing
                ) { activeTab in
                    placeholderLabel(AppStrings.centerBottomTabTitle(activeTab, manager: manager), palette: activePalette)
                }
            },
            trailingSidebar: {
                TabbedCardContainer(
                    items: WorkbenchTrailingSidebarTab.cardItems(manager: manager),
                    initialSelection: .logs,
                    tabPlacement: .topLeading
                ) { activeTab in
                    placeholderLabel(AppStrings.sidebarTabTitle(activeTab, manager: manager), palette: activePalette)
                }
            }
        )
        .appAppearanceEnvironment(palette: activePalette, locale: manager.activeLocale)
        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.rootContainer)
    }

    private func placeholderLabel(_ text: String, palette: ThemePalette) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(palette.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func telemetryDiagnosticsSection(
        manager: LanguageManager,
        palette: ThemePalette
    ) -> some View {
        let workbench = container.workbench
        let metricsSummaryText = [
            AppStrings.Smoke.modelsCount(workbench.settings.models.count, manager: manager),
            AppStrings.Smoke.projectsCount(workbench.projects.projects.count, manager: manager),
            AppStrings.Smoke.sessionsCount(workbench.projects.sessions.count, manager: manager)
        ].joined(separator: LayoutTokens.metricSeparator)

        return VStack(alignment: .leading, spacing: LayoutTokens.sectionSpacing) {
            HStack(alignment: .top, spacing: LayoutTokens.itemSpacing) {
                VStack(alignment: .leading, spacing: LayoutTokens.compactSpacing) {
                    Text(AppStrings.Smoke.title(manager: manager))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(AppStrings.Smoke.subtitle(manager: manager))
                        .font(.subheadline)
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                Label(AppStrings.Smoke.statusReady(manager: manager), systemImage: LayoutTokens.readySymbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(container.isBootstrapped ? .green : palette.textSecondary)
                    .padding(.horizontal, LayoutTokens.badgeHorizontalPadding)
                    .padding(.vertical, LayoutTokens.badgeVerticalPadding)
                    .background(.quaternary, in: .capsule)
            }

            Divider()

            VStack(alignment: .leading, spacing: LayoutTokens.compactSpacing) {
                Text(metricsSummaryText)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(palette.textPrimary)
                    .accessibilityIdentifier(AppAccessibilityIDs.Smoke.metricsSummaryLabel)

                Text(AppStrings.Smoke.activeLocale(manager.resolvedLanguageCode, manager: manager))
                    .font(.caption.monospaced())
                    .foregroundStyle(palette.textSecondary)
                    .accessibilityIdentifier(AppAccessibilityIDs.Smoke.activeLocaleLabel)
            }

            HStack(spacing: LayoutTokens.itemSpacing) {
                ForEach(AppThemeMode.allCases, id: \.self) { mode in
                    Button(AppStrings.themeTitle(mode, manager: manager)) {
                        Task { await workbench.settings.setThemeMode(mode) }
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
            }

            HStack(spacing: LayoutTokens.itemSpacing) {
                Button(AppStrings.Smoke.switchEnglish(manager: manager)) {
                    Task { await workbench.settings.setLanguageCode(.english) }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AppAccessibilityIDs.Smoke.languageSegmentEnglish)

                Button(AppStrings.Smoke.switchRussian(manager: manager)) {
                    Task { await workbench.settings.setLanguageCode(.russian) }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AppAccessibilityIDs.Smoke.languageSegmentRussian)

                Button(AppStrings.languageTitle(.system, manager: manager)) {
                    Task { await workbench.settings.setLanguageCode(.system) }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(AppAccessibilityIDs.Smoke.languageSegmentSystem)

                Spacer()

                Button(AppStrings.Smoke.createScratchSession(manager: manager)) {
                    Task { _ = await workbench.projects.createScratchSession() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(AppAccessibilityIDs.Smoke.createScratchButton)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
