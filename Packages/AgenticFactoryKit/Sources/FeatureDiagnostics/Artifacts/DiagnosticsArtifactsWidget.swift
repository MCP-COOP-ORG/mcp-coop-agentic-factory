// ABOUTME: FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift
// ROLE: Виджет карантинных артефактов с иконочным фильтром категорий, меню сортировки/акторов, подсветкой расширений и подтверждением удаления.
// BOUNDARIES: Чистый SwiftUI-виджет поверх DiagnosticsStore и DesignSystem; без прямых вызовов FileManager, AppKit или NSWorkspace.
// CONTEXT: Встраивается во вкладку артефактов диагностической панели рабочей области для безопасного управления результатами работы агентов.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Отображает сгруппированные артефакты с иконочной фильтрацией по категориям, меню сортировки и подтверждением
/// удаления.
package struct DiagnosticsArtifactsWidget: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.controlActiveState) private var controlActiveState

    @State private var collapsedKinds: Set<AgentArtifactKind> = []
    @State private var inspectedHandoffItemID: UUID?

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var kindFilterItems: [DSIconFilterItem<AgentArtifactKind>] {
        AgentArtifactKind.allCases.map { kind in
            DSIconFilterItem(
                id: kind,
                systemImage: symbol(for: kind),
                tooltip: kind == .handoff
                    ? AppStrings.SquadHandoffs.diagnosticsHandoffsFilter(manager: languageManager)
                    : AppStrings.artifactKindTitle(kind, manager: languageManager),
                accessibilityID: kind == .handoff
                    ? AppAccessibilityIDs.Diagnostics.diagnosticsArtifactsHandoffsFilter
                    : AppAccessibilityIDs.Diagnostics.artifactsKindFilter(kind.rawValue)
            )
        }
    }

    package var body: some View {
        let categoryGroups = diagnosticsStore.artifactCategoryGroups

        DiagnosticsSidebarScaffold(
            rootAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsRoot,
            errorBannerTitle: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
            errorMessage: diagnosticsStore.lastErrorMessage,
            errorBannerAccessibilityID: nil,
            onDismissError: {
                diagnosticsStore.dismissError()
            },
            isEmpty: categoryGroups.isEmpty,
            emptySymbol: AppSymbols.artifactsEmpty,
            emptyTitle: AppStrings.Diagnostics.artifactsEmptyTitle(manager: languageManager),
            emptySubtitle: AppStrings.Diagnostics.artifactsEmptySubtitle(manager: languageManager),
            header: {
                filterHeaderRow
            },
            content: {
                ForEach(categoryGroups) { group in
                    artifactGroupSection(group)
                }
            }
        )
        .task {
            await refreshActiveDiagnostics()
        }
        .onChange(of: controlActiveState) { _, newState in
            guard newState == .key else { return }
            Task {
                await refreshActiveDiagnostics()
            }
        }
    }

    private func refreshActiveDiagnostics() async {
        guard let sessionID = diagnosticsStore.activeSessionID else { return }
        await diagnosticsStore.loadDiagnostics(sessionID: sessionID)
    }

    private var filterHeaderRow: some View {
        let kindBinding = Binding(
            get: { diagnosticsStore.selectedArtifactKindFilter },
            set: { diagnosticsStore.setArtifactKindFilter($0) }
        )
        let actorBinding = Binding(
            get: { diagnosticsStore.selectedArtifactActorFilter },
            set: { diagnosticsStore.setArtifactActorFilter($0) }
        )

        return HStack(spacing: DSSpacing.xs) {
            DSIconFilterBar(
                allSystemImage: AppSymbols.artifactsAll,
                allTooltip: AppStrings.Diagnostics.allTooltip(manager: languageManager),
                allAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsKindFilterAll,
                items: kindFilterItems,
                selection: kindBinding
            )

            Spacer(minLength: 0)

            Menu {
                DSMenuOptionButton(
                    title: AppStrings.Diagnostics.artifactsSortNewest(manager: languageManager),
                    isSelected: diagnosticsStore.artifactSortOrder == .newest
                ) {
                    diagnosticsStore.setArtifactSortOrder(.newest)
                }

                DSMenuOptionButton(
                    title: AppStrings.Diagnostics.artifactsSortName(manager: languageManager),
                    isSelected: diagnosticsStore.artifactSortOrder == .name
                ) {
                    diagnosticsStore.setArtifactSortOrder(.name)
                }

                Divider()

                DiagnosticsActorFilterMenuSection(
                    selectedActor: actorBinding,
                    availableActors: diagnosticsStore.availableArtifactActors,
                    languageManager: languageManager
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
                    isActive: diagnosticsStore.selectedArtifactActorFilter != nil
                        || diagnosticsStore.artifactSortOrder != .newest,
                    tooltip: AppStrings.Diagnostics.artifactsFilterTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.artifactsFilterMenuButton)
        }
    }

    private func artifactGroupSection(_ group: AgentArtifactCategoryGroup) -> some View {
        let isExpanded = !collapsedKinds.contains(group.kind)
        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            DSTreeRow(
                title: AppStrings.artifactKindTitle(group.kind, manager: languageManager),
                systemImage: symbol(for: group.kind),
                indentLevel: 0,
                isExpandable: true,
                isExpanded: isExpanded,
                badgeText: "\(group.items.count)",
                tone: .neutral,
                accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsGroupRow(group.kind.rawValue),
                onToggleExpand: {
                    toggleKind(group.kind, isExpanded: isExpanded)
                },
                onSelect: {
                    toggleKind(group.kind, isExpanded: isExpanded)
                }
            )

            if isExpanded {
                ForEach(group.items) { item in
                    artifactRowWithHandoffPopover(item)
                }
            }
        }
    }

    private func artifactRowWithHandoffPopover(_ item: AgentArtifactItem) -> some View {
        let parsedHandoffID = handoffID(for: item)
        return ArtifactItemRowView(
            item: item,
            languageManager: languageManager,
            onPrimaryAction: {
                if parsedHandoffID != nil {
                    inspectedHandoffItemID = inspectedHandoffItemID == item.id ? nil : item.id
                } else {
                    Task {
                        await diagnosticsStore.revealArtifactInFinder(item)
                    }
                }
            },
            onReveal: {
                Task {
                    await diagnosticsStore.revealArtifactInFinder(item)
                }
            },
            onDelete: {
                Task {
                    await diagnosticsStore.deleteArtifact(item)
                }
            }
        )
        .popover(
            isPresented: Binding(
                get: { inspectedHandoffItemID == item.id && parsedHandoffID != nil },
                set: { isPresented in
                    if !isPresented, inspectedHandoffItemID == item.id {
                        inspectedHandoffItemID = nil
                    }
                }
            ),
            arrowEdge: .leading
        ) {
            if let parsedHandoffID {
                DiagnosticsHandoffEnvelopePopoverView(
                    handoffID: parsedHandoffID,
                    languageManager: languageManager
                )
            }
        }
    }

    private func handoffID(for item: AgentArtifactItem) -> HandoffID? {
        guard item.kind == .handoff else { return nil }
        let stem = (item.fileName as NSString).deletingPathExtension
        return HandoffID(rawValue: stem)
    }

    private func toggleKind(_ kind: AgentArtifactKind, isExpanded: Bool) {
        if isExpanded {
            collapsedKinds.insert(kind)
        } else {
            collapsedKinds.remove(kind)
        }
    }

    private func symbol(for kind: AgentArtifactKind) -> String {
        switch kind {
        case .plan: AppSymbols.artifactPlan
        case .walkthrough: AppSymbols.artifactWalkthrough
        case .handoff: AppSymbols.artifactHandoff
        case .image: AppSymbols.artifactImage
        case .attachment: AppSymbols.paperclip
        }
    }
}

