//
//  WorkspaceSystemService.swift
//  MCP Coop: Agentic Factory
//  Core/System
//  Адаптер системной интеграции macOS (выбор папки проекта через NSOpenPanel, показ в Finder через NSWorkspace, копирование в NSPasteboard) за чистым контрактом WorkspaceSystemIntegrating без утечки AppKit во ViewModels и тесты (AC-1 / Clean Architecture / DIP / @MainActor)
//  Навигация для ИИ (Related Files):
//  - Токены окружения и песочницы: Core/Sandbox/Boundary/SandboxTokens.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import Foundation
#if os(macOS)
import AppKit
#endif

/// Контракт системной интеграции рабочей области (`AC-1`).
/// Изолирует вызовы `AppKit` (`NSOpenPanel`, `NSWorkspace`, `NSPasteboard`) от `SidebarViewModel` и модульных тестов.
@MainActor
public protocol WorkspaceSystemIntegrating: Sendable {
    /// Открывает системный диалог выбора папки проекта и возвращает канонизированный `URL` выбранной директории.
    func pickProjectDirectory() -> URL?

    /// Открывает `Finder` и выделяет указанный файл или папку проекта (`AC-8`).
    func revealInFinder(url: URL)

    /// Копирует текстовую строку в системный буфер обмена (`AC-7`, `AC-8`).
    func copyToPasteboard(_ text: String)
}

/// Боевая реализация `WorkspaceSystemIntegrating` для macOS (`AC-1`).
@MainActor
public struct MacOSWorkspaceSystemService: WorkspaceSystemIntegrating {
    public init() {}

    public func pickProjectDirectory() -> URL? {
        if let testOverridePath = ProcessInfo.processInfo.environment[SandboxTokens.envKeyTestPickProjectPath],
           !testOverridePath.isEmpty {
            return URL(fileURLWithPath: testOverridePath, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
        }
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.resolvesAliases = true
        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return nil
        }
        return selectedURL.resolvingSymlinksInPath().standardizedFileURL
        #else
        return nil
        #endif
    }

    public func revealInFinder(url: URL) {
        #if os(macOS)
        NSWorkspace.shared.activateFileViewerSelecting([url])
        #endif
    }

    public func copyToPasteboard(_ text: String) {
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        #endif
    }
}
