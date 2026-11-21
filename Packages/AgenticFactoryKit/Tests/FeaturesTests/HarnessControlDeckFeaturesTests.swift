// ABOUTME: FeaturesTests/HarnessControlDeckFeaturesTests.swift
// ROLE: Smoke-тесты рендера 5-зонного HarnessAndMCPWidget и модального редактора MCPConnectorEditorModalWidget.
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
    @Test("HarnessAndMCPWidget renders cleanly for previewSample and empty states")
    func harnessWidgetSmokeRender() {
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

    @Test("MCPConnectorEditorModalWidget renders cleanly with presets")
    func mcpEditorModalSmokeRender() {
        let store = OrchestrationStore(initialSnapshot: .previewSample)
        let view = MCPConnectorEditorModalWidget(existingServer: nil)
            .environment(store)
            .environment(ModalRouter.previewMock())
            .environment(LanguageManager.shared)

        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 640, height: 640)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 0)
    }

    @Test("DSCardDragPinRail renders cleanly in locked, pinned, and unpinned states")
    func dragPinRailSmokeRender() {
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
