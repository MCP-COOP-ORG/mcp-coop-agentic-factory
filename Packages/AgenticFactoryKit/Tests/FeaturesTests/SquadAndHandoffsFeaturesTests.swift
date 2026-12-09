// ABOUTME: FeaturesTests/SquadAndHandoffsFeaturesTests.swift
// ROLE: Тесты SwiftUI-представлений дерева отряда, пресета харнесса, чипов #H-N, плана отряда и фильтра хэндоффов.
// BOUNDARIES: @MainActor NSHostingView smoke-тесты без сетевых сервисов, дискового I/O и статических заглушек ролей.
// CONTEXT: Проверяет корректную инициализацию и раскладку Pipeline, Harness, Chat и Diagnostics на preview-сторах.

import AppKit
import DesignSystem
import Domain
@testable import FeatureChat
@testable import FeatureDiagnostics
@testable import FeatureOrchestration
@testable import FeatureSettings
import PresentationState
import SwiftUI
import Testing

@Suite("Squad Tree, Handoffs & Session Preset Features")
@MainActor
struct SquadAndHandoffsFeaturesTests {
    @Test
    func `PipelineSubagentsGridView renders live squad tree and empty state without stubs`() {
        let populatedOrchestration = OrchestrationStore(initialSnapshot: .previewSample)
        let chatSession = ChatSessionStore.previewMock()

        let populatedView = PipelineSubagentsGridView()
            .environment(populatedOrchestration)
            .environment(chatSession)
            .environment(LanguageManager.shared)

        let populatedHost = NSHostingView(rootView: populatedView)
        populatedHost.frame = NSRect(x: 0, y: 0, width: 760, height: 320)
        populatedHost.layoutSubtreeIfNeeded()
        #expect(populatedHost.fittingSize.width >= 0)
        #expect(populatedOrchestration.pipelineAgentTree(handoffChips: chatSession.activeHandoffChips)
            .hasNonRootHiredAgents)

        let emptyOrchestration = OrchestrationStore(initialSnapshot: .empty)
        let emptyView = PipelineSubagentsGridView()
            .environment(emptyOrchestration)
            .environment(ChatSessionStore(initialSnapshot: .empty))
            .environment(LanguageManager.shared)

        let emptyHost = NSHostingView(rootView: emptyView)
        emptyHost.frame = NSRect(x: 0, y: 0, width: 760, height: 220)
        emptyHost.layoutSubtreeIfNeeded()
        #expect(emptyHost.fittingSize.width >= 0)
        #expect(!emptyOrchestration.pipelineAgentTree().hasNonRootHiredAgents)
    }

    @Test
    func `HarnessAgentsRibbonView renders clean agent tiles`() {
        let orchestrationStore = OrchestrationStore(initialSnapshot: .previewSample)
        let view = HarnessAgentsRibbonView()
            .environment(orchestrationStore)
            .environment(LanguageManager.shared)

        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 980, height: 420)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 0)
        #expect(!orchestrationStore.orderedHarnessAgents.isEmpty)
    }

    @Test
    func `ChatHandoffEnvelopePopoverView and ChatSquadPlanRosterBarView render cleanly`() {
        let diagnosticsStore = DiagnosticsStore.previewMock()
        let chip = PresentationPreviewSeeds.sampleHandoffChips[0]

        let popover = ChatHandoffEnvelopePopoverView(
            chip: chip,
            sessionID: PresentationPreviewSeeds.projectSessionID,
            languageManager: .shared
        )
        .environment(diagnosticsStore)

        let popoverHost = NSHostingView(rootView: popover)
        popoverHost.frame = NSRect(x: 0, y: 0, width: 360, height: 260)
        popoverHost.layoutSubtreeIfNeeded()
        #expect(popoverHost.fittingSize.width >= 0)

        let rosterBar = ChatSquadPlanRosterBarView(
            roster: PresentationPreviewSeeds.sampleSquadPlanRoster,
            languageManager: .shared
        )

        let rosterHost = NSHostingView(rootView: rosterBar)
        rosterHost.frame = NSRect(x: 0, y: 0, width: 640, height: 120)
        rosterHost.layoutSubtreeIfNeeded()
        #expect(rosterHost.fittingSize.width >= 0)
    }

    @Test
    func `DiagnosticsArtifactsWidget supports handoff filter and renders cleanly`() {
        let diagnosticsStore = DiagnosticsStore.previewMock()
        diagnosticsStore.setArtifactKindFilter(.handoff)
        diagnosticsStore.upsertHandoffChipArtifact(PresentationPreviewSeeds.sampleHandoffChips[0])

        let widget = DiagnosticsArtifactsWidget()
            .environment(diagnosticsStore)
            .environment(LanguageManager.shared)

        let host = NSHostingView(rootView: widget)
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 480)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 0)
        #expect(diagnosticsStore.selectedArtifactKindFilter == .handoff)
    }

    @Test
    func `ProjectSettingsSectionView renders delegation depth control`() {
        let projectsStore = ProjectsStore.previewMock()
        let projectID = ProjectsCatalogSnapshot.previewSample.projects[0].id
        let view = ProjectSettingsSectionView(projectID: projectID)
            .environment(projectsStore)
            .environment(LanguageManager.shared)

        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 640, height: 480)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 0)
        #expect(projectsStore.projects.first?.maxDelegationDepth == AgentToolTokens.defaultMaxDelegationDepth)
    }
}