private struct ArtifactItemRowView: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let item: AgentArtifactItem
    let languageManager: LanguageManager
    let formattedSubtitle: String
    let onPrimaryAction: () -> Void
    let onReveal: () -> Void
    let onDelete: () -> Void

    init(
        item: AgentArtifactItem,
        languageManager: LanguageManager,
        onPrimaryAction: @escaping () -> Void,
        onReveal: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.item = item
        self.languageManager = languageManager
        let sizeText = ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file)
        self.formattedSubtitle = "\(AppStrings.actorBadge(item.actorTag)) · \(sizeText)"
        self.onPrimaryAction = onPrimaryAction
        self.onReveal = onReveal
        self.onDelete = onDelete
    }

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            revealButton
            revealIconButton
            deleteConfirmButton
        }
        .padding(.vertical, DSSpacing.xxs)
        .padding(.leading, DSControlMetrics.treeIndentStep)
        .frame(minHeight: DSControlMetrics.treeRowHeight)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(isHovered ? theme.surfaceHover : .clear)
        )
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .optionalHelp(item.fullTooltipText)
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.artifactsItemRow(item.fileName))
    }

    private var revealButton: some View {
        Button(action: onPrimaryAction) {
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: AppSymbols.document)
                    .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)

                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    DSFileNameLabel(
                        fileName: item.fileName,
                        baseColor: isHovered ? theme.textPrimary : theme.textSecondary
                    )
                    .font(DSTypography.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)

                    Text(formattedSubtitle)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: DSSpacing.xs)

                if item.sha256Hex != nil {
                    DSBadge(
                        text: AppStrings.Diagnostics.artifactsSecurityBadge(manager: languageManager),
                        tone: .warning
                    )
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
    }

    private var revealIconButton: some View {
        Button(action: onReveal) {
            DSButtonLabel(leadingSymbol: AppSymbols.revealInFinder)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.Diagnostics.artifactsRevealTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.artifactsRevealButton(item.fileName))
    }

    private var deleteConfirmButton: some View {
        DSDestructiveConfirmIconButton(
            systemImage: AppSymbols.trash,
            tooltip: AppStrings.Diagnostics.artifactsDeleteTooltip(manager: languageManager),
            confirmTitle: AppStrings.Diagnostics.artifactsDeleteConfirmTitle(manager: languageManager),
            confirmMessage: AppStrings.Diagnostics.artifactsDeleteConfirmMessage(
                item.fileName,
                manager: languageManager
            ),
            confirmActionTitle: AppStrings.Diagnostics.artifactsDeleteConfirmAction(manager: languageManager),
            cancelTitle: AppStrings.Diagnostics.artifactsDeleteCancelAction(manager: languageManager),
            buttonAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsDeleteButton(item.fileName),
            popoverAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsDeleteConfirmPopover(item.fileName),
            confirmAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsDeleteConfirmButton(item.fileName),
            cancelAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsDeleteCancelButton(item.fileName),
            onConfirm: onDelete
        )
    }
}

