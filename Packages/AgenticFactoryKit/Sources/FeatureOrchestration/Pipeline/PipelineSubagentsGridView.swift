// ABOUTME: FeatureOrchestration/Pipeline/PipelineSubagentsGridView.swift
// ROLE: Три фиксированные горизонтальные ленты департаментов субагентов (Research & Discovery, Engineering, QA & Audit).
// BOUNDARIES: Чистый SwiftUI-слой над OrchestrationStore.orderedSubagentEntries и статическими заблокированными слотами без дискового I/O.
// CONTEXT: Формирует 3 средние линии 5-ленточной карты-пульта Pipeline без вертикального скролла и с единым SSOT для Pin/D&D.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct PipelineSubagentStubDefinition {
    let index: Int
    let title: String
}

private struct PipelineSubagentRibbonItem: Identifiable {
    let id: String
    let actorTag: AgentActorTag
    let displayName: String
    let isPinned: Bool
    let isLocked: Bool
    let isWorking: Bool
    let statusText: String
    let statusTone: DSTone
    let realEntry: PipelineSubagentGridEntry?
}

/// Три фиксированные горизонтальные ленты департаментов субагентов карты Pipeline.
struct PipelineSubagentsGridView: View {
    @Environment(\.theme) private var theme

    private enum SubagentSlotIndex {
        static let explorer = 1
        static let implementer = 2
        static let reviewer = 3
        static let browser = 4
        static let architect = 5
        static let businessAnalyst = 6
        static let docs = 7
        static let backend = 8
        static let frontend = 9
        static let devOps = 10
        static let data = 11
        static let qa = 12
        static let security = 13
        static let perf = 14
    }

    private enum Tokens {
        static let discoveryRealIndices: Set<Int> = [SubagentSlotIndex.explorer, SubagentSlotIndex.browser]
        static let engineeringRealIndices: Set<Int> = [SubagentSlotIndex.implementer]
        static let qaRealIndices: Set<Int> = [SubagentSlotIndex.reviewer]

        static let discoveryStubs: [PipelineSubagentStubDefinition] = [
            .init(index: SubagentSlotIndex.architect, title: "Architect"),
            .init(index: SubagentSlotIndex.businessAnalyst, title: "Business Analyst"),
            .init(index: SubagentSlotIndex.docs, title: "Docs")
        ]
        static let engineeringStubs: [PipelineSubagentStubDefinition] = [
            .init(index: SubagentSlotIndex.backend, title: "Backend"),
            .init(index: SubagentSlotIndex.frontend, title: "Frontend"),
            .init(index: SubagentSlotIndex.devOps, title: "DevOps"),
            .init(index: SubagentSlotIndex.data, title: "Data")
        ]
        static let qaStubs: [PipelineSubagentStubDefinition] = [
            .init(index: SubagentSlotIndex.qa, title: "QA"),
            .init(index: SubagentSlotIndex.security, title: "Security"),
            .init(index: SubagentSlotIndex.perf, title: "Perf")
        ]
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var inspectedActorCode: String?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private func departmentItems(
        realIndices: Set<Int>,
        stubs: [PipelineSubagentStubDefinition]
    ) -> [PipelineSubagentRibbonItem] {
        let sleepTitle = AppStrings.subagentStateTitle(.sleeping, manager: languageManager)
        let realItems = orchestrationStore.orderedSubagentEntries
            .filter { entry in
                if case let .subAgent(index) = entry.actorTag {
                    return realIndices.contains(index)
                }
                return false
            }
            .map { entry in
                PipelineSubagentRibbonItem(
                    id: entry.actorTag.code,
                    actorTag: entry.actorTag,
                    displayName: entry.displayName,
                    isPinned: entry.isPinned,
                    isLocked: false,
                    isWorking: entry.lifecycleState == .working,
                    statusText: AppStrings.subagentStateTitle(entry.lifecycleState, manager: languageManager),
                    statusTone: entry.lifecycleState.pipelineStatusTone,
                    realEntry: entry
                )
            }
        let stubItems = stubs.map { def in
            let tag = AgentActorTag.subAgent(index: def.index)
            return PipelineSubagentRibbonItem(
                id: tag.code,
                actorTag: tag,
                displayName: def.title,
                isPinned: false,
                isLocked: true,
                isWorking: false,
                statusText: sleepTitle,
                statusTone: .neutral,
                realEntry: nil
            )
        }
        return realItems + stubItems
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            departmentRibbon(
                title: AppStrings.Orchestration.pipelineDepartmentDiscovery(manager: languageManager),
                systemImage: AppSymbols.search,
                realIndices: Tokens.discoveryRealIndices,
                stubs: Tokens.discoveryStubs
            )
            departmentRibbon(
                title: AppStrings.Orchestration.pipelineDepartmentEngineering(manager: languageManager),
                systemImage: AppSymbols.wrench,
                realIndices: Tokens.engineeringRealIndices,
                stubs: Tokens.engineeringStubs
            )
            departmentRibbon(
                title: AppStrings.Orchestration.pipelineDepartmentQAAudit(manager: languageManager),
                systemImage: AppSymbols.securityShield,
                realIndices: Tokens.qaRealIndices,
                stubs: Tokens.qaStubs
            )
        }
        .onChange(of: orchestrationStore.activeSessionID) { _, _ in
            inspectedActorCode = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.pipelineSubagentGrid)
    }

