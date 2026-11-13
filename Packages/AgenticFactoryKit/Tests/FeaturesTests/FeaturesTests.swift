internal import Testing
internal import FeatureChat

/// Базовый дымовой тест связности таргета `FeaturesTests` на Фазе 0.
@Suite("FeaturesTests Smoke")
struct FeaturesTestsSmokeSuite {
    @Test("Проверяет доступность модуля FeatureChat")
    func verifiesModuleAnchor() {
        #expect(FeatureChatModule.moduleName == "FeatureChat")
    }
}
