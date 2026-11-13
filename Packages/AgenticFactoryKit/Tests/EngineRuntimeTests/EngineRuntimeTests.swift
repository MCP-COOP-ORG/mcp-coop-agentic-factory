internal import Testing
internal import EngineRuntime

/// Базовый дымовой тест связности таргета `EngineRuntimeTests` на Фазе 0.
@Suite("EngineRuntimeTests Smoke")
struct EngineRuntimeTestsSmokeSuite {
    @Test("Проверяет доступность модуля EngineRuntime")
    func verifiesModuleAnchor() {
        #expect(EngineRuntimeModule.moduleName == "EngineRuntime")
    }
}
