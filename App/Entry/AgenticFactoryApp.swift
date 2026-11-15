// ABOUTME: App/Entry/AgenticFactoryApp.swift
// ROLE: Точка входа (@main) параллельного модульного macOS-приложения AgenticFactoryApp.
// BOUNDARIES: Запрещены сервисные зависимости, конфигурация песочницы и бизнес-состояние вне AppBootstrapper.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 3 — Слайс 3A.3)

internal import SwiftUI

/// Точка входа параллельного модульного приложения `AgenticFactoryApp` (`Green`-контур миграции).
@main
struct AgenticFactoryApp: App {
    @State private var bootstrapper = AppBootstrapper()

    var body: some Scene {
        WindowGroup {
            AppRootView(bootstrapper: bootstrapper)
        }
    }
}
