// ABOUTME: App/Entry/AgenticFactoryApp.swift
// ROLE: Точка входа (@main) модульного macOS-приложения MCP COOP и конфигурация главной оконной сцены.
// BOUNDARIES: Запрещены сервисные зависимости, конфигурация песочницы и бизнес-состояние вне AppBootstrapper.
// CONTEXT: Корневая точка запуска приложения, создающая WindowGroup с AppRootView и AppBootstrapper.

internal import AppComposition
internal import AppKit
internal import SwiftUI

/// Координатор однократного подтверждения завершения приложения AppKit.
@MainActor
private final class TerminationReplyGate {
    private var hasReplied = false

    func replyIfNeeded(to application: NSApplication) {
        guard !hasReplied else { return }
        hasReplied = true
        application.reply(toApplicationShouldTerminate: true)
    }
}

/// Делегат AppKit, гарантирующий корректное асинхронное завершение песочниц и Micro-VM при ⌘Q с жёстким таймаутом.
@MainActor
final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    weak var environment: AppEnvironmentContainer?
    private var isShuttingDown = false
    private var shutdownTask: Task<Void, Never>?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let environment else {
            return .terminateNow
        }
        guard !isShuttingDown else {
            return .terminateLater
        }
        isShuttingDown = true

        let replyGate = TerminationReplyGate()
        let timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(AppEnvironmentContainer.shutdownTimeoutSeconds))
            self?.shutdownTask?.cancel()
            replyGate.replyIfNeeded(to: sender)
        }

        shutdownTask = Task { @MainActor [weak self] in
            await environment.shutdown()
            timeoutTask.cancel()
            replyGate.replyIfNeeded(to: sender)
            self?.shutdownTask = nil
        }

        return .terminateLater
    }
}

/// Точка входа модульного приложения `MCP COOP`.
@main
struct AgenticFactoryApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) private var appDelegate
    @State private var bootstrapper = AppBootstrapper()

    var body: some Scene {
        WindowGroup {
            AppRootView(bootstrapper: bootstrapper)
                .onAppear {
                    appDelegate.environment = bootstrapper.environment
                    expandMainWindowToVisibleScreenFrame()
                }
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

    private func expandMainWindowToVisibleScreenFrame() {
        Task { @MainActor in
            guard let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain }),
                  let screen = window.screen ?? NSScreen.main
            else {
                return
            }
            window.setFrame(screen.visibleFrame, display: true)
        }
    }
}
