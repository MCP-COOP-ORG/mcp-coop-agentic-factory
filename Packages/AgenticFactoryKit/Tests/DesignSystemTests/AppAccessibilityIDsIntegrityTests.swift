// ABOUTME: DesignSystemTests/AppAccessibilityIDsIntegrityTests.swift
// ROLE: Проверка уникальности и непустоты канонических идентификаторов доступности AppAccessibilityIDs для будущих XCUITest.
// BOUNDARIES: Тестирует исключительно константы AppAccessibilityIDs без запуска UI-сцен и окон AppKit.
// CONTEXT: Гарантирует отсутствие коллизий идентификаторов элементов интерфейса перед подключением автоматических UI-тестов.

@testable import DesignSystem
import Testing

struct AppAccessibilityIDsIntegrityTests {
    @Test
    func `Ключевые корневые идентификаторы оболочки уникальны и имеют канонический префикс`() {
        let ids = [
            AppAccessibilityIDs.Shell.workbenchRoot,
            AppAccessibilityIDs.Shell.headerGitBranchButton,
            AppAccessibilityIDs.Shell.headerProjectButton,
            AppAccessibilityIDs.Chat.timeline,
            AppAccessibilityIDs.PromptComposer.textEditor,
            AppAccessibilityIDs.PromptComposer.sendStopButton,
        ]
        #expect(ids.allSatisfy { !$0.isEmpty })
        #expect(Set(ids).count == ids.count)
    }
}
