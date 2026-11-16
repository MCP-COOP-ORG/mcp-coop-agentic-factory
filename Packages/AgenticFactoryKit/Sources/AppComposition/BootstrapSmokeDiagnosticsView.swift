// ABOUTME: AppComposition/BootstrapSmokeDiagnosticsView.swift
// ROLE: Базовый экран главного окна MCP COOP с четырёхслотовым WorkbenchShell, SVG-фоном и диагностикой.
// BOUNDARIES: Запрещена финальная вёрстка экранов редизайна Фазы 4 и утечка package-типов в public API.
// CONTEXT: Базовый диагностический экран оконной сцены поверх WorkbenchShell и AppEnvironmentContainer.

import DesignSystem
import Domain
import PresentationState
public import SwiftUI

/// Корневое представление окна `MCP COOP` поверх `WorkbenchShell` с реактивным SVG-фоном и вставкой статуса-заглушки.
public struct BootstrapSmokeDiagnosticsView: View {
    private enum LayoutTokens {
        static let outerPadding: CGFloat = 24
        static let cardMaxWidth: CGFloat = 720
        static let cardPadding: CGFloat = 20
        static let sectionSpacing: CGFloat = 16
        static let itemSpacing: CGFloat = 10
        static let compactSpacing: CGFloat = 6
        static let cardCornerRadius: CGFloat = 14
        static let rowCornerRadius: CGFloat = 8
        static let badgeHorizontalPadding: CGFloat = 10
        static let badgeVerticalPadding: CGFloat = 4
        static let rowHorizontalPadding: CGFloat = 10
        static let rowVerticalPadding: CGFloat = 6
        static let sessionsListMaxHeight: CGFloat = 160
        static let metricSeparator = " • "
        static let readySymbol = "checkmark.circle.fill"
        static let sessionSymbol = "terminal"
        static let selectedSessionSymbol = "checkmark.circle"
        static let selectedBackgroundOpacity: Double = 0.12
        static let rowBackgroundOpacity: Double = 0.05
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
        let metricsSummaryText = [
            AppStrings.Smoke.modelsCount(workbench.settings.models.count, manager: manager),
            AppStrings.Smoke.projectsCount(workbench.projects.projects.count, manager: manager),
            AppStrings.Smoke.sessionsCount(workbench.projects.sessions.count, manager: manager)
        ].joined(separator: LayoutTokens.metricSeparator)

