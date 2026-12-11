// ABOUTME: FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift
// ROLE: Виджет логов рантайма с иконочным фильтром уровней, меню акторов и Progressive Disclosure строками Activity Flow.
// BOUNDARIES: Чистый SwiftUI-виджет поверх DiagnosticsStore и DesignSystem; точечный internal import AppKit только для NSPasteboard.
// CONTEXT: Служит основным экраном системных и аудиторских логов во вкладке диагностики рабочей области.

package import SwiftUI
internal import AppKit
import DesignSystem
import Domain
import PresentationState

/// Отображает объединённый поток активности агентов и событий безопасности с 5-видовым фильтром и сортировкой.
package struct DiagnosticsLogsWidget: View {
    private enum Tokens {
        static let lessonRuleSeparator = " — "
    }

    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(OrchestrationStore.self) private var orchestrationStore: OrchestrationStore?
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var filterKindItems: [DSIconFilterItem<DiagnosticsLogFilterKind>] {
        DiagnosticsLogFilterKind.allCases.map { kind in
            DSIconFilterItem(
                id: kind,
                systemImage: Self.symbol(for: kind),
                tooltip: filterTooltip(for: kind),
                tone: kind.activityLevel.map { theme.tone(for: $0) } ?? .warning,
                accessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilter(kind.rawValue)
            )
        }
    }

    package var body: some View {
        let feedItems = diagnosticsStore.filteredLogFeedItems

        DiagnosticsSidebarScaffold(
            rootAccessibilityID: AppAccessibilityIDs.Diagnostics.logsRoot,
            errorBannerTitle: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
            errorMessage: diagnosticsStore.lastErrorMessage,
            errorBannerAccessibilityID: AppAccessibilityIDs.Diagnostics.logsErrorBanner,
            onDismissError: {
                diagnosticsStore.dismissError()
            },
            isEmpty: feedItems.isEmpty,
            emptySymbol: AppSymbols.logsEmpty,
            emptyTitle: AppStrings.Diagnostics.logsEmptyTitle(manager: languageManager),
            emptySubtitle: AppStrings.Diagnostics.logsEmptySubtitle(manager: languageManager),
            header: {
                filterHeaderRow
            },
            content: {
                ForEach(feedItems) { item in
                    switch item {
                    case let .activity(entry):
                        let matchedLesson = matchingLesson(for: entry)
                        DiagnosticsLogRowView(
                            entry: entry,
                            symbolName: Self.symbol(for: entry.level),
                            isFlaggedForEval: diagnosticsStore.flaggedEvalLogIDs.contains(entry.id),
                            isSavedAsLesson: matchedLesson != nil,
                            languageManager: languageManager,
                            onFlagForEval: {
                                Task {
                                    await diagnosticsStore.flagLogAsEvalCase(entry.runtimeRecord)
                                }
                            },
                            onSaveAsLesson: {
                                toggleLesson(for: entry, existingLesson: matchedLesson)
                            }
                        )
                        .equatable()
                    case let .security(event):
                        SecurityAuditEventRowView(
                            event: event,
                            languageManager: languageManager
                        )
                        .equatable()
                    }
                }
            }
        )
        .task(id: diagnosticsStore.activeSessionID) {
            await orchestrationStore?.refreshProjectLessons()
        }
    }

    private var filterHeaderRow: some View {
        let kindBinding = Binding(
            get: { diagnosticsStore.selectedLogFilter },
            set: { diagnosticsStore.setLogFilter($0) }
        )

        return HStack(spacing: DSSpacing.xs) {
            DSIconFilterBar(
                allSystemImage: AppSymbols.logsEmpty,
                allTooltip: AppStrings.Diagnostics.allTooltip(manager: languageManager),
                allAccessibilityID: AppAccessibilityIDs.Diagnostics.logsLevelFilterAll,
                items: filterKindItems,
                selection: kindBinding
            )

            Spacer(minLength: 0)

            HStack(spacing: DSSpacing.md) {
                sortAndActorMenu

                if diagnosticsStore.totalLogCount > 0 {
                    clearLogsButton
                }
            }
        }
    }

    private var sortAndActorMenu: some View {
        let actorBinding = Binding(
            get: { diagnosticsStore.selectedActorFilter },
            set: { diagnosticsStore.setActorFilter($0) }
        )

        return Menu {
            ForEach(DiagnosticsLogSortOrder.allCases) { order in
                DSMenuOptionButton(
                    title: sortTitle(for: order),
                    isSelected: diagnosticsStore.logSortOrder == order
                ) {
                    diagnosticsStore.setLogSortOrder(order)
                }
                .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsSortOption(order.rawValue))
            }

            Divider()

            DiagnosticsActorFilterMenuSection(
                selectedActor: actorBinding,
                availableActors: diagnosticsStore.availableLogActors,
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
                isActive: diagnosticsStore.selectedActorFilter != nil || diagnosticsStore.logSortOrder != .newest,
                tooltip: AppStrings.Diagnostics.logsFilterTooltip(manager: languageManager)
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
                diagnosticsStore.totalLogCount,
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
                await diagnosticsStore.clearUnifiedLogsPersisting()
            }
        }
    }

    private func lessonGuardrailRule(for entry: AgentLogEntry) -> (title: String, symptom: String, rule: String) {
        let resolvedTitle = AppStrings.activityLogTitle(for: entry, manager: languageManager)
        let trimmedDetails = entry.details?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rule = trimmedDetails.isEmpty
            ? resolvedTitle
            : "\(resolvedTitle)\(Tokens.lessonRuleSeparator)\(trimmedDetails)"
        let symptom = trimmedDetails.isEmpty ? resolvedTitle : trimmedDetails
        return (resolvedTitle, symptom, rule)
    }

    private func matchingLesson(for entry: AgentLogEntry) -> ProjectLessonRecord? {
        guard let lessons = orchestrationStore?.harnessState.projectLessons, !lessons.isEmpty else {
            return nil
        }
        let rule = lessonGuardrailRule(for: entry).rule
        let signature = LessonWriteAdmissionPolicy.canonicalSignatureSHA256(
            guardrailRule: rule,
            scopedModuleIDs: []
        )
        return lessons.first { lesson in
            (lesson.status == .pendingReview || lesson.status == .active) &&
                lesson.signatureSHA256 == signature
        }
    }

    private func toggleLesson(for entry: AgentLogEntry, existingLesson: ProjectLessonRecord?) {
        if let existingLesson {
            dispatcher?.dispatch(.deleteProjectLesson(
                sessionID: diagnosticsStore.activeSessionID,
                lessonID: existingLesson.id
            ))
            return
        }
        let payload = lessonGuardrailRule(for: entry)
        let candidate = ProjectLessonRecord(
            title: payload.title,
            symptom: payload.symptom,
            guardrailRule: payload.rule,
            scopedModuleIDs: [],
            source: .userFlagged,
            status: .pendingReview
        )
        dispatcher?.dispatch(.proposeProjectLesson(
            sessionID: diagnosticsStore.activeSessionID,
            candidate: candidate
        ))
    }

    private func filterTooltip(for kind: DiagnosticsLogFilterKind) -> String {
        if let level = kind.activityLevel {
            return AppStrings.logLevelTitle(level, manager: languageManager)
        }
        return AppStrings.Diagnostics.logsFilterSecurity(manager: languageManager)
    }

    private func sortTitle(for order: DiagnosticsLogSortOrder) -> String {
        switch order {
        case .newest: AppStrings.Diagnostics.logsSortNewest(manager: languageManager)
        case .oldest: AppStrings.Diagnostics.logsSortOldest(manager: languageManager)
        case .severity: AppStrings.Diagnostics.logsSortSeverity(manager: languageManager)
        case .actor: AppStrings.Diagnostics.logsSortActor(manager: languageManager)
        }
    }

    private static func symbol(for kind: DiagnosticsLogFilterKind) -> String {
        if let level = kind.activityLevel {
            return symbol(for: level)
        }
        return AppSymbols.securityShield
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
private struct DiagnosticsLogRowView: View, Equatable {
    private enum Tokens {
        static let copiedResetDelayMilliseconds = 1400
        static let detailsMaxLines = 12
        static let compactTitleLineLimit = 2
    }

    let entry: AgentLogEntry
    let symbolName: String
    let isFlaggedForEval: Bool
    let isSavedAsLesson: Bool
    let languageManager: LanguageManager
    let onFlagForEval: () -> Void
    let onSaveAsLesson: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.entry == rhs.entry &&
            lhs.symbolName == rhs.symbolName &&
            lhs.isFlaggedForEval == rhs.isFlaggedForEval &&
            lhs.isSavedAsLesson == rhs.isSavedAsLesson &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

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

            saveAsLessonButton
            flagForEvalButton

            if entry.hasExpandableDetails {
                expandDetailsButton
            }
        }
    }

    private var saveAsLessonButton: some View {
        Button(action: onSaveAsLesson) {
            DSButtonLabel(leadingSymbol: AppSymbols.learnedGuardrail)
        }
        .buttonStyle(.ds(.bare(
            tone: isSavedAsLesson ? .accent : .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: isSavedAsLesson,
                tooltip: isSavedAsLesson
                    ? AppStrings.Diagnostics.logsRemoveFromLessonsTooltip(manager: languageManager)
                    : AppStrings.Diagnostics.logsSaveAsLessonTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.logsSaveAsLessonButton(entry.id.uuidString))
    }

    private var flagForEvalButton: some View {
        Button(action: onFlagForEval) {
            DSButtonLabel(leadingSymbol: isFlaggedForEval ? AppSymbols.thumbsDownFill : AppSymbols.thumbsDown)
        }
        .buttonStyle(.ds(.bare(
            tone: isFlaggedForEval ? .accent : .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: isFlaggedForEval,
                tooltip: isFlaggedForEval
                    ? AppStrings.Settings.evalCasesSavedToRegressionTooltip(manager: languageManager)
                    : AppStrings.Settings.evalCasesFlagForRegressionTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.diagnosticsFlagEvalButton(entry.id))
    }

    private var expandDetailsButton: some View {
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
