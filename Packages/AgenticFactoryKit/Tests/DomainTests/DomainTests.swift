internal import Testing
internal import Domain

/// Базовый дымовой тест связности таргета `DomainTests` на Фазе 0.
@Suite("DomainTests Smoke")
struct DomainTestsSmokeSuite {
    @Test("Проверяет доступность модуля Domain")
    func verifiesModuleAnchor() {
        #expect(DomainModule.moduleName == "Domain")
    }
}
