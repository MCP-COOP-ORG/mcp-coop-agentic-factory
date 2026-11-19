// ABOUTME: FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift
// ROLE: Виджет карантинных артефактов с иконочным фильтром категорий, меню сортировки/акторов и действиями Finder/удаления.
// BOUNDARIES: Чистый SwiftUI-виджет поверх DiagnosticsStore и DesignSystem; без прямых вызовов FileManager или NSWorkspace.
// CONTEXT: Модуль FeatureDiagnostics (Artifacts) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Отображает сгруппированные артефакты с иконочной фильтрацией по категориям и меню сортировки.
package struct DiagnosticsArtifactsWidget: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var collapsedKinds: Set<AgentArtifactKind> = []

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var kindFilterItems: [DSIconFilterItem<AgentArtifactKind>] {
        AgentArtifactKind.allCases.map { kind in
            DSIconFilterItem(
                id: kind,
                systemImage: symbol(for: kind),
                tooltip: AppStrings.artifactKindTitle(kind, manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsKindFilter(kind.rawValue)
            )
        }
    }

    package var body: some View {
        DiagnosticsSidebarScaffold(
            rootAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsRoot,
            errorBannerTitle: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
            errorMessage: diagnosticsStore.lastErrorMessage,
            errorBannerAccessibilityID: nil,
            onDismissError: {
                diagnosticsStore.dismissError()
            },
            isEmpty: diagnosticsStore.artifactCategoryGroups.isEmpty,
            emptySymbol: AppSymbols.artifactsEmpty,
            emptyTitle: AppStrings.Diagnostics.artifactsEmptyTitle(manager: languageManager),
            emptySubtitle: AppStrings.Diagnostics.artifactsEmptySubtitle(manager: languageManager),
            header: {
                filterHeaderRow
            },
            content: {
                ForEach(diagnosticsStore.artifactCategoryGroups) { group in
                    artifactGroupSection(group)
                }
            }
        )
    }

    private var filterHeaderRow: some View {
        @Bindable var store = diagnosticsStore

        return HStack(spacing: DSSpacing.xs) {
            DSIconFilterBar(
                allSystemImage: AppSymbols.artifactsAll,
                allTooltip: AppStrings.Diagnostics.allTooltip(manager: languageManager),
                allAccessibilityID: AppAccessibilityIDs.Diagnostics.artifactsKindFilterAll,
                items: kindFilterItems,
                selection: $store.selectedArtifactKindFilter
            )

            Spacer(minLength: 0)

            DSIconMenuButton(
                systemImage: AppSymbols.actorFilter,
                tooltip: AppStrings.Diagnostics.artifactsFilterTooltip(manager: languageManager),
                variant: .chromeless,
                iconSize: DSControlMetrics.barIconSize,
                isActive: diagnosticsStore.selectedArtifactActorFilter != nil
                    || diagnosticsStore.artifactSortOrder != .newest,
                accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsFilterMenuButton
            ) {
                DSMenuOptionButton(
                    title: AppStrings.Diagnostics.artifactsSortNewest(manager: languageManager),
                    isSelected: diagnosticsStore.artifactSortOrder == .newest
                ) {
                    diagnosticsStore.artifactSortOrder = .newest
                }

                DSMenuOptionButton(
                    title: AppStrings.Diagnostics.artifactsSortName(manager: languageManager),
                    isSelected: diagnosticsStore.artifactSortOrder == .name
                ) {
                    diagnosticsStore.artifactSortOrder = .name
                }

                Divider()

                DiagnosticsActorFilterMenuSection(
                    selectedActor: $store.selectedArtifactActorFilter,
                    languageManager: languageManager
                )
            }
        }
    }

    private func symbol(for kind: AgentArtifactKind) -> String {
        switch kind {
        case .plan: AppSymbols.artifactPlan
        case .walkthrough: AppSymbols.artifactWalkthrough
        case .image: AppSymbols.artifactImage
        case .attachment: AppSymbols.paperclip
        }
    }

    private func artifactGroupSection(_ group: AgentArtifactCategoryGroup) -> some View {
        let isExpanded = !collapsedKinds.contains(group.kind)
        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            DSTreeRow(
                title: AppStrings.artifactKindTitle(group.kind, manager: languageManager),
                systemImage: AppSymbols.folder,
                indentLevel: 0,
                isExpandable: true,
                isExpanded: isExpanded,
                badgeText: "\(group.items.count)",
                tone: .neutral,
                accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsGroupRow(group.kind.rawValue),
                onToggleExpand: {
                    if isExpanded {
                        collapsedKinds.insert(group.kind)
                    } else {
                        collapsedKinds.remove(group.kind)
                    }
                },
                onSelect: {
                    if isExpanded {
                        collapsedKinds.insert(group.kind)
                    } else {
                        collapsedKinds.remove(group.kind)
                    }
                }
            )

            if isExpanded {
                ForEach(group.items) { item in
                    artifactItemRow(item)
                }
            }
        }
    }

    private func artifactItemRow(_ item: AgentArtifactItem) -> some View {
        let sizeText = ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file)
        let subtitle = "\(AppStrings.actorBadge(item.actorTag)) · \(sizeText)"
        let securityBadge = item.sha256Hex != nil
            ? AppStrings.Diagnostics.artifactsSecurityBadge(manager: languageManager)
            : nil

        return DSTreeRow(
            title: item.fileName,
            subtitle: subtitle,
            systemImage: AppSymbols.document,
            indentLevel: 1,
            badgeText: securityBadge,
            tone: item.sha256Hex != nil ? .warning : .neutral,
            accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsItemRow(item.fileName),
            onSelect: {
                Task {
                    await diagnosticsStore.revealArtifactInFinder(item)
                }
            }
        ) {
            HStack(spacing: DSSpacing.xxs) {
                DSIconButton(
                    systemImage: AppSymbols.folder,
                    tooltip: AppStrings.Diagnostics.artifactsRevealTooltip(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsRevealButton(item.fileName)
                ) {
                    Task {
                        await diagnosticsStore.revealArtifactInFinder(item)
                    }
                }

                DSIconButton(
                    systemImage: AppSymbols.trash,
                    tooltip: AppStrings.Diagnostics.artifactsDeleteTooltip(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsDeleteButton(item.fileName)
                ) {
                    Task {
                        await diagnosticsStore.deleteArtifact(item)
                    }
                }
            }
        }
        .optionalHelp(item.fullTooltipText)
    }
}
