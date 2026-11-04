//
//  WorkspaceSystemService.swift
//  MCP Coop: Agentic Factory
//  Core/System
//  Адаптер системной интеграции macOS (выбор папки проекта и прикрепляемых файлов/изображений через NSOpenPanel, показ в Finder через NSWorkspace, копирование в NSPasteboard) за чистым контрактом WorkspaceSystemIntegrating без утечки AppKit во ViewModels и тесты (AC-1, AC-5 / Clean Architecture / DIP / @MainActor)
//  Навигация для ИИ (Related Files):
//  - Токены окружения и песочницы: Core/Sandbox/Boundary/SandboxTokens.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import Foundation
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

/// Контракт системной интеграции рабочей области (`AC-1`, `AC-5`).
/// Изолирует вызовы `AppKit` (`NSOpenPanel`, `NSWorkspace`, `NSPasteboard`) от `SidebarViewModel`, `WorkspaceViewModel` и модульных тестов.
@MainActor
public protocol WorkspaceSystemIntegrating: Sendable {
    /// Открывает системный диалог выбора папки проекта и возвращает канонизированный `URL` выбранной директории.
    func pickProjectDirectory() -> URL?

    /// Открывает системный диалог выбора файлов или изображений (`+ Add Context` -> `Files` / `Images` — `AC-5`).
    func pickContextFiles(mode: PromptContextAttachmentMode) -> [URL]

    /// Открывает `Finder` и выделяет указанный файл или папку проекта (`AC-2`, `AC-8`).
    func revealInFinder(url: URL)

    /// Копирует текстовую строку в системный буфер обмена (`AC-2`, `AC-7`, `AC-8`).
    func copyToPasteboard(_ text: String)
}

public extension WorkspaceSystemIntegrating {
    func pickContextFiles(mode: PromptContextAttachmentMode) -> [URL] {
        []
    }
}

/// Боевая реализация `WorkspaceSystemIntegrating` для macOS (`AC-1`, `AC-5`).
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

    public func pickContextFiles(mode: PromptContextAttachmentMode) -> [URL] {
        if let testOverrideList = ProcessInfo.processInfo.environment[SandboxTokens.envKeyTestPickContextFiles],
           !testOverrideList.isEmpty {
            return testOverrideList
                .split(separator: SandboxTokens.testPickFilesSeparator)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .map { URL(fileURLWithPath: $0, isDirectory: false) }
        }
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        // Не разрешаем алиасы/симлинки автоматически, чтобы карантин SessionArtifactStore отловил их через lstat (AC-4)
        panel.resolvesAliases = false
        if mode == .images {
            panel.allowedContentTypes = [.image]
        }
        guard panel.runModal() == .OK else {
            return []
        }
        return panel.urls
        #else
        return []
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
