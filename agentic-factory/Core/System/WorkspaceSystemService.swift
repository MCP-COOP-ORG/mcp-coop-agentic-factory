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

    /// Обнаруживает установленные в системе известные среды разработки (`KnownExternalIDE`) (`AC-6`).
    func detectInstalledIDEs() -> [ExternalIDESelection]

    /// Открывает системный диалог выбора приложения `.app` для использования в качестве внешней IDE (`AC-6`).
    func pickExternalIDEApplication() -> ExternalIDESelection?

    /// Открывает целевой файл или директорию в указанной внешней IDE (`AC-2`, `AC-4`).
    @discardableResult
    func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool

    /// Открывает Markdown-узел графа контекста в `Obsidian` через Deep Link `obsidian://open?path=...` (с фолбэком на показ файла в `Finder` — `AC-8`).
    func openInObsidianOrFinder(canonicalFilePath: String)
}

public extension WorkspaceSystemIntegrating {
    func pickContextFiles(mode: PromptContextAttachmentMode) -> [URL] {
        []
    }

    func detectInstalledIDEs() -> [ExternalIDESelection] {
        []
    }

    func pickExternalIDEApplication() -> ExternalIDESelection? {
        nil
    }

    @discardableResult
    func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool {
        false
    }

    func openInObsidianOrFinder(canonicalFilePath: String) {}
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

    public func detectInstalledIDEs() -> [ExternalIDESelection] {
        #if os(macOS)
        var detected: [ExternalIDESelection] = []
        for known in KnownExternalIDE.allCases {
            var resolvedPath: String?
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: known.bundleIdentifier),
               FileManager.default.fileExists(atPath: appURL.path) {
                resolvedPath = appURL.path
            } else {
                for candidatePath in known.defaultApplicationPaths {
                    if FileManager.default.fileExists(atPath: candidatePath) {
                        resolvedPath = candidatePath
                        break
                    }
                }
            }

            if let resolvedPath {
                detected.append(ExternalIDESelection(knownIDE: known, applicationPath: resolvedPath))
            }
        }
        return detected
        #else
        return []
        #endif
    }

    public func pickExternalIDEApplication() -> ExternalIDESelection? {
        if let testOverridePath = ProcessInfo.processInfo.environment[SandboxTokens.envKeyTestPickExternalIDEPath],
           !testOverridePath.isEmpty {
            return ExternalIDESelection(applicationURL: URL(fileURLWithPath: testOverridePath))
        }
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(
            fileURLWithPath: KnownExternalIDE.systemApplicationsDirectoryPath,
            isDirectory: true
        )
        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return nil
        }
        return ExternalIDESelection(applicationURL: selectedURL)
        #else
        return nil
        #endif
    }

    @discardableResult
    public func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool {
        guard FileManager.default.fileExists(atPath: ide.applicationPath) else {
            return false
        }
        #if os(macOS)
        let appURL = URL(fileURLWithPath: ide.applicationPath, isDirectory: true)
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([targetURL], withApplicationAt: appURL, configuration: configuration, completionHandler: nil)
        return true
        #else
        return false
        #endif
    }

    public func openInObsidianOrFinder(canonicalFilePath: String) {
        let fileURL = URL(fileURLWithPath: canonicalFilePath)
        #if os(macOS)
        if let obsidianURL = ObsidianGraphBridgeService.obsidianOpenURL(forCanonicalFilePath: canonicalFilePath),
           NSWorkspace.shared.urlForApplication(toOpen: obsidianURL) != nil {
            NSWorkspace.shared.open(obsidianURL)
            return
        }
        #endif
        revealInFinder(url: fileURL)
    }
}
