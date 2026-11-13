internal import Testing
internal import EngineSandbox

/// Базовый дымовой тест связности таргета `EngineSandboxTests` на Фазе 0.
@Suite("EngineSandboxTests Smoke")
struct EngineSandboxTestsSmokeSuite {
    @Test("Проверяет доступность модуля EngineSandbox")
    func verifiesModuleAnchor() {
        #expect(EngineSandboxModule.moduleName == "EngineSandbox")
    }
}
