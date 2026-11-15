// ABOUTME: App/Entry/AppRootView.swift
// ROLE: Корневое представление окна MCP COOP с отраслевыми габаритами macOS (min 900x600, старт во весь рабочий стол).
// BOUNDARIES: Запрещены бизнес-логика, хранение сервисов и вёрстка фич вне композиционного экрана пакета.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Веха 3 — Слайс 3A.3)

internal import AppComposition
internal import AppKit
internal import SwiftUI

/// Корневое представление окна `MCP COOP` с автоматическим разворотом в `visibleFrame` экрана и порогом `900×600`.
struct AppRootView: View {
    enum WindowMetrics {
        /// Отраслевой минимум многопанельных macOS IDE/workspace-приложений (Xcode, Cursor, Linear, Figma Desktop).
        static let minWidth: CGFloat = 900
        static let minHeight: CGFloat = 600
    }

    let bootstrapper: AppBootstrapper

    var body: some View {
        BootstrapSmokeDiagnosticsView(container: bootstrapper.environment)
            .frame(
                minWidth: WindowMetrics.minWidth,
                maxWidth: .infinity,
                minHeight: WindowMetrics.minHeight,
                maxHeight: .infinity
            )
            .background(
                InitialMaximizedWindowConfigurator(
                    minSize: NSSize(width: WindowMetrics.minWidth, height: WindowMetrics.minHeight)
                )
            )
            .task {
                await bootstrapper.environment.bootstrap()
            }
    }
}

/// Однократно разворачивает новое окно `NSWindow` по `visibleFrame` активного экрана с фиксацией `minSize`.
private struct InitialMaximizedWindowConfigurator: NSViewRepresentable {
    let minSize: NSSize

    final class Coordinator {
        var didConfigureWindow = false
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window, !context.coordinator.didConfigureWindow else { return }
            context.coordinator.didConfigureWindow = true
            window.minSize = minSize
            if let visibleFrame = (window.screen ?? NSScreen.main)?.visibleFrame {
                window.setFrame(visibleFrame, display: true)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window, window.minSize != minSize {
            window.minSize = minSize
        }
    }
}
