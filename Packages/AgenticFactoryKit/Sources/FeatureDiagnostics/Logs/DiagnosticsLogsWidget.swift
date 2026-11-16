// ABOUTME: FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift
// ROLE: Position-independent runtime logs widget with level/actor filters, 2pt header divider, and newest-first log feed.
// BOUNDARIES: Pure SwiftUI view reading DiagnosticsStore; zero Engine* or persistence imports.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Section 4, FeatureDiagnostics)

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum LayoutTokens {
    static let headerDividerThickness: CGFloat = 2
}

private enum Symbols {
    static let clearLogs = "trash"
    static let actorFilter = "line.3.horizontal.decrease.circle"
    static let logsEmpty = "text.alignleft"
}

/// Displays filterable runtime logs in the unified sidebar rhythm.
package struct DiagnosticsLogsWidget: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var isActorPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        VStack(spacing: 0) {
            filterHeaderRow
            Rectangle()
                .fill(theme.borderSubtle)
                .frame(height: LayoutTokens.headerDividerThickness)

            if let errorMessage = diagnosticsStore.lastErrorMessage {
                DSBanner(
                    tone: .danger,
                    leadingSymbol: AppSymbols.statusError,
                    title: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
                    message: errorMessage,
                    accessibilityID: AppAccessibilityIDs.Diagnostics.logsErrorBanner,
                    onDismiss: {
                        diagnosticsStore.dismissError()
                    }
                )
                .padding(.horizontal, DSSpacing.md)
                .padding(.top, DSSpacing.sm)
            }

            if diagnosticsStore.filteredLogs.isEmpty {
                DSEmptyState(
                    systemImage: Symbols.logsEmpty,
                    title: AppStrings.Diagnostics.logsEmptyTitle(manager: languageManager),
                    subtitle: AppStrings.Diagnostics.logsEmptySubtitle(manager: languageManager)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
                        ForEach(diagnosticsStore.filteredLogs) { entry in
                            logRow(entry)
                        }
                    }
                    .padding(DSSpacing.md)
                }
            }
        }
        .background(theme.surfaceContent)
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsRoot)
    }

    private var filterHeaderRow: some View {
        HStack(spacing: DSSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.xs) {
                    DSChip(
                        text: AppStrings.Diagnostics.allTitle(manager: languageManager),
                        tone: diagnosticsStore.selectedLevelFilter == nil ? .accent : .neutral,
                        accessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilterAll,
                        onTap: {
                            diagnosticsStore.selectedLevelFilter = nil
                        }
                    )
                    .optionalHelp(AppStrings.Diagnostics.allTooltip(manager: languageManager))

                    ForEach(AgentLogLevel.allCases) { level in
                        let isSelected = diagnosticsStore.selectedLevelFilter == level
                        DSChip(
                            text: AppStrings.logLevelTitle(level, manager: languageManager),
                            tone: isSelected ? theme.tone(for: level) : .neutral,
                            accessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilter(level.rawValue),
                            onTap: {
                                diagnosticsStore.selectedLevelFilter = isSelected ? nil : level
                            }
                        )
                    }
                }
            }

            DSIconButton(
                systemImage: Symbols.actorFilter,
                tooltip: diagnosticsStore.selectedActorFilter.map(AppStrings.actorBadge)
                    ?? AppStrings.Diagnostics.allTitle(manager: languageManager),
                variant: .ghost,
                size: .compact,
                isActive: diagnosticsStore.selectedActorFilter != nil,
                action: {
                    isActorPopoverPresented.toggle()
                }
            )
            .popover(isPresented: $isActorPopoverPresented, arrowEdge: .bottom) {
                actorFilterPopover
            }

            DSIconButton(
                systemImage: Symbols.clearLogs,
                tooltip: AppStrings.Diagnostics.logsClearButton(manager: languageManager),
                variant: .ghost,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Diagnostics.logsClearButton,
                action: {
                    diagnosticsStore.clearLogs()
                }
            )
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, DSSpacing.sm)
    }

    private var actorFilterPopover: some View {
        DSPopoverContainer(width: 220) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                DSPopoverOptionRow(
                    title: AppStrings.Diagnostics.allTitle(manager: languageManager),
                    isSelected: diagnosticsStore.selectedActorFilter == nil,
                    tone: .accent
                ) {
                    diagnosticsStore.selectedActorFilter = nil
                    isActorPopoverPresented = false
                }

                DSDivider()

                ForEach(AgentActorTag.sampleMultiAgentSquad) { actor in
                    DSPopoverOptionRow(
                        title: "\(AppStrings.actorBadge(actor)) \(AppStrings.actorRoleTitle(actor, manager: languageManager))",
                        isSelected: diagnosticsStore.selectedActorFilter == actor,
                        tone: .accent,
                        accessibilityID: AppAccessibilityIDs.Diagnostics.logsActorFilter(actor.code)
                    ) {
                        diagnosticsStore.selectedActorFilter = actor
                        isActorPopoverPresented = false
                    }
                }
            }
        }
    }

    private func logRow(_ entry: AgentLogEntry) -> some View {
        let levelTone = theme.tone(for: entry.level)
        return DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: AppStrings.actorBadge(entry.actorTag),
                        tone: .neutral,
                        isMonospaced: true
                    )
                    DSBadge(
                        text: AppStrings.logLevelTitle(entry.level, manager: languageManager),
                        tone: levelTone
                    )
                    Spacer()
                }

                Text(entry.message)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsEntryRow(entry.id.uuidString))
    }
}
