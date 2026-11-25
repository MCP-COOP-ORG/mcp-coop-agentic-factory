// ABOUTME: FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift
// ROLE: Виджет логов рантайма с иконочным фильтром уровней, меню акторов и Progressive Disclosure строками Activity Flow.
// BOUNDARIES: Чистый SwiftUI-виджет поверх DiagnosticsStore и DesignSystem; точечный internal import AppKit только для NSPasteboard.
// CONTEXT: Модуль FeatureDiagnostics (Logs) пакета AgenticFactoryKit.

package import SwiftUI
internal import AppKit
import DesignSystem
import Domain
import PresentationState

/// Отображает фильтруемый поток активности агентов и вкладку Security Audit с плоской иконочной шапкой.
package struct DiagnosticsLogsWidget: View {
    private enum LogsSubtab: String, CaseIterable, Identifiable {
        case activityLogs
        case securityAudit

        var id: String {
            rawValue
        }
    }

    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var selectedSubtab: LogsSubtab = .activityLogs

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var subtabItems: [DSSegmentItem<LogsSubtab>] {
        [
            DSSegmentItem(
                id: .activityLogs,
                title: AppStrings.Diagnostics.logsTitle(manager: languageManager)
            ),
            DSSegmentItem(
                id: .securityAudit,
                title: AppStrings.ZeroTrust.securityAuditTabTitle(manager: languageManager)
            )
        ]
    }

    private var levelFilterItems: [DSIconFilterItem<AgentLogLevel>] {
        AgentLogLevel.allCases.map { level in
            DSIconFilterItem(
                id: level,
                systemImage: Self.symbol(for: level),
                tooltip: AppStrings.logLevelTitle(level, manager: languageManager),
                tone: theme.tone(for: level),
                accessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilter(level.rawValue)
            )
        }
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            DSSegmentedControl(
                items: subtabItems,
                selection: $selectedSubtab,
                size: .compact
            )

            switch selectedSubtab {
            case .activityLogs:
                activityLogsScaffold
            case .securityAudit:
                SecurityAuditLogView()
            }
        }
    }

    private var activityLogsScaffold: some View {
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
                    DiagnosticsLogRowView(
                        entry: entry,
                        symbolName: Self.symbol(for: entry.level),
                        languageManager: languageManager
                    )
                }
            }
        )
    }

    private var filterHeaderRow: some View {
        let levelBinding = Binding(
            get: { diagnosticsStore.selectedLevelFilter },
            set: { diagnosticsStore.setLevelFilter($0) }
        )

        return HStack(spacing: DSSpacing.xs) {
            DSIconFilterBar(
                allSystemImage: AppSymbols.logsEmpty,
                allTooltip: AppStrings.Diagnostics.allTooltip(manager: languageManager),
                allAccessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilterAll,
                items: levelFilterItems,
                selection: levelBinding
            )

            Spacer(minLength: 0)

            HStack(spacing: DSSpacing.md) {
                actorFilterMenu

                if !diagnosticsStore.logs.isEmpty {
                    clearLogsButton
                }
            }
        }
    }

    private var actorFilterMenu: some View {
        let actorBinding = Binding(
            get: { diagnosticsStore.selectedActorFilter },
            set: { diagnosticsStore.setActorFilter($0) }
        )

        return Menu {
            DiagnosticsActorFilterMenuSection(
                selectedActor: actorBinding,
                languageManager: languageManager,
                itemAccessibilityID: { AppAccessibilityIDs.Diagnostics.logsActorFilter($0.code) }
            )
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.actorFilter)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: diagnosticsStore.selectedActorFilter != nil,
                tooltip: diagnosticsStore.selectedActorFilter.map(AppStrings.actorBadge)
                    ?? AppStrings.Diagnostics.allTitle(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsActorMenuButton)
    }

    private var clearLogsButton: some View {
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
            Task {
                await diagnosticsStore.clearLogsPersisting()
            }
        }
    }

    private static func symbol(for level: AgentLogLevel) -> String {
        switch level {
        case .success: AppSymbols.statusSuccess
        case .info: AppSymbols.statusInfo
        case .warning: AppSymbols.statusWarning
        case .error: AppSymbols.statusError
        }
    }
}

/// Изолированная строка записи Activity Flow с Progressive Disclosure (раскрытие технических деталей и копирование).
private struct DiagnosticsLogRowView: View {
    private enum Tokens {
        static let copiedResetDelayMilliseconds = 1400
        static let detailsMaxLines = 12
        static let compactTitleLineLimit = 2
    }

    let entry: AgentLogEntry
    let symbolName: String
    let languageManager: LanguageManager

    @Environment(\.theme) private var theme
    @State private var isExpanded: Bool = false
    @State private var didCopyDetails: Bool = false

    private var resolvedTitle: String {
        AppStrings.activityLogTitle(for: entry, manager: languageManager)
    }

    private var formattedDuration: String? {
        guard let ms = entry.durationMilliseconds, ms > 0 else { return nil }
        return AppStrings.formatActivityDuration(milliseconds: ms)
    }

    var body: some View {
        let levelTone = theme.tone(for: entry.level)

        DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                headerRow(levelTone: levelTone)

                Text(resolvedTitle)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(isExpanded ? nil : Tokens.compactTitleLineLimit)
                    .textSelection(.enabled)

                if isExpanded, let details = entry.details, !details.isEmpty {
                    detailsSection(details)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard entry.hasExpandableDetails else { return }
            withAnimation(DSAnimation.micro) {
                isExpanded.toggle()
            }
        }
        .optionalHelp(entry.hasExpandableDetails ? AppStrings
            .activityLogToggleDetailsTooltip(manager: languageManager) : resolvedTitle)
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsEntryRow(entry.id.uuidString))
    }

    private func headerRow(levelTone: DSTone) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: symbolName)
                .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                .foregroundStyle(theme.toneColor(for: levelTone))

            DSBadge(
                text: AppStrings.actorBadge(entry.actorTag),
                tone: .neutral,
                isMonospaced: true
            )

            Spacer(minLength: 0)

            if let formattedDuration {
                Text(formattedDuration)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
            }

            if entry.hasExpandableDetails {
                Button {
                    withAnimation(DSAnimation.micro) {
                        isExpanded.toggle()
                    }
                } label: {
                    DSButtonLabel(leadingSymbol: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsEntryToggle(entry.id.uuidString))
            }
        }
    }

    private func detailsSection(_ details: String) -> some View {
        HStack(alignment: .top, spacing: DSSpacing.xs) {
            Text(details)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(Tokens.detailsMaxLines)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                copyDetailsToPasteboard(details)
            } label: {
                DSButtonLabel(leadingSymbol: didCopyDetails ? AppSymbols.checkmark : AppSymbols.copy)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    isActive: didCopyDetails,
                    tooltip: didCopyDetails
                        ? AppStrings.activityLogCopiedTooltip(manager: languageManager)
                        : AppStrings.activityLogCopyDetailsTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsEntryCopy(entry.id.uuidString))
        }
        .padding(DSSpacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceInput)
        )
        .task(id: didCopyDetails) {
            guard didCopyDetails else { return }
            try? await Task.sleep(for: .milliseconds(Tokens.copiedResetDelayMilliseconds))
            guard !Task.isCancelled else { return }
            didCopyDetails = false
        }
    }

    private func copyDetailsToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        didCopyDetails = true
    }
}
