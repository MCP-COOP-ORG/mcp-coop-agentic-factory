// ABOUTME: App/Composition/AppBootstrapper.swift
// ROLE: Тонкий держатель корневого контейнера AppEnvironmentContainer для таргета AgenticFactoryApp.
// BOUNDARIES: Запрещены прямые импорты внутренних модулей пакета (Engine*, PresentationState, DesignSystem).
// CONTEXT: Слой входа приложения macOS (App).

internal import AppComposition
internal import Observation

/// Корневой держатель композиционного окружения модульного приложения `AgenticFactoryApp`.
@Observable
final class AppBootstrapper {
    let environment = AppEnvironmentContainer()
}
