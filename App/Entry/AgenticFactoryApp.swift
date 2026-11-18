// ABOUTME: App/Entry/AgenticFactoryApp.swift
// ROLE: Точка входа (@main) модульного macOS-приложения MCP COOP и конфигурация главной оконной сцены.
// BOUNDARIES: Запрещены сервисные зависимости, конфигурация песочницы и бизнес-состояние вне AppBootstrapper.
// CONTEXT: Корневая точка запуска приложения, создающая WindowGroup с AppRootView и AppBootstrapper.

internal import AppComposition
internal import SwiftUI

/// Точка входа модульного приложения `MCP COOP`.
@main
struct AgenticFactoryApp: App {
    @State private var bootstrapper = AppBootstrapper()

    var body: some Scene {
        WindowGroup {
            AppRootView(bootstrapper: bootstrapper)
        }
        .defaultSize(
            width: AppRootView.WindowMetrics.defaultWidth,
            height: AppRootView.WindowMetrics.defaultHeight
        )
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            WorkbenchSidebarCommands(container: bootstrapper.environment)
        }
    }
}
