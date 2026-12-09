// ABOUTME: FeatureChat/Timeline/ChatOperationsStripView.swift
// ROLE: Отдельная лента операций/команд над ответом агента с живыми плашками, автосворачиванием и раскрытием деталей.
// BOUNDARIES: Читает переданные шаги и колбэки без прямых обращений к AppKit, Engine* или PlatformServices.
// CONTEXT: Встраивается в карточку хода агента в ChatTimelineWidget, отображая запущенные инструменты и детали шагов выполнения.

package import DesignSystem
package import Domain
package import SwiftUI
internal import AppKit

/// Единый внутренний хелпер копирования текста в системный буфер обмена для ленты чата (`DRY`).
enum ChatPasteboard {
    static func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

/// Единое контекстное меню файла («Показать в Finder» / «Скопировать путь») для чипов и строк операций (`DRY`).
extension View {
    func chatFileContextMenu(
        filePath: String?,
        languageManager: LanguageManager,
        onRevealInFinder: @escaping (String) -> Void
    ) -> some View {
        contextMenu {
            if let resolvedPath = filePath?.trimmedNonEmpty {
                Button {
                    onRevealInFinder(resolvedPath)
                } label: {
                    Label(
                        AppStrings.Chat.revealInFinder(manager: languageManager),
                        systemImage: AppSymbols.revealInFinder
                    )
                }

                Button {
                    ChatPasteboard.copy(resolvedPath)
                } label: {
                    Label(AppStrings.Chat.copyPath(manager: languageManager), systemImage: AppSymbols.copy)
                }
            }
        }
    }
}

/// Отдельная лента операций и команд агентов с живым прогрессом и сворачиваемой сводкой.
package struct ChatOperationsStripView: View, Equatable {
    @Environment(\.theme) private var theme
    @State private var inspectedHandoffID: HandoffID?

    package let messageID: UUID
    package let steps: [ConversationAgentStepItem]
    package let totalDurationMilliseconds: Int
    package let isStreaming: Bool
    package let isGroupExpanded: Bool
    package let expandedStepIDs: Set<UUID>
    package let handoffChips: [HandoffChipProjection]
    package let activeSessionID: UUID?
    package let languageManager: LanguageManager
    package let onToggleGroup: () -> Void
    package let onToggleStep: (UUID) -> Void
    package let onRevealInFinder: (String) -> Void
    package let onOpenLiveBrowser: () -> Void

    package init(
        messageID: UUID,
        steps: [ConversationAgentStepItem],
        totalDurationMilliseconds: Int,
        isStreaming: Bool,
        isGroupExpanded: Bool,
        expandedStepIDs: Set<UUID>,
        handoffChips: [HandoffChipProjection] = [],
        activeSessionID: UUID? = nil,
        languageManager: LanguageManager,
        onToggleGroup: @escaping () -> Void,
        onToggleStep: @escaping (UUID) -> Void,
        onRevealInFinder: @escaping (String) -> Void,
        onOpenLiveBrowser: @escaping () -> Void
    ) {
        self.messageID = messageID
        self.steps = steps
        self.totalDurationMilliseconds = totalDurationMilliseconds
        self.isStreaming = isStreaming
        self.isGroupExpanded = isGroupExpanded
        self.expandedStepIDs = expandedStepIDs
        self.handoffChips = handoffChips
        self.activeSessionID = activeSessionID
        self.languageManager = languageManager
        self.onToggleGroup = onToggleGroup
        self.onToggleStep = onToggleStep
        self.onRevealInFinder = onRevealInFinder
        self.onOpenLiveBrowser = onOpenLiveBrowser
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.messageID == rhs.messageID &&
            lhs.steps == rhs.steps &&
            lhs.totalDurationMilliseconds == rhs.totalDurationMilliseconds &&
            lhs.isStreaming == rhs.isStreaming &&
            lhs.isGroupExpanded == rhs.isGroupExpanded &&
            lhs.expandedStepIDs == rhs.expandedStepIDs &&
            lhs.handoffChips == rhs.handoffChips &&
            lhs.activeSessionID == rhs.activeSessionID &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    package var body: some View {
        if !steps.isEmpty || !handoffChips.isEmpty {
            VStack(alignment: .center, spacing: DSSpacing.xs) {
                if !handoffChips.isEmpty {
                    handoffChipsRow
                }
                if !steps.isEmpty {
                    if isStreaming {
                        ForEach(steps) { step in
                            stepRow(step)
                        }
                    } else {
                        summaryHeaderButton

                        if isGroupExpanded {
                            VStack(alignment: .center, spacing: DSSpacing.xxs) {
                                ForEach(steps) { step in
                                    stepRow(step)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: DSChatMetrics.centeredPillMaxWidth, alignment: .center)
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.stepsAccordion(messageID))
            .accessibilityElement(children: .contain)
        }
    }

    private var handoffChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(handoffChips) { chip in
                    DSChip(
                        text: chip.headline,
                        codePrefix: chip.id.displayTag,
                        systemImage: AppSymbols.handoffEnvelope,
                        tone: chip.status.operationsChipTone,
                        accessibilityID: AppAccessibilityIDs.Chat.chatHandoffChip(chip.id.rawValue),
                        onTap: {
                            inspectedHandoffID = inspectedHandoffID == chip.id ? nil : chip.id
                        }
                    )
                    .popover(
                        isPresented: Binding(
                            get: { inspectedHandoffID == chip.id },
                            set: { isPresented in
                                if !isPresented, inspectedHandoffID == chip.id {
                                    inspectedHandoffID = nil
                                }
                            }
                        ),
                        arrowEdge: .bottom
                    ) {
                        ChatHandoffEnvelopePopoverView(
                            chip: chip,
                            sessionID: activeSessionID,
                            languageManager: languageManager
                        )
                    }
                }
            }
        }
    }

    private var summaryHeaderButton: some View {
        let formattedDuration = DSRelativeTimeFormatter.duration(milliseconds: totalDurationMilliseconds)
        let title = AppStrings.Chat.operationsSummary(
            count: steps.count,
            duration: formattedDuration,
            manager: languageManager
        )
        return Button {
            withAnimation(DSAnimation.micro) {
                onToggleGroup()
            }
        } label: {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: isGroupExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                    .font(.system(size: DSChatMetrics.microIconSize, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                Image(systemName: AppSymbols.wrench)
                    .font(.system(size: DSChatMetrics.microIconSize, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Text(verbatim: title)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.xs)
            .background(
                Capsule()
                    .fill(theme.surfaceElevated)
            )
            .overlay(
                Capsule()
                    .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
            )
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
    }

    private func stepRow(_ step: ConversationAgentStepItem) -> some View {
        let isDetailExpanded = expandedStepIDs.contains(step.id)
        let hasDetails = step.detailContent?.trimmedNonEmpty != nil
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Button {
                guard hasDetails else { return }
                withAnimation(DSAnimation.micro) {
                    onToggleStep(step.id)
                }
            } label: {
                stepRowLabel(step, hasDetails: hasDetails, isDetailExpanded: isDetailExpanded)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .chatFileContextMenu(
                filePath: step.filePath,
                languageManager: languageManager,
                onRevealInFinder: onRevealInFinder
            )

            if isDetailExpanded, let detail = step.detailContent?.trimmedNonEmpty {
                DSCodeScrollSurface(text: detail)
            }
        }
    }

    private func stepRowLabel(
        _ step: ConversationAgentStepItem,
        hasDetails: Bool,
        isDetailExpanded: Bool
    ) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSAgentAvatar(
                label: theme.actorAvatarLabel(for: step.actorTag),
                tone: theme.tone(for: step.actorTag),
                size: .micro,
                isActive: step.status == .running
            )

            Image(systemName: iconSymbol(for: step.kind))
                .font(.system(size: DSChatMetrics.microIconSize, weight: .medium))
                .foregroundStyle(statusColor(for: step.status))

            Text(verbatim: step.title)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            if let target = step.targetLabel?.trimmedNonEmpty {
                Text(verbatim: target)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 0)

            stepTrailingAccessories(step, hasDetails: hasDetails, isDetailExpanded: isDetailExpanded)
        }
        .dsElevatedInteractiveRow()
    }

    @ViewBuilder
    private func stepTrailingAccessories(
        _ step: ConversationAgentStepItem,
        hasDetails: Bool,
        isDetailExpanded: Bool
    ) -> some View {
        if let diff = step.diffStat, diff.addedLines > 0 || diff.deletedLines > 0 {
            HStack(spacing: DSSpacing.xxs) {
                if diff.addedLines > 0 {
                    Text(verbatim: "+\(diff.addedLines)")
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.statusSuccess)
                }
                if diff.deletedLines > 0 {
                    Text(verbatim: "-\(diff.deletedLines)")
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.statusError)
                }
            }
        }

        if isBrowserStep(step.kind) {
            Button(action: onOpenLiveBrowser) {
                DSButtonLabel(
                    AppStrings.Chat.openLiveBrowser(manager: languageManager),
                    leadingSymbol: AppSymbols.globe
                )
            }
            .buttonStyle(.ds(.bare(tone: .accent, size: .s)))
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.openLiveBrowserButton)
        }

        stepTimingView(step)

        if hasDetails {
            Image(systemName: isDetailExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                .font(.system(size: DSChatMetrics.microIconSize, weight: .medium))
                .foregroundStyle(theme.textMuted)
        }
    }

    @ViewBuilder
    private func stepTimingView(_ step: ConversationAgentStepItem) -> some View {
        if step.status == .running {
            HStack(spacing: DSSpacing.xxs) {
                DSActivityRing(
                    isActive: true,
                    tone: theme.tone(for: step.actorTag),
                    size: DSActivityRing.SizeTokens.compact
                )
                if let startedAt = step.startedAt {
                    TimelineView(.periodic(from: startedAt, by: DSChatMetrics.liveTimerTickSeconds)) { context in
                        let elapsedMs = max(
                            0,
                            Int(context.date.timeIntervalSince(startedAt) * DSChatMetrics.millisecondsPerSecond)
                        )
                        Text(verbatim: DSRelativeTimeFormatter.duration(milliseconds: elapsedMs))
                            .font(DSTypography.monoMicro)
                            .foregroundStyle(theme.textMuted)
                    }
                }
            }
        } else if let ms = step.durationMilliseconds {
            Text(verbatim: DSRelativeTimeFormatter.duration(milliseconds: ms))
                .font(DSTypography.monoMicro)
                .foregroundStyle(theme.textMuted)
        }
    }

    private func isBrowserStep(_ kind: ConversationProcessKind) -> Bool {
        switch kind {
        case .tool(.browserNavigate), .tool(.browserSnapshot), .tool(.browserAct), .tool(.browserScreenshot):
            true
        default:
            false
        }
    }

    private func iconSymbol(for kind: ConversationProcessKind) -> String {
        switch kind {
        case .thinking: AppSymbols.sparkles
        case .tool(.browserNavigate), .tool(.browserSnapshot), .tool(.browserAct), .tool(.browserScreenshot):
            AppSymbols.globe
        case .tool(.runCommand): AppSymbols.terminal
        case .tool: AppSymbols.wrench
        case .externalHook: AppSymbols.hook
        case .subagentSpawn: AppSymbols.cpu
        case .cognitiveNode: AppSymbols.contextGraph
        case .custom: AppSymbols.bolt
        }
    }

    private func statusColor(for status: ConversationStepExecutionStatus) -> Color {
        switch status {
        case .running: theme.accentPrimary
        case .succeeded: theme.statusSuccess
        case .warning: theme.statusWarning
        case .failed: theme.statusError
        }
    }
}

private extension HandoffOutcomeStatus {
    var operationsChipTone: DSTone {
        switch self {
        case .completed: .success
        case .partial: .warning
        case .architecturalBlocker: .danger
        }
    }
}
