// ABOUTME: FeatureOrchestration/Pipeline/PipelineSubagentsGridView.swift
// ROLE: Три фиксированные горизонтальные ленты департаментов субагентов (Research & Discovery, Engineering, QA & Audit).
// BOUNDARIES: Чистый SwiftUI-слой над OrchestrationStore.orderedSubagentEntries и статическими заблокированными слотами без дискового I/O.
// CONTEXT: Формирует 3 средние линии 5-ленточной карты-пульта Pipeline без вертикального скролла и с единым SSOT для Pin/D&D.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private struct PipelineSubagentStubDefinition {
    let roleSlug: String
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

    private enum SubagentRoleSlug {
        static let explorer = "explorer"
        static let implementer = "implementer"
        static let reviewer = "reviewer"
        static let browser = "browser"
        static let architect = "architect"
        static let businessAnalyst = "business_analyst"
        static let docs = "docs"
        static let backend = "backend"
        static let frontend = "frontend"
        static let devOps = "devops"
        static let data = "data"
        static let qa = "qa"
        static let security = "security"
        static let perf = "perf"
    }

    private enum Tokens {
        static let discoveryRoleSlugs: Set<String> = [
            SubagentRoleSlug.explorer,
            SubagentRoleSlug.browser,
            SubagentRoleSlug.architect,
            SubagentRoleSlug.businessAnalyst,
            SubagentRoleSlug.docs
        ]
        static let engineeringRoleSlugs: Set<String> = [
            SubagentRoleSlug.implementer,
            SubagentRoleSlug.backend,
            SubagentRoleSlug.frontend,
            SubagentRoleSlug.devOps,
            SubagentRoleSlug.data
        ]
        static let qaRoleSlugs: Set<String> = [
            SubagentRoleSlug.reviewer,
            SubagentRoleSlug.qa,
            SubagentRoleSlug.security,
            SubagentRoleSlug.perf
        ]

        static let discoveryStubs: [PipelineSubagentStubDefinition] = [
            .init(roleSlug: SubagentRoleSlug.architect, title: "Architect"),
            .init(roleSlug: SubagentRoleSlug.businessAnalyst, title: "Business Analyst"),
            .init(roleSlug: SubagentRoleSlug.docs, title: "Docs")
        ]
        static let engineeringStubs: [PipelineSubagentStubDefinition] = [
            .init(roleSlug: SubagentRoleSlug.backend, title: "Backend"),
            .init(roleSlug: SubagentRoleSlug.frontend, title: "Frontend"),
            .init(roleSlug: SubagentRoleSlug.devOps, title: "DevOps"),
            .init(roleSlug: SubagentRoleSlug.data, title: "Data")
        ]
        static let qaStubs: [PipelineSubagentStubDefinition] = [
            .init(roleSlug: SubagentRoleSlug.qa, title: "QA"),
            .init(roleSlug: SubagentRoleSlug.security, title: "Security"),
            .init(roleSlug: SubagentRoleSlug.perf, title: "Perf")
        ]
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var inspectedActorCode: String?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private func departmentItems(
        roleSlugs: Set<String>,
        stubs: [PipelineSubagentStubDefinition]
    ) -> [PipelineSubagentRibbonItem] {
        let sleepTitle = AppStrings.subagentStateTitle(.sleeping, manager: languageManager)
        let realItems = orchestrationStore.orderedSubagentEntries
            .filter { !$0.actorTag.isDefaultRoot && roleSlugs.contains($0.actorTag.roleSlug) }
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
        let existingSlugs = Set(realItems.map(\.actorTag.roleSlug))
        let stubItems = stubs
            .filter { !existingSlugs.contains($0.roleSlug) }
            .map { def in
                let tag = AgentInstanceID(roleSlug: def.roleSlug)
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
                roleSlugs: Tokens.discoveryRoleSlugs,
                stubs: Tokens.discoveryStubs
            )
            departmentRibbon(
                title: AppStrings.Orchestration.pipelineDepartmentEngineering(manager: languageManager),
                systemImage: AppSymbols.wrench,
                roleSlugs: Tokens.engineeringRoleSlugs,
                stubs: Tokens.engineeringStubs
            )
            departmentRibbon(
                title: AppStrings.Orchestration.pipelineDepartmentQAAudit(manager: languageManager),
                systemImage: AppSymbols.securityShield,
                roleSlugs: Tokens.qaRoleSlugs,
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
        roleSlugs: Set<String>,
        stubs: [PipelineSubagentStubDefinition]
    ) -> some View {
        let items = departmentItems(roleSlugs: roleSlugs, stubs: stubs)
        let allowsReorder = items.filter { $0.realEntry != nil }.count > 1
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
