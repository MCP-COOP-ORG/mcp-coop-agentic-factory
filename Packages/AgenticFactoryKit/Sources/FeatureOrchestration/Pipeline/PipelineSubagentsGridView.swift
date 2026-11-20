// ABOUTME: FeatureOrchestration/Pipeline/PipelineSubagentsGridView.swift
// ROLE: Центральная 4-колоночная сетка субагентов с Pin, нативным Drag & Drop, Zero-Jump ховер-кнопками и инспектором.
// BOUNDARIES: Чистый SwiftUI-слой над OrchestrationStore.orderedSubagentEntries без прямого дискового I/O.
// CONTEXT: Центральный прокручиваемый уровень карты-пульта Pipeline, масштабируемый до ~40 субагентов.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Независимо прокручиваемая 4-колоночная сетка субагентов карты Pipeline.
struct PipelineSubagentsGridView: View {
    private enum Tokens {
        static let columnCount: Int = 4
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var inspectedActorCode: String?
    @State private var dropTargetActorCode: String?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: DSSpacing.sm), count: Tokens.columnCount)
    }

    var body: some View {
        let entries = orchestrationStore.orderedSubagentEntries
        Group {
            if entries.isEmpty {
                VStack(spacing: DSSpacing.xs) {
                    Text(AppStrings.Orchestration.pipelineEmptyTitle(manager: languageManager))
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(AppStrings.Orchestration.pipelineEmptySubtitle(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(DSSpacing.lg)
            } else {
                ScrollView {
                    LazyVGrid(columns: gridColumns, spacing: DSSpacing.sm) {
                        ForEach(entries) { entry in
                            subagentCell(for: entry)
                        }
                    }
                    .padding(DSSpacing.md)
                }
                .dsScrollEdgeFade()
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSubagentGrid)
    }

    private func subagentCell(for entry: PipelineSubagentGridEntry) -> some View {
        let actorCode = entry.actorTag.code
        let isInspectorPresented = inspectedActorCode == actorCode
        let isDropTarget = dropTargetActorCode == actorCode

        return PipelineSubagentGridCellView(
            entry: entry,
            isDropTarget: isDropTarget,
            isInspectorPresented: isInspectorPresented,
            languageManager: languageManager,
            onInspect: {
                inspectedActorCode = isInspectorPresented ? nil : actorCode
            },
            onTogglePin: {
                Task { await orchestrationStore.toggleSubagentPin(entry.actorTag) }
            },
            onStop: {
                Task { await orchestrationStore.setSubagentOverride(.stopped, for: entry.actorTag) }
            },
            onSleep: {
                Task { await orchestrationStore.setSubagentOverride(.sleeping, for: entry.actorTag) }
            }
        )
        .equatable()
        .draggable(actorCode)
        .dropDestination(for: String.self) { droppedCodes, _ in
            dropTargetActorCode = nil
            guard let sourceCode = droppedCodes.first,
                  let sourceTag = AgentActorTag.parse(code: sourceCode),
                  sourceTag.isSubAgent else {
                return false
            }
            Task { await orchestrationStore.moveSubagent(sourceTag, before: entry.actorTag) }
            return true
        } isTargeted: { isTargeted in
            if isTargeted {
                dropTargetActorCode = actorCode
            } else if dropTargetActorCode == actorCode {
                dropTargetActorCode = nil
            }
        }
        .popover(
            isPresented: Binding(
                get: { inspectedActorCode == actorCode },
                set: { isPresented in
                    if !isPresented && inspectedActorCode == actorCode {
                        inspectedActorCode = nil
                    }
                }
            ),
            arrowEdge: .trailing
        ) {
            PipelineSubagentInspectorPopoverView(entry: entry)
        }
    }
}

/// Компактная `Equatable`-ячейка субагента с фиксированным Zero-Jump ховер-слотом.
private struct PipelineSubagentGridCellView: View, Equatable {
    private enum Tokens {
        static let cellHeight: CGFloat = 62
        static let railWidth: CGFloat = 28
        static let pinRotationDegrees: Double = 45
        static let hoverSlotSize: CGFloat = 22
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let entry: PipelineSubagentGridEntry
    let isDropTarget: Bool
    let isInspectorPresented: Bool
    let languageManager: LanguageManager
    let onInspect: () -> Void
    let onTogglePin: () -> Void
    let onStop: () -> Void
    let onSleep: () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.entry == rhs.entry
            && lhs.isDropTarget == rhs.isDropTarget
            && lhs.isInspectorPresented == rhs.isInspectorPresented
            && lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    private var borderColor: Color {
        if isDropTarget || isInspectorPresented {
            return theme.accentPrimary
        }
        return isHovered ? theme.borderHover : theme.borderSubtle
    }

    var body: some View {
        HStack(spacing: .zero) {
            leftRail
            DSDivider(axis: .vertical)

            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                topRow
                bottomRow
            }
            .padding(.horizontal, DSSpacing.sm)
            .padding(.vertical, DSSpacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, minHeight: Tokens.cellHeight, maxHeight: Tokens.cellHeight, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(isInspectorPresented ? theme.surfaceSelected : theme.surfaceElevated)
        )
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(
                    borderColor,
                    lineWidth: (isDropTarget || isInspectorPresented) ? DSStroke.focused : DSStroke.subtle
                )
        )
        .contentShape(.rect(cornerRadius: DSRadius.md))
        .onTapGesture(perform: onInspect)
        .pointingHandCursor()
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.subagentCard(entry.actorTag.code))
    }

    private var leftRail: some View {
        VStack(spacing: DSSpacing.xxs) {
            DSIconButton(
                systemImage: entry.isPinned ? AppSymbols.pinFilled : AppSymbols.pin,
                variant: .ghost,
                size: .compact,
                isActive: entry.isPinned,
                rotationDegrees: entry.isPinned ? Tokens.pinRotationDegrees : 0,
                accessibilityID: AppAccessibilityIDs.Orchestration.pipelineSubagentPinButton(entry.actorTag.code),
                action: onTogglePin
            )
            .help(AppStrings.Orchestration.pipelineSubagentPinTooltip(manager: languageManager))

            Image(systemName: AppSymbols.gripDots)
                .font(DSTypography.microBadge)
                .foregroundStyle(isHovered ? theme.textSecondary : theme.textMuted)
                .frame(maxHeight: .infinity)
        }
        .frame(width: Tokens.railWidth)
        .frame(maxHeight: .infinity)
        .padding(.vertical, DSSpacing.xxs)
        .background(theme.surfaceHover.opacity(DSOpacity.disabled))
    }

    private var topRow: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: entry.actorTag.bracketedBadge,
                tone: entry.lifecycleState == .working ? .accent : .neutral,
                isMonospaced: true
            )

            Spacer(minLength: .zero)

            DSActivityRing(isActive: entry.lifecycleState == .working, tone: .accent)

            hoverActionSlot
        }
    }

    private var bottomRow: some View {
        HStack(spacing: DSSpacing.xs) {
            Text(entry.displayName)
                .font(DSTypography.bodyMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: DSSpacing.xxs)

            Text(AppStrings.subagentStateTitle(entry.lifecycleState, manager: languageManager))
                .font(DSTypography.monoMicro)
                .foregroundStyle(statusColor)
                .lineLimit(1)
        }
    }

    private var hoverActionSlot: some View {
        Group {
            if isHovered && entry.lifecycleState == .working {
                DSIconButton(
                    systemImage: AppSymbols.stop,
                    variant: .ghost,
                    size: .compact,
                    tone: .danger,
                    accessibilityID: AppAccessibilityIDs.Orchestration.subagentStopButton,
                    action: onStop
                )
                .help(AppStrings.Orchestration.subagentStopButton(manager: languageManager))
            } else if isHovered && (entry.lifecycleState == .standby || entry.lifecycleState == .stopped) {
                DSIconButton(
                    systemImage: AppSymbols.memoryChip,
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Orchestration.subagentSleepButton,
                    action: onSleep
                )
                .help(AppStrings.Orchestration.pipelineSubagentSleepShort(manager: languageManager))
            } else {
                Color.clear
            }
        }
        .frame(width: Tokens.hoverSlotSize, height: Tokens.hoverSlotSize)
    }

    private var statusColor: Color {
        let tone = entry.lifecycleState.pipelineStatusTone
        return tone == .neutral ? theme.textMuted : theme.foregroundColor(for: tone)
    }
}
