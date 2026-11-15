// ABOUTME: App/Composition/AppBootstrapper.swift
// ROLE: Тонкий держатель корневого контейнера AppEnvironmentContainer для таргета AgenticFactoryApp.
// BOUNDARIES: Запрещены прямые импорты внутренних модулей пакета (Engine*, PresentationState, DesignSystem).
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 3 — Слайс 3A.3)

internal import AppComposition
internal import Observation

/// Корневой держатель композиционного окружения модульного приложения `AgenticFactoryApp`.
@Observable
final class AppBootstrapper {
    let environment = AppEnvironmentContainer()
}
