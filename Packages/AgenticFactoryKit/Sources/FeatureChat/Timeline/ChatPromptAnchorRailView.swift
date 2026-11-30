// ABOUTME: FeatureChat/Timeline/ChatPromptAnchorRailView.swift
// ROLE: Левая компактная навигационная полоса на бордере карточки чата с точками, капсулами по 16 и бесхвостовым боковым превью.
// BOUNDARIES: Монтируется в leadingGutter TabbedCardContainer; использует DSPopoverContainer(surface: .floatingGlass()) без NSPopover.
// CONTEXT: Взаимодействует со скроллом ChatTimelineWidget, обеспечивая быстрое позиционирование и превью промптов в ленте.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Не-наблюдаемое хранилище геометрии бусин якорной полосы без каскадной перерисовки SwiftUI `body`.
@MainActor
private final class AnchorRailGeometryStorage {
    var segmentMidYByID: [String: CGFloat] = [:]
}

/// Компактная полоса якорной навигации в левом гаттере `TabbedCardContainer`.
package struct ChatPromptAnchorRailView: View {
    private nonisolated enum Tokens {
        static let railCoordinateSpace = "chat-anchor-rail"
        static let hoverHideDelayMilliseconds = 160
        static let previewLineSpacing: CGFloat = 2
        static let groupFillOpacity: Double = 0.65
        static let timeRangeSeparator = "–"
        static let metaSeparator = " · "
        static let dotPreviewEstimatedHeight: CGFloat = 76
        static let groupPreviewEstimatedHeight: CGFloat = 280
        static let previewVerticalMargin: CGFloat = 8
        static let heightChangeTolerance: CGFloat = 0.5
    }

    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var hoveredSegmentID: String?
    @State private var isPreviewCardHovered = false
    @State private var hidePreviewTask: Task<Void, Never>?
    @State private var railHeight: CGFloat = 0
    @State private var previewCardHeight: CGFloat = 0
    @State private var geometryStorage = AnchorRailGeometryStorage()

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private func computeSegments() -> [ChatAnchorRailSegment] {
        let prompts = chatSession.messages
            .filter { $0.role == .user }
            .map { message in
                let trimmed = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let preview = trimmed.isEmpty ? message.firstLinePreview : trimmed
                return ChatAnchorRailInput(id: message.id, preview: preview, timestamp: message.timestamp)
            }
        return ChatAnchorRailFoldEngine.buildSegments(
            prompts: prompts,
            activeMessageID: chatSession.activeVisibleUserMessageID
        )
    }

    private func activeHoveredSegment(in segments: [ChatAnchorRailSegment]) -> ChatAnchorRailSegment? {
        guard let hoveredSegmentID else { return nil }
        return segments.first { $0.id == hoveredSegmentID }
    }

    package var body: some View {
        let segments = computeSegments()
        if !segments.isEmpty {
            VStack(spacing: DSChatMetrics.anchorRailSpacing) {
                ForEach(segments) { segment in
                    segmentView(segment)
                }
            }
            .animation(DSAnimation.panelSpring, value: chatSession.activeVisibleUserMessageID)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .coordinateSpace(name: Tokens.railCoordinateSpace)
            .onGeometryChange(for: CGFloat.self) { geo in
                geo.size.height
            } action: { newHeight in
                railHeight = newHeight
            }
            .overlay(alignment: .topLeading) {
                if let segment = activeHoveredSegment(in: segments) {
                    floatingPreviewOverlay(for: segment)
                        .transition(.opacity)
                }
            }
            .animation(DSAnimation.hover, value: hoveredSegmentID)
            .onChange(of: chatSession.activeSessionID) { _, _ in
                resetHoverState()
                geometryStorage.segmentMidYByID.removeAll()
            }
            .onDisappear {
                resetHoverState()
            }
        }
    }

    @ViewBuilder
    private func segmentView(_ segment: ChatAnchorRailSegment) -> some View {
        switch segment {
        case let .dot(item):
            let isHovered = hoveredSegmentID == segment.id
            let diameter = dotDiameter(isActive: item.isActive, isHovered: isHovered)
            let fill = dotFillColor(isActive: item.isActive, isHovered: isHovered)
            anchorBeadButton(
                segmentID: segment.id,
                targetMessageID: item.messageID,
                slotHeight: DSChatMetrics.anchorDotSlotHeight,
                accessibilityID: AppAccessibilityIDs.Chat.anchorRailItem(item.messageID)
            ) {
                Circle()
                    .fill(fill)
                    .frame(width: diameter, height: diameter)
            }

        case let .foldedGroup(group):
            let isHovered = hoveredSegmentID == segment.id
            let pillHeight = isHovered
                ? DSChatMetrics.anchorGroupPillHoveredHeight
                : DSChatMetrics.anchorGroupPillHeight
            anchorBeadButton(
                segmentID: segment.id,
                targetMessageID: group.firstMessageID,
                slotHeight: DSChatMetrics.anchorGroupSlotHeight,
                accessibilityID: AppAccessibilityIDs.Chat.anchorRailGroup(group.id)
            ) {
                Capsule(style: .continuous)
                    .fill(isHovered ? theme.textPrimary : theme.textMuted.opacity(Tokens.groupFillOpacity))
                    .frame(width: DSChatMetrics.anchorGroupPillWidth, height: pillHeight)
            }
        }
    }

    private func anchorBeadButton(
        segmentID: String,
        targetMessageID: UUID,
        slotHeight: CGFloat,
        accessibilityID: String,
        @ViewBuilder label: () -> some View
    ) -> some View {
        Button {
            selectAnchorTarget(targetMessageID)
        } label: {
            label()
                .frame(width: DSChatMetrics.anchorBeadHitWidth, height: slotHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onGeometryChange(for: CGFloat.self) { geo in
            geo.frame(in: .named(Tokens.railCoordinateSpace)).midY
        } action: { midY in
            geometryStorage.segmentMidYByID[segmentID] = midY
        }
        .onHover { hovering in
            handleBeadHover(hovering, segmentID: segmentID)
        }
        .accessibilityIdentifier(accessibilityID)
    }

    private func floatingPreviewOverlay(for segment: ChatAnchorRailSegment) -> some View {
        let midY = geometryStorage.segmentMidYByID[segment.id] ?? (railHeight / 2)
        let isGroup = if case .foldedGroup = segment {
            true
        } else {
            false
        }
        let fallbackHeight = isGroup ? Tokens.groupPreviewEstimatedHeight : Tokens.dotPreviewEstimatedHeight
        let resolvedHeight = previewCardHeight > 0 ? previewCardHeight : fallbackHeight
        let maxTopY = max(Tokens.previewVerticalMargin, railHeight - resolvedHeight - Tokens.previewVerticalMargin)
        let clampedY = min(max(Tokens.previewVerticalMargin, midY - resolvedHeight / 2), maxTopY)

        return HStack(spacing: .zero) {
            Color.clear
                .frame(width: DSChatMetrics.anchorPopoverLeadingGap)
                .contentShape(.rect)

            switch segment {
            case let .dot(item):
                dotPreviewCard(item)
            case let .foldedGroup(group):
                groupPreviewCard(group)
            }
        }
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { geo in
            geo.size.height
        } action: { newHeight in
            if abs(previewCardHeight - newHeight) > Tokens.heightChangeTolerance {
                previewCardHeight = newHeight
            }
        }
        .allowsHitTesting(isGroup)
        .onHover { hovering in
            guard isGroup else { return }
            isPreviewCardHovered = hovering
            if hovering {
                hidePreviewTask?.cancel()
                hidePreviewTask = nil
            } else {
                scheduleHidePreview()
            }
        }
        .offset(x: TabbedCardMetrics.bodyPadding, y: clampedY)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.anchorPreviewPopover)
    }

    private func dotPreviewCard(_ item: ChatAnchorRailDotItem) -> some View {
        let counterText = AppStrings.Chat.anchorPreviewCounter(
            index: item.index,
            total: item.totalCount,
            manager: languageManager
        )
        let timeText = DSRelativeTimeFormatter.shortClockTime(from: item.timestamp, manager: languageManager)
        return DSPopoverContainer(width: DSChatMetrics.anchorPreviewPopoverWidth, surface: .floatingGlass()) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                Text(verbatim: item.preview)
                    .font(DSTypography.callout.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineSpacing(Tokens.previewLineSpacing)
                    .lineLimit(DSChatMetrics.anchorPreviewLineLimit)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: DSSpacing.sm) {
                    Text(verbatim: counterText)
                        .font(DSTypography.caption.monospacedDigit())
                        .foregroundStyle(theme.textMuted)
                    Spacer(minLength: DSSpacing.sm)
                    Text(verbatim: timeText)
                        .font(DSTypography.caption.monospacedDigit())
                        .foregroundStyle(theme.textMuted)
                }
            }
        }
    }

    private func groupPreviewCard(_ group: ChatAnchorRailGroupItem) -> some View {
        let counterText = AppStrings.Chat.anchorGroupPreviewCounter(
            rangeLabel: group.rangeLabel,
            total: group.totalCount,
            manager: languageManager
        )
        let startTime = DSRelativeTimeFormatter.shortClockTime(from: group.startTimestamp, manager: languageManager)
        let endTime = DSRelativeTimeFormatter.shortClockTime(from: group.endTimestamp, manager: languageManager)
        let timeRange = startTime == endTime ? startTime : "\(startTime)\(Tokens.timeRangeSeparator)\(endTime)"
        let title = chatSession.activeManifest?.title.trimmedNonEmpty

        return DSPopoverContainer(width: DSChatMetrics.anchorGroupPopoverWidth, surface: .floatingGlass()) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    if let title {
                        Text(verbatim: title)
                            .font(DSTypography.cardTitle)
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                    }
                    Text(verbatim: "\(timeRange)\(Tokens.metaSeparator)\(counterText)")
                        .font(DSTypography.caption.monospacedDigit())
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        ForEach(group.entries, id: \.messageID) { entry in
                            AnchorGroupTurnRowView(
                                entry: entry,
                                languageManager: languageManager
                            ) {
                                selectAnchorTarget(entry.messageID)
                            }
                        }
                    }
                }
                .frame(maxHeight: DSChatMetrics.anchorGroupPopoverMaxListHeight)
            }
        }
    }

    private func dotDiameter(isActive: Bool, isHovered: Bool) -> CGFloat {
        if isHovered {
            return DSChatMetrics.anchorHoveredDotDiameter
        }
        if isActive {
            return DSChatMetrics.anchorActiveDotDiameter
        }
        return DSChatMetrics.anchorDotDiameter
    }

    private func dotFillColor(isActive: Bool, isHovered: Bool) -> Color {
        if isActive {
            return theme.accentPrimary
        }
        if isHovered {
            return theme.textPrimary
        }
        return theme.borderStrong
    }

    private func handleBeadHover(_ hovering: Bool, segmentID: String) {
        if hovering {
            hidePreviewTask?.cancel()
            hidePreviewTask = nil
            hoveredSegmentID = segmentID
        } else if hoveredSegmentID == segmentID {
            scheduleHidePreview()
        }
    }

    private func scheduleHidePreview() {
        hidePreviewTask?.cancel()
        hidePreviewTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Tokens.hoverHideDelayMilliseconds))
            guard !Task.isCancelled, !isPreviewCardHovered else { return }
            hoveredSegmentID = nil
        }
    }

    private func resetHoverState() {
        hidePreviewTask?.cancel()
        hidePreviewTask = nil
        hoveredSegmentID = nil
        isPreviewCardHovered = false
        previewCardHeight = 0
    }

    private func selectAnchorTarget(_ messageID: UUID) {
        resetHoverState()
        chatSession.requestScrollToUserMessage(messageID)
    }
}

private struct AnchorGroupTurnRowView: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let entry: ChatAnchorRailDotItem
    let languageManager: LanguageManager
    let onSelect: () -> Void

    var body: some View {
        let timeText = DSRelativeTimeFormatter.shortClockTime(from: entry.timestamp, manager: languageManager)
        Button(action: onSelect) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                Text(verbatim: timeText)
                    .font(DSTypography.caption.monospacedDigit())
                    .foregroundStyle(theme.textMuted)
                Text(verbatim: entry.preview)
                    .font(DSTypography.callout)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DSSpacing.xs)
            .padding(.vertical, DSSpacing.xs)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                    .fill(isHovered ? theme.surfaceHover : .clear)
            )
            .contentShape(.rect(cornerRadius: DSRadius.xs))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
    }
}
