internal import Domain
internal import EngineRuntime
internal import Observation
internal import PresentationState

/// Корневой сборщик зависимостей (`Composition Root`) нового модульного контура `App`.
/// На Фазе 4 здесь связываются фоновые акторы `EngineRuntime` и реактивные сторы `PresentationState`.
@Observable
final class AppBootstrapper {
    let runtimeModuleName: String
    let stateModuleName: String

    init() {
        self.runtimeModuleName = EngineRuntimeModule.moduleName
        self.stateModuleName = PresentationStateModule.moduleName
    }
}
