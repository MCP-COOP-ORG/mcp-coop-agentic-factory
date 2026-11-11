//
//  WorkspaceRuntimeCoordinator+AtMentions.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Реактивная синхронизация снимка каталога At-Mentions с инспекторами и рабочей областью (SDD AC-1, AC-2 / Clean Architecture / @MainActor / Sendable)
//

import Foundation

@MainActor
extension WorkspaceRuntimeCoordinator {
    // MARK: - Пересчёт и реактивная доставка каталога At-Mentions (AC-1, AC-2)

    /// Пересчитывает актуальный снимок каталога @-меншенов по всем 7 контурам фабрики и уведомляет слушателей (`AC-1`, `AC-2`).
    public func recomputeAtMentionCatalogSnapshot() {
        let isGraphEnabled = (profileStore.contextGraphMode == .enabled)
        let graphSnapshot = isGraphEnabled ? activeContextGraph : .empty

        let mcpResources: [MCPDiscoveredResourceDescriptor] = mcpServerSnapshots.values.flatMap { snapshot in
            snapshot.discoveredResources
        }

        let input = AtMentionCatalogInput(
            workspaceAuthority: activeAuthority,
            contextGraphMode: profileStore.contextGraphMode,
            contextGraphSnapshot: graphSnapshot,
            changedFiles: activeSessionChangedFiles,
            unpushedCommits: activeSessionUnpushedCommits,
            sessionArtifacts: activeSessionArtifacts,
            mcpResources: mcpResources,
            squadSpecs: systemHarnessProvider.declaredSquadSpecs
        )

        let snapshot = atMentionCatalogService.buildCatalogSnapshot(input: input)
        self.atMentionCatalogSnapshot = snapshot
        onAtMentionCatalogDidChange?(snapshot)
    }
}
