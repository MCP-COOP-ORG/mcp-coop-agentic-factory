//
//  WorkspaceViewModel+AtMentions.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Расширение WorkspaceViewModel для оркестрации снимков каталога @-меншенов (At-Mentions),
//  доставки снимков во все сессии агентов и синхронизации локального каталога рабочей области (AC-1, AC-2 / SRP / DRY / Zero Magic)
//

import Foundation

// MARK: - Расширение WorkspaceViewModel для At-Mentions (AC-1, AC-2)

extension WorkspaceViewModel {
    /// Применяет актуальный снимок каталога @-меншенов, обновляя локальное состояние и раздавая его во все сессии агентов (`AC-1`, `AC-2`).
    public func applyAtMentionCatalogSnapshot(_ snapshot: AtMentionCatalogSnapshot) {
        self.atMentionCatalogSnapshot = snapshot
        for session in sessionsByAgent.values {
            session.promptComposerViewModel.atMentionCatalogSnapshot = snapshot
        }
    }

    /// Формирует актуальный снимок каталога на основе текущего состояния рабочей области и MCP-ресурсов (для автономных и тестовых сценариев).
    public func refreshAtMentionCatalogFromWorkspaceState() {
        let isGraphEnabled = (activeWorkspaceAuthority != nil)
        let graphSnapshot = isGraphEnabled ? contextGraphSnapshot : .empty

        let input = AtMentionCatalogInput(
            workspaceAuthority: activeWorkspaceAuthority,
            contextGraphMode: isGraphEnabled ? .enabled : .disabled,
            contextGraphSnapshot: graphSnapshot,
            changedFiles: [],
            unpushedCommits: [],
            sessionArtifacts: [],
            mcpResources: availableMCPResources,
            squadSpecs: systemHarnessProvider.declaredSquadSpecs
        )

        let snapshot = atMentionCatalogProvider.buildCatalogSnapshot(input: input)
        // Не перезаписываем более полный снимок с файлами от WorkspaceRuntimeCoordinator, если новый снимок пуст
        if atMentionCatalogSnapshot.allCandidates.isEmpty || !snapshot.allCandidates.isEmpty {
            applyAtMentionCatalogSnapshot(snapshot)
        }
    }
}
