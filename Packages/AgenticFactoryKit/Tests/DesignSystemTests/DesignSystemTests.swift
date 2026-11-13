internal import Testing
internal import DesignSystem

/// Базовый дымовой тест связности таргета `DesignSystemTests` на Фазе 0.
@Suite("DesignSystemTests Smoke")
struct DesignSystemTestsSmokeSuite {
    @Test("Проверяет доступность модуля DesignSystem")
    func verifiesModuleAnchor() {
        #expect(DesignSystemModule.moduleName == "DesignSystem")
    }
}
