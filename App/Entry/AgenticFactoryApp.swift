// ABOUTME: App/Entry/AgenticFactoryApp.swift
// ROLE: Точка входа (@main) модульного macOS-приложения MCP COOP и конфигурация главной оконной сцены.
// BOUNDARIES: Запрещены сервисные зависимости, конфигурация песочницы и бизнес-состояние вне AppBootstrapper.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 3 — Слайс 3A.3)

internal import AppKit
internal import SwiftUI

/// Точка входа модульного приложения `MCP COOP` (`Green`-контур миграции).
@main
struct AgenticFactoryApp: App {
    private enum WindowDefaults {
        static let fallbackWidth: CGFloat = 1440
        static let fallbackHeight: CGFloat = 900

        static var initialDesktopSize: CGSize {
            NSScreen.main?.visibleFrame.size ?? CGSize(width: fallbackWidth, height: fallbackHeight)
        }
    }

    @State private var bootstrapper = AppBootstrapper()

    var body: some Scene {
        let initialSize = WindowDefaults.initialDesktopSize
        WindowGroup {
            AppRootView(bootstrapper: bootstrapper)
        }
        .defaultSize(width: initialSize.width, height: initialSize.height)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
    }
}
