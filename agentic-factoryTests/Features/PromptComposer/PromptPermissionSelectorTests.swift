//
//  PromptPermissionSelectorTests.swift
//  agentic-factoryTests
//  Features/PromptComposer
//  Модульные SDD-тесты синхронизации локального режима разрешений между WorkspaceViewModel и PromptComposerViewModel, персистентности в SessionWorkspaceSnapshot и маршрутизации резолюции баннера эскалации (con-runtime-local-permissions AC-1, AC-7, AC-8)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@MainActor
@Suite("PromptPermissionSelector & Workspace Escalation Resolution Tests (AC-1, AC-7, AC-8)")
struct PromptPermissionSelectorTests {
    @Test("AC-1 & AC-8: Synchronizes localPermissionMode across WorkspaceViewModel and all agent PromptComposerViewModels and emits selection callback")
    func synchronizesPermissionModeBetweenWorkspaceAndPromptComposer() {
        let workspaceVM = WorkspaceViewModel()
        var recordedModes: [AgentLocalPermissionMode] = []
        workspaceVM.onSelectLocalPermissionMode = { mode in
            recordedModes.append(mode)
        }

        #expect(workspaceVM.localPermissionMode == .defaultMode)
        #expect(workspaceVM.activePromptComposerViewModel.localPermissionMode == .defaultMode)

        // Выбор из поповера пилюли в активном PromptComposerViewModel обновляет весь WorkspaceViewModel
        workspaceVM.activePromptComposerViewModel.selectLocalPermissionMode(.autoApprove)
        #expect(workspaceVM.localPermissionMode == .autoApprove)
        #expect(recordedModes == [.autoApprove])

        for agent in workspaceVM.availableAgents {
            workspaceVM.selectAgent(agent)
            #expect(workspaceVM.activePromptComposerViewModel.localPermissionMode == .autoApprove)
        }

        // Прямая синхронизация из координатора обновляет UI без повторного срабатывания пользовательского колбэка
        workspaceVM.applyLocalPermissionMode(.turbo)
        #expect(workspaceVM.localPermissionMode == .turbo)
        #expect(workspaceVM.activePromptComposerViewModel.localPermissionMode == .turbo)
        #expect(recordedModes == [.autoApprove])
    }

    @Test("AC-1 & AC-8: Serializes and restores localPermissionMode through SessionWorkspaceSnapshot with .defaultMode fallback")
    func persistsAndRestoresPermissionModeInWorkspaceSnapshot() throws {
        let sourceVM = WorkspaceViewModel()
        sourceVM.selectLocalPermissionMode(.requestReview)

        let snapshot = sourceVM.makeWorkspaceSnapshot()
        #expect(snapshot.localPermissionMode == .requestReview)

        let encoded = try JSONEncoder().encode(snapshot)
        let decodedSnapshot = try JSONDecoder().decode(SessionWorkspaceSnapshot.self, from: encoded)

        let restoredVM = WorkspaceViewModel()
        restoredVM.applyWorkspaceSnapshot(decodedSnapshot)
        #expect(restoredVM.localPermissionMode == .requestReview)
        #expect(restoredVM.activePromptComposerViewModel.localPermissionMode == .requestReview)

        // При сбросе на чистую сессию (nil) возвращается .defaultMode
        restoredVM.applyWorkspaceSnapshot(nil)
        #expect(restoredVM.localPermissionMode == .defaultMode)
        #expect(restoredVM.activePromptComposerViewModel.localPermissionMode == .defaultMode)
    }

    @Test("AC-7 & AC-8: Exposes canAllowEscalationForProject only for non-Scratch project sessions and forwards AgentEscalationResolution")
    func gatesAllowForProjectByWorkspaceModeAndForwardsEscalationResolution() {
        let workspaceVM = WorkspaceViewModel()
        #expect(!workspaceVM.canAllowEscalationForProject)

        let scratchSessionID = UUID()
        let scratchURL = URL(fileURLWithPath: "/tmp/mcp-coop-scratch-\(scratchSessionID.uuidString)", isDirectory: true)
        let scratchAuthority = WorkspaceAuthority(
            sessionID: scratchSessionID,
            mode: .scratch(sessionID: scratchSessionID),
            rootDirectoryURL: scratchURL
        )
        workspaceVM.applyCheckoutAuthority(scratchAuthority)
        #expect(!workspaceVM.canAllowEscalationForProject)

        let projectURL = URL(fileURLWithPath: "/Users/developer/Workspaces/BoundProject", isDirectory: true)
        let projectAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectURL.path),
            rootDirectoryURL: projectURL
        )
        workspaceVM.applyCheckoutAuthority(projectAuthority)
        #expect(workspaceVM.canAllowEscalationForProject)

        // Проверяем доставку типизированной резолюции .allowForProject и очистку активного баннера
        let domainRequest = MCPUserEscalationRequest(
            serverID: LocalPermissionTokens.networkEscalationServerID,
            serverTitle: LocalPermissionTokens.networkEscalationTitle,
            kind: .networkDomainConfirmation(domain: "api.github.com", port: 443)
        )
        workspaceVM.applyMCPEscalationRequest(domainRequest)
        #expect(workspaceVM.activeMCPEscalationRequest == domainRequest)

        var capturedResolution: AgentEscalationResolution?
        workspaceVM.onResolveEscalationResolution = { resolution in
            capturedResolution = resolution
        }

        workspaceVM.resolveEscalation(resolution: .allowForProject)
        #expect(workspaceVM.activeMCPEscalationRequest == nil)
        #expect(capturedResolution == .allowForProject)
    }
}
