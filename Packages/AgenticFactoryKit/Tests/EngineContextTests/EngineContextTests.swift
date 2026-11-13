internal import Testing
internal import EngineContext

/// Базовый дымовой тест связности таргета `EngineContextTests` на Фазе 0.
@Suite("EngineContextTests Smoke")
struct EngineContextTestsSmokeSuite {
    @Test("Проверяет доступность модуля EngineContext")
    func verifiesModuleAnchor() {
        #expect(EngineContextModule.moduleName == "EngineContext")
    }
}
