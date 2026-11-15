// ABOUTME: App/Entry/AppRootView.swift
// ROLE: Корневое представление окна AgenticFactoryApp, запускающее bootstrap() и Smoke-стенд Фазы 3A.
// BOUNDARIES: Запрещены бизнес-логика, хранение сервисов и верстка вне композиционного экрана пакета.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 3 — Слайс 3A.3)

internal import AppComposition
internal import SwiftUI

/// Корневое представление параллельного модульного приложения `AgenticFactoryApp`.
struct AppRootView: View {
    private enum LayoutTokens {
        static let minWidth: CGFloat = 680
        static let minHeight: CGFloat = 460
    }

    let bootstrapper: AppBootstrapper

    var body: some View {
        BootstrapSmokeDiagnosticsView(container: bootstrapper.environment)
            .frame(minWidth: LayoutTokens.minWidth, minHeight: LayoutTokens.minHeight)
            .task {
                await bootstrapper.environment.bootstrap()
            }
    }
}
