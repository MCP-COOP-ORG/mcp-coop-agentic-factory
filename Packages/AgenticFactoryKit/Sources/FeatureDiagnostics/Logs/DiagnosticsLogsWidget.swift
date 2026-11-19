// ABOUTME: FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift
// ROLE: Виджет логов рантайма с иконочным фильтром уровней, меню акторов и лентой событий в ритме сайдбара.
// BOUNDARIES: Чистый SwiftUI-виджет поверх DiagnosticsStore и DesignSystem; без импортов Engine* и локальных констант иконок.
// CONTEXT: Модуль FeatureDiagnostics (Logs) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Отображает фильтруемые логи рантайма с плоской иконочной шапкой в стиле левого сайдбара.
package struct DiagnosticsLogsWidget: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var levelFilterItems: [DSIconFilterItem<AgentLogLevel>] {
        AgentLogLevel.allCases.map { level in
            DSIconFilterItem(
                id: level,
                systemImage: symbol(for: level),
                tooltip: AppStrings.logLevelTitle(level, manager: languageManager),
                tone: theme.tone(for: level),
                accessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilter(level.rawValue)
            )
        }
    }

    package var body: some View {
        DiagnosticsSidebarScaffold(
            rootAccessibilityID: AppAccessibilityIDs.Diagnostics.logsRoot,
            errorBannerTitle: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
            errorMessage: diagnosticsStore.lastErrorMessage,
            errorBannerAccessibilityID: AppAccessibilityIDs.Diagnostics.logsErrorBanner,
            onDismissError: {
                diagnosticsStore.dismissError()
            },
            isEmpty: diagnosticsStore.filteredLogs.isEmpty,
            emptySymbol: AppSymbols.logsEmpty,
            emptyTitle: AppStrings.Diagnostics.logsEmptyTitle(manager: languageManager),
            emptySubtitle: AppStrings.Diagnostics.logsEmptySubtitle(manager: languageManager),
            header: {
                filterHeaderRow
            },
            content: {
                ForEach(diagnosticsStore.filteredLogs) { entry in
                    logRow(entry)
                }
            }
        )
    }

    private var filterHeaderRow: some View {
        @Bindable var store = diagnosticsStore

        return HStack(spacing: DSSpacing.xs) {
            DSIconFilterBar(
                allSystemImage: AppSymbols.logsEmpty,
                allTooltip: AppStrings.Diagnostics.allTooltip(manager: languageManager),
                allAccessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilterAll,
                items: levelFilterItems,
                selection: $store.selectedLevelFilter
            )

            Spacer(minLength: 0)

            DSIconMenuButton(
                systemImage: AppSymbols.actorFilter,
                tooltip: diagnosticsStore.selectedActorFilter.map(AppStrings.actorBadge)
                    ?? AppStrings.Diagnostics.allTitle(manager: languageManager),
                variant: .chromeless,
                iconSize: DSControlMetrics.barIconSize,
                isActive: diagnosticsStore.selectedActorFilter != nil,
                accessibilityID: AppAccessibilityIDs.Diagnostics.logsActorMenuButton
            ) {
                DiagnosticsActorFilterMenuSection(
                    selectedActor: $store.selectedActorFilter,
                    languageManager: languageManager,
                    itemAccessibilityID: { AppAccessibilityIDs.Diagnostics.logsActorFilter($0.code) }
                )
            }

            if !diagnosticsStore.logs.isEmpty {
                DSDestructiveConfirmIconButton(
                    systemImage: AppSymbols.trash,
                    tooltip: AppStrings.Diagnostics.logsClearButton(manager: languageManager),
                    confirmTitle: AppStrings.Diagnostics.logsClearConfirmTitle(manager: languageManager),
                    confirmMessage: AppStrings.Diagnostics.logsClearConfirmMessage(
                        diagnosticsStore.logs.count,
                        manager: languageManager
                    ),
                    confirmActionTitle: AppStrings.Diagnostics.logsClearButton(manager: languageManager),
                    cancelTitle: AppStrings.Diagnostics.artifactsDeleteCancelAction(manager: languageManager),
                    buttonAccessibilityID: AppAccessibilityIDs.Diagnostics.logsClearButton,
                    popoverAccessibilityID: AppAccessibilityIDs.Diagnostics.logsClearConfirmPopover,
                    confirmAccessibilityID: AppAccessibilityIDs.Diagnostics.logsClearConfirmButton,
                    cancelAccessibilityID: AppAccessibilityIDs.Diagnostics.logsClearCancelButton
                ) {
                    diagnosticsStore.clearLogs()
                }
            }
        }
    }

    private func symbol(for level: AgentLogLevel) -> String {
        switch level {
        case .success: AppSymbols.statusSuccess
        case .info: AppSymbols.statusInfo
        case .warning: AppSymbols.statusWarning
        case .error: AppSymbols.statusError
        }
    }

    private func logRow(_ entry: AgentLogEntry) -> some View {
        let levelTone = theme.tone(for: entry.level)

        return DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: symbol(for: entry.level))
                        .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                        .foregroundStyle(theme.foregroundColor(for: levelTone))

                    DSBadge(
                        text: AppStrings.actorBadge(entry.actorTag),
                        tone: .neutral,
                        isMonospaced: true
                    )

                    Spacer(minLength: 0)
                }

                Text(entry.message)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
            }
        }
        .optionalHelp(entry.message)
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsEntryRow(entry.id.uuidString))
    }
}