        WorkbenchShell(
            layout: layoutState,
            leadingSidebar: {
                TabbedCardContainer(
                    items: WorkbenchLeadingSidebarTab.cardItems(manager: manager),
                    initialSelection: .projects
                ) { activeTab in
                    Text(AppStrings.sidebarTabTitle(activeTab, manager: manager))
                        .font(.callout)
                        .foregroundStyle(activePalette.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            },
            centerMain: {
                VStack(alignment: .leading, spacing: LayoutTokens.sectionSpacing) {
                    SmokeHeaderSectionView(
                        title: AppStrings.Smoke.title(manager: manager),
                        subtitle: AppStrings.Smoke.subtitle(manager: manager),
                        statusBadge: AppStrings.Smoke.statusReady(manager: manager),
                        isBootstrapped: container.isBootstrapped,
                        palette: activePalette
                    )

                    Divider()

                    VStack(alignment: .leading, spacing: LayoutTokens.compactSpacing) {
                        Text(metricsSummaryText)
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(activePalette.textPrimary)
                            .accessibilityIdentifier(AppAccessibilityIDs.Smoke.metricsSummaryLabel)

                        Text(AppStrings.Smoke.activeLocale(manager.resolvedLanguageCode, manager: manager))
                            .font(.caption.monospaced())
                            .foregroundStyle(activePalette.textSecondary)
                            .accessibilityIdentifier(AppAccessibilityIDs.Smoke.activeLocaleLabel)
                    }

                    HStack(spacing: LayoutTokens.itemSpacing) {
                        ForEach(AppThemeMode.allCases, id: \.self) { mode in
                            Button(AppStrings.themeTitle(mode, manager: manager)) {
                                Task {
                                    await workbench.settings.setThemeMode(mode)
                                }
                            }
                            .buttonStyle(.bordered)
                        }

                        Spacer()
                    }

                    HStack(spacing: LayoutTokens.itemSpacing) {
                        Button(AppStrings.Smoke.switchEnglish(manager: manager)) {
                            Task {
                                await workbench.settings.setLanguageCode(.english)
                            }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.languageSegmentEnglish)

                        Button(AppStrings.Smoke.switchRussian(manager: manager)) {
                            Task {
                                await workbench.settings.setLanguageCode(.russian)
                            }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.languageSegmentRussian)

                        Button(AppStrings.languageTitle(.system, manager: manager)) {
                            Task {
                                await workbench.settings.setLanguageCode(.system)
                            }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.languageSegmentSystem)

                        Spacer()

                        Button(AppStrings.Smoke.createScratchSession(manager: manager)) {
                            Task {
                                _ = await workbench.projects.createScratchSession()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.createScratchButton)
                    }

                    if !workbench.projects.sessions.isEmpty {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: LayoutTokens.compactSpacing) {
                                ForEach(workbench.projects.sessions, id: \.sessionID) { session in
                                    SmokeSessionRowView(
                                        title: session.title,
                                        sessionIDString: session.sessionID.uuidString,
                                        isSelected: workbench.projects.selectedSessionID == session.sessionID,
                                        palette: activePalette,
                                        onSelect: {
                                            workbench.projects.selectSession(session.sessionID)
                                        }
                                    )
                                }
                            }
                        }
                        .frame(maxHeight: LayoutTokens.sessionsListMaxHeight)
                    }
                }
                .padding(LayoutTokens.cardPadding)
                .background(
                    activePalette.surfaceContent,
                    in: .rect(cornerRadius: LayoutTokens.cardCornerRadius)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LayoutTokens.cardCornerRadius)
                        .strokeBorder(activePalette.borderSubtle)
                )
                .frame(maxWidth: LayoutTokens.cardMaxWidth)
                .padding(LayoutTokens.outerPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            },
            centerBottom: { Color.clear },
            trailingSidebar: {
                TabbedCardContainer(
                    items: WorkbenchTrailingSidebarTab.cardItems(manager: manager),
                    initialSelection: .logs
                ) { activeTab in
                    Text(AppStrings.sidebarTabTitle(activeTab, manager: manager))
                        .font(.callout)
                        .foregroundStyle(activePalette.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            }
        )
        .appAppearanceEnvironment(palette: activePalette, locale: manager.activeLocale)
        .accessibilityIdentifier(AppAccessibilityIDs.Smoke.rootContainer)
    }

    private struct SmokeHeaderSectionView: View {
        let title: String
        let subtitle: String
        let statusBadge: String
        let isBootstrapped: Bool
        let palette: ThemePalette

        var body: some View {
            HStack(alignment: .top, spacing: LayoutTokens.itemSpacing) {
                VStack(alignment: .leading, spacing: LayoutTokens.compactSpacing) {
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(palette.textSecondary)
                }

                Spacer()

                Label(statusBadge, systemImage: LayoutTokens.readySymbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isBootstrapped ? .green : palette.textSecondary)
                    .padding(.horizontal, LayoutTokens.badgeHorizontalPadding)
                    .padding(.vertical, LayoutTokens.badgeVerticalPadding)
                    .background(.quaternary, in: .capsule)
            }
        }
    }

    private struct SmokeSessionRowView: View {
        let title: String
        let sessionIDString: String
        let isSelected: Bool
        let palette: ThemePalette
        let onSelect: () -> Void

        var body: some View {
            Button(action: onSelect) {
                HStack(spacing: LayoutTokens.itemSpacing) {
                    Image(systemName: isSelected ? LayoutTokens.selectedSessionSymbol : LayoutTokens.sessionSymbol)
                        .foregroundStyle(isSelected ? Color.accentColor : palette.textSecondary)
                    Text(title)
                        .font(.callout)
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(sessionIDString)
                        .font(.caption2.monospaced())
                        .foregroundStyle(palette.textSecondary)
                }
                .padding(.horizontal, LayoutTokens.rowHorizontalPadding)
                .padding(.vertical, LayoutTokens.rowVerticalPadding)
                .background(
                    isSelected
                        ? Color.accentColor.opacity(LayoutTokens.selectedBackgroundOpacity)
                        : Color.primary.opacity(LayoutTokens.rowBackgroundOpacity),
                    in: .rect(cornerRadius: LayoutTokens.rowCornerRadius)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AppAccessibilityIDs.Smoke.sessionRow(sessionIDString))
        }
    }
}
