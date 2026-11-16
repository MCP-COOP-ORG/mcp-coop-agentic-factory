// ABOUTME: FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift
// ROLE: Position-independent quarantined artifacts widget with category filters, 2pt header divider, and Finder/Delete actions.
// BOUNDARIES: Pure SwiftUI view reading DiagnosticsStore; zero direct FileManager or NSWorkspace calls.
// CONTEXT: Модуль FeatureDiagnostics (Artifacts) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

/// Displays grouped quarantined artifacts with category filtering and Finder/delete actions.
package struct DiagnosticsArtifactsWidget: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var collapsedKinds: Set<AgentArtifactKind> = []

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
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
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                DSChip(
                    text: AppStrings.Diagnostics.allTitle(manager: languageManager),
                    tone: diagnosticsStore.selectedArtifactKindFilter == nil ? .accent : .neutral,
                    accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsKindFilterAll,
                    onTap: {
                        diagnosticsStore.selectedArtifactKindFilter = nil
                    }
                )
                .optionalHelp(AppStrings.Diagnostics.allTooltip(manager: languageManager))

                ForEach(AgentArtifactKind.allCases) { kind in
                    let isSelected = diagnosticsStore.selectedArtifactKindFilter == kind
                    DSChip(
                        text: AppStrings.artifactKindTitle(kind, manager: languageManager),
                        tone: isSelected ? .accent : .neutral,
                        accessibilityID: AppAccessibilityIDs.Diagnostics.artifactsKindFilter(kind.rawValue),
                        onTap: {
                            diagnosticsStore.selectedArtifactKindFilter = isSelected ? nil : kind
                        }
                    )
                }
            }
            .padding(.horizontal, DSSpacing.md)
            .padding(.vertical, DSSpacing.sm)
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
