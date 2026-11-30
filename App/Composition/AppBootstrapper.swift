// ABOUTME: App/Composition/AppBootstrapper.swift
// ROLE: Тонкий держатель корневого контейнера AppEnvironmentContainer для таргета AgenticFactoryApp.
// BOUNDARIES: Запрещены прямые импорты внутренних модулей пакета (Engine*, PresentationState, DesignSystem).
// CONTEXT: Управляет жизненным циклом AppEnvironmentContainer и изолированными переменными тестового окружения.

internal import AppComposition
internal import Observation

/// Корневой держатель композиционного окружения модульного приложения `AgenticFactoryApp`.
/// Поддерживает изолированный E2E/UI-тестовый запуск через переменные окружения:
/// - `MCP_COOP_PROFILE_ROOT`: перенаправляет профиль и сессии во временный каталог;
/// - `MCP_COOP_DISABLE_KEYCHAIN=1`: заменяет системный Keychain на `InMemoryKeychainStore`.
@Observable
final class AppBootstrapper {
    let environment = AppEnvironmentContainer()
}
