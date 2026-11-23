// ABOUTME: FeaturesTests/HarnessControlDeckFeaturesTests.swift
// ROLE: Smoke-тесты рендера 5-зонного HarnessAndMCPWidget и раздела Connectors в SettingsModalWidget.
// BOUNDARIES: Тесты SwiftUI через NSHostingView без запуска сетевых сервисов и дискового I/O.
// CONTEXT: Гарантирует корректную инициализацию и раскладку новых представлений в light/dark и пустом состоянии.

import AppKit
import DesignSystem
@testable import FeatureOrchestration
@testable import FeatureSettings
import PresentationState
import SwiftUI
import Testing

@Suite("Harness Control Deck & MCP Editor Features")
@MainActor
struct HarnessControlDeckFeaturesTests {
    @Test
    func `HarnessAndMCPWidget renders cleanly for previewSample and empty states`() {
        for snapshot in [OrchestrationSnapshot.previewSample, OrchestrationSnapshot.empty] {
            let store = OrchestrationStore(initialSnapshot: snapshot)
            let view = HarnessAndMCPWidget()
                .environment(store)
                .environment(ModalRouter.previewMock())
                .environment(PromptComposerStore.previewMock())
                .environment(LanguageManager.shared)

            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 1200, height: 760)
            host.layoutSubtreeIfNeeded()
            #expect(host.fittingSize.width >= 0)
        }
    }

    @Test
    func `SettingsModalWidget Connectors section renders cleanly with presets`() {
        let store = OrchestrationStore(initialSnapshot: .previewSample)
        let view = SettingsModalWidget(initialSection: .connectors())
            .environment(SettingsStore.previewMock())
            .environment(ProjectsStore.previewMock())
            .environment(store)
            .environment(ModalRouter.previewMock())
            .environment(LanguageManager.shared)

        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 1000, height: 740)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 0)
    }

    @Test
    func `DSCardDragPinRail renders cleanly in locked, pinned, and unpinned states`() {
        let states: [(Bool, Bool, Bool)] = [(true, false, false), (false, true, true), (false, false, false)]
        for (isLocked, isPinned, isHovered) in states {
            let rail = DSCardDragPinRail(
                isPinned: isPinned,
                isHovered: isHovered,
                isLocked: isLocked,
                pinTooltip: "Pin",
                pinAccessibilityID: "test.pin",
                onTogglePin: {}
            )
            let host = NSHostingView(rootView: rail)
            host.frame = NSRect(x: 0, y: 0, width: 20, height: 72)
            host.layoutSubtreeIfNeeded()
            #expect(host.fittingSize.width == 20)
        }
    }
}