private struct DiagnosticsHandoffEnvelopePopoverView: View {
    @Environment(\.theme) private var theme
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @State private var isLoading = false

    let handoffID: HandoffID
    let languageManager: LanguageManager

    private var loadedEnvelope: HandoffEnvelope? {
        diagnosticsStore.loadedHandoffEnvelopesByID[handoffID]
    }

    var body: some View {
        DSPopoverContainer(
            width: DSControlMetrics.popoverInspectorWidth,
            spacing: DSSpacing.sm,
            surface: .nativeGlass
        ) {
            DSPopoverHeader(
                systemImage: AppSymbols.handoffEnvelope,
                title: handoffID.displayTag,
                subtitle: loadedEnvelope?.headline,
                tone: envelopeTone
            ) {
                if let envelope = loadedEnvelope {
                    DSBadge(
                        text: AppStrings.SquadHandoffs.handoffOutcomeStatus(
                            envelope.status,
                            manager: languageManager
                        ),
                        tone: envelopeTone
                    )
                }
            }

            if let envelope = loadedEnvelope {
                Text(envelope.summary)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isLoading {
                HStack(spacing: DSSpacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                    Text(AppStrings.SquadHandoffs.chipBodyLoading(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            } else {
                Text(AppStrings.SquadHandoffs.chipBodyUnavailable(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
            }
        }
        .task(id: handoffID) {
            isLoading = true
            defer { isLoading = false }
            await diagnosticsStore.loadHandoffEnvelopeIfNeeded(
                handoffID: handoffID,
                sessionID: diagnosticsStore.activeSessionID
            )
        }
    }

    private var envelopeTone: DSTone {
        switch loadedEnvelope?.status {
        case .completed: .success
        case .partial: .warning
        case .architecturalBlocker: .danger
        case nil: .info
        }
    }
}
