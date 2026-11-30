// ABOUTME: App/Entry/AppRootView.swift
// ROLE: Корневое представление окна MCP COOP с базовыми и минимальными габаритами окна (1400x840 pt).
// BOUNDARIES: Запрещены бизнес-логика, хранение сервисов и вёрстка фич вне композиционного экрана пакета.
// CONTEXT: Оконная обёртка таргета App вокруг WorkbenchRootView и AppBootstrapper.

internal import AppComposition
internal import SwiftUI

/// Корневое представление окна `MCP COOP` с единым базовым и минимальным размером `1400×840 pt`.
struct AppRootView: View {
    enum WindowMetrics {
        static let defaultWidth: CGFloat = 1400
        static let defaultHeight: CGFloat = 840
    }

    let bootstrapper: AppBootstrapper

    var body: some View {
        WorkbenchRootView(container: bootstrapper.environment)
            .frame(
                minWidth: WindowMetrics.defaultWidth,
                maxWidth: .infinity,
                minHeight: WindowMetrics.defaultHeight,
                maxHeight: .infinity
            )
            .task {
                await bootstrapper.environment.bootstrap(awaitSessionHydration: false)
            }
    }
}
