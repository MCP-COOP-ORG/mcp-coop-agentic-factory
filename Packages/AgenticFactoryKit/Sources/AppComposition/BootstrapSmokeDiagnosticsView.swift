// ABOUTME: AppComposition/BootstrapSmokeDiagnosticsView.swift
// ROLE: Базовый экран главного окна MCP COOP с WorkbenchShell, диагностикой окружения и витриной DesignSystem.
// BOUNDARIES: Запрещена утечка package-типов в public API и использование системных стилей Aqua поверх DesignSystem.
// CONTEXT: Корневое представление оконной сцены поверх WorkbenchShell и AppEnvironmentContainer.

import DesignSystem
import Domain
import PresentationState
public import SwiftUI

/// Корневое представление окна `MCP COOP` поверх `WorkbenchShell` с диагностическим стендом и витриной `DesignSystem`.
public struct BootstrapSmokeDiagnosticsView: View {
    private enum CenterDisplayMode: String, CaseIterable, Hashable, Sendable {
        case smoke
        case showcase
    }

    private enum LayoutTokens {
        static let metricSeparator = " • "
        static let demoCommand = "rm -rf ./tmp-build-cache"
        static let demoVerdictReason = "Deletes temporary workspace build artifacts."
        static let demoBannerCode = "E_SANDBOX_DEMO"
        static let demoBannerTitle = "Sandbox Policy Notice"
        static let demoBannerMessage = "Non-blocking diagnostic alert triggered from WorkbenchModalHost."
    }

    @State private var appearanceObserver = SystemAppearanceObserver()
    @State private var layoutState = WorkbenchLayoutState()
    @State private var displayMode: CenterDisplayMode = .smoke

    private let container: AppEnvironmentContainer

    public init(container: AppEnvironmentContainer) {
        self.container = container
    }

    public var body: some View {
        let manager = container.languageManager
        let workbench = container.workbench
        let activePalette = appearanceObserver.resolvedPalette(for: workbench.settings.themeMode)

        let bottomSlotSelection = Binding<WorkbenchCenterBottomTab>(
            get: { workbench.promptComposer.bottomInputMode == .terminal ? .terminal : .prompt },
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
                        centerDiagnosticOrShowcase(manager: manager, palette: activePalette)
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
        .workbenchModalHost(router: workbench.modalRouter, manager: manager)
        .appAppearanceEnvironment(palette: activePalette, locale: manager.activeLocale)
        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.rootContainer)
    }