    private func departmentRibbon(
        title: String,
        systemImage: String,
        realIndices: Set<Int>,
        stubs: [PipelineSubagentStubDefinition]
    ) -> some View {
        let items = departmentItems(realIndices: realIndices, stubs: stubs)
        let allowsReorder = realIndices.count > 1
        return DSTileDeck(
            header: DSTileDeckHeader(
                title: title,
                systemImage: systemImage,
                countText: "\(items.count)",
                description: AppStrings.Orchestration.pipelineSubagentsDescription(manager: languageManager),
                addButtonTitle: nil
            ),
            items: items,
            behavior: DSTileDeckBehavior(
                showsPinDragRail: true,
                allowsReorder: allowsReorder,
                pinTooltip: AppStrings.Orchestration.pipelineSubagentPinTooltip(manager: languageManager),
                lockedTooltip: AppStrings.HarnessDeck.agentPinnedLockedTooltip(manager: languageManager),
                isPinned: \.isPinned,
                isLocked: \.isLocked,
                pinAccessibilityID: { AppAccessibilityIDs.Orchestration.pipelineSubagentPinButton($0.actorTag.code) },
                onTogglePin: { itemID in
                    guard let entry = orchestrationStore.orderedSubagentEntries.first(
                        where: { $0.actorTag.code == itemID }
                    ) else {
                        return
                    }
                    Task { await orchestrationStore.toggleSubagentPin(entry.actorTag) }
                },
                onReorder: allowsReorder ? { sourceID, targetID in
                    let entries = orchestrationStore.orderedSubagentEntries
                    guard let source = entries.first(where: { $0.actorTag.code == sourceID }),
                          let target = entries.first(where: { $0.actorTag.code == targetID }) else {
                        return
                    }
                    Task { await orchestrationStore.moveSubagent(source.actorTag, before: target.actorTag) }
                } : nil
            )
        ) { item in
            subagentTile(for: item)
        }
    }

    private func subagentTile(for item: PipelineSubagentRibbonItem) -> some View {
        let isInspectorPresented = inspectedActorCode == item.id && item.realEntry != nil
        return DSTile(
            size: .m,
            tone: .accent,
            isSelected: isInspectorPresented,
            onTap: item.realEntry != nil ? {
                inspectedActorCode = isInspectorPresented ? nil : item.id
            } : nil
        ) {
            DSTileContent(
                model: DSTileModel(
                    titleBadge: .monogram(
                        text: theme.actorAvatarLabel(for: item.actorTag),
                        tone: theme.tone(for: item.actorTag),
                        isActive: item.isWorking
                    ),
                    title: item.displayName,
                    trailingTop: .status(text: item.statusText, tone: item.statusTone),
                    isDimmed: item.realEntry == nil
                )
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.subagentCard(item.actorTag.code))
        .popover(
            isPresented: Binding(
                get: { inspectedActorCode == item.id && item.realEntry != nil },
                set: { isPresented in
                    if !isPresented, inspectedActorCode == item.id {
                        inspectedActorCode = nil
                    }
                }
            ),
            arrowEdge: .trailing
        ) {
            if let entry = item.realEntry {
                PipelineSubagentInspectorPopoverView(entry: entry)
            }
        }
    }
}
