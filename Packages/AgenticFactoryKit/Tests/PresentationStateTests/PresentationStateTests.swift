internal import Testing
internal import PresentationState

/// Базовый дымовой тест связности таргета `PresentationStateTests` на Фазе 0.
@Suite("PresentationStateTests Smoke")
struct PresentationStateTestsSmokeSuite {
    @Test("Проверяет доступность модуля PresentationState")
    func verifiesModuleAnchor() {
        #expect(PresentationStateModule.moduleName == "PresentationState")
    }
}