    private func centerDiagnosticOrShowcase(
        manager: LanguageManager,
        palette: ThemePalette
    ) -> some View {
        let workbench = container.workbench

        return VStack(alignment: .leading, spacing: DSSpacing.md) {
            DSSegmentedControl(
                items: [
                    DSSegmentItem(
                        id: CenterDisplayMode.smoke,
                        title: AppStrings.DesignSystem.modeSmoke(manager: manager),
                        systemImage: AppSymbols.cpu
                    ),
                    DSSegmentItem(
                        id: CenterDisplayMode.showcase,
                        title: AppStrings.DesignSystem.modeShowcase(manager: manager),
                        systemImage: AppSymbols.sparkles
                    )
                ],
                selection: $displayMode,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.DesignSystem.modeSwitcher
            )

            if displayMode == .showcase {
                DesignSystemGalleryView(
                    manager: manager,
                    onTriggerBanner: { triggerDemoBanner(router: workbench.modalRouter) },
                    onTriggerEscalation: { triggerDemoEscalation(router: workbench.modalRouter) },
                    onTriggerModal: { workbench.modalRouter.present(.settings) }
                )
            } else {
                telemetryDiagnosticsSection(manager: manager, palette: palette)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func placeholderLabel(_ text: String, palette: ThemePalette) -> some View {
        Text(text)
            .font(DSTypography.callout)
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

        let themeBinding = Binding<AppThemeMode>(
            get: { workbench.settings.themeMode },
            set: { newMode in
                Task { await workbench.settings.setThemeMode(newMode) }
            }
        )

        return VStack(alignment: .leading, spacing: DSSpacing.xl) {
            HStack(alignment: .top, spacing: DSSpacing.md) {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    Text(AppStrings.Smoke.title(manager: manager))
                        .font(DSTypography.pageTitle)
                        .foregroundStyle(palette.textPrimary)
                    Text(AppStrings.Smoke.subtitle(manager: manager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                DSBadge(
                    text: AppStrings.Smoke.statusReady(manager: manager),
                    systemImage: AppSymbols.statusSuccess,
                    tone: container.isBootstrapped ? .success : .neutral
                )
            }

            DSDivider()

            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(metricsSummaryText)
                    .font(DSTypography.monoBody)
                    .foregroundStyle(palette.textPrimary)
                    .accessibilityIdentifier(AppAccessibilityIDs.Smoke.metricsSummaryLabel)

                Text(AppStrings.Smoke.activeLocale(manager.resolvedLanguageCode, manager: manager))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(palette.textSecondary)
                    .accessibilityIdentifier(AppAccessibilityIDs.Smoke.activeLocaleLabel)
            }

            DSSegmentedControl(
                items: AppThemeMode.allCases.map { mode in
                    DSSegmentItem(
                        id: mode,
                        title: AppStrings.themeTitle(mode, manager: manager),
                        systemImage: themeSymbol(for: mode)
                    )
                },
                selection: themeBinding
            )

            HStack(spacing: DSSpacing.sm) {
                DSButton(
                    title: AppStrings.Smoke.switchEnglish(manager: manager),
                    variant: .secondary,
                    accessibilityID: AppAccessibilityIDs.Smoke.languageSegmentEnglish
                ) {
                    Task { await workbench.settings.setLanguageCode(.english) }
                }

                DSButton(
                    title: AppStrings.Smoke.switchRussian(manager: manager),
                    variant: .secondary,
                    accessibilityID: AppAccessibilityIDs.Smoke.languageSegmentRussian
                ) {
                    Task { await workbench.settings.setLanguageCode(.russian) }
                }

                DSButton(
                    title: AppStrings.languageTitle(.system, manager: manager),
                    variant: .secondary,
                    accessibilityID: AppAccessibilityIDs.Smoke.languageSegmentSystem
                ) {
                    Task { await workbench.settings.setLanguageCode(.system) }
                }

                Spacer()

                DSButton(
                    title: AppStrings.Smoke.createScratchSession(manager: manager),
                    leadingSymbol: AppSymbols.plus,
                    variant: .primary,
                    accessibilityID: AppAccessibilityIDs.Smoke.createScratchButton
                ) {
                    Task { _ = await workbench.projects.createScratchSession() }
                }
            }

            HStack(spacing: DSSpacing.sm) {
                DSButton(
                    title: AppStrings.DesignSystem.demoBannerButton(manager: manager),
                    leadingSymbol: AppSymbols.statusInfo,
                    variant: .secondary,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.DesignSystem.demoBannerButton
                ) {
                    triggerDemoBanner(router: workbench.modalRouter)
                }

                DSButton(
                    title: AppStrings.DesignSystem.demoEscalationButton(manager: manager),
                    leadingSymbol: AppSymbols.securityShield,
                    variant: .destructive,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.DesignSystem.demoEscalationButton
                ) {
                    triggerDemoEscalation(router: workbench.modalRouter)
                }

                DSButton(
                    title: AppStrings.DesignSystem.demoModalButton(manager: manager),
                    leadingSymbol: AppSymbols.openExternalApp,
                    variant: .secondary,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.DesignSystem.demoModalButton
                ) {
                    workbench.modalRouter.present(.settings)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func themeSymbol(for mode: AppThemeMode) -> String {
        switch mode {
        case .system: AppSymbols.themeSystem
        case .light: AppSymbols.themeLight
        case .dark: AppSymbols.themeDark
        }
    }

    private func triggerDemoBanner(router: ModalRouter) {
        router.showBanner(
            WorkbenchAlertBanner(
                severity: .info,
                code: LayoutTokens.demoBannerCode,
                title: LayoutTokens.demoBannerTitle,
                message: LayoutTokens.demoBannerMessage
            )
        )
    }

    private func triggerDemoEscalation(router: ModalRouter) {
        router.enqueueEscalation(
            .commandPermission(
                sessionID: UUID(),
                commandLine: LayoutTokens.demoCommand,
                verdict: .ask(reason: LayoutTokens.demoVerdictReason)
            )
        )
    }
}
