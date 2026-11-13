internal import Testing
internal import CommonFoundation

/// Базовый дымовой тест связности таргета `CommonFoundationTests` на Фазе 0.
@Suite("CommonFoundationTests Smoke")
struct CommonFoundationTestsSmokeSuite {
    @Test("Проверяет доступность модуля CommonFoundation")
    func verifiesModuleAnchor() {
        #expect(CommonFoundationModule.moduleName == "CommonFoundation")
    }
}
