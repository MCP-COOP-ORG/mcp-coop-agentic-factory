// ABOUTME: PlatformServices/WorkspaceSystem/WorkspaceSystemService.swift
// ROLE: Адаптер системной интеграции macOS (NSOpenPanel, NSWorkspace, NSPasteboard, внешние IDE, Obsidian и открытие файлов харнесса).
// BOUNDARIES: Запрещены импорты SwiftUI, обращения к AppStrings и утечка типов AppKit в package-сигнатуры.
// CONTEXT: Реализует системные файловые операции рабочей области и открытие конфигураций харнесса для UI-портов AppComposition.

package import Domain
package import Foundation
internal import AppKit
import UniformTypeIdentifiers

/// Константы переменных окружения тестовых переопределений и стандартных английских заголовков диалогов.
package enum WorkspaceSystemTokens: Sendable {
    package static let envKeyTestPickProjectPath = "MCP_COOP_TEST_PICK_PROJECT_PATH"
    package static let envKeyTestPickContextFiles = "MCP_COOP_TEST_PICK_CONTEXT_FILES"
    package static let envKeyTestPickExternalIDEPath = "MCP_COOP_TEST_PICK_EXTERNAL_IDE_PATH"
    package static let testPickFilesSeparator: Character = ","

    package static let defaultProjectPanelTitle = "Select Project Folder"
    package static let defaultProjectPanelPrompt = "Open"
    package static let defaultContextFilesPanelTitle = "Attach Context Files"
    package static let defaultContextImagesPanelTitle = "Attach Images"
    package static let defaultContextPanelPrompt = "Attach"
    package static let defaultExternalIDEPanelTitle = "Select External IDE"
    package static let defaultExternalIDEPanelPrompt = "Choose"
}

/// Боевая реализация `WorkspaceSystemIntegrating` для macOS с поддержкой изолированных тестовых переопределений.
@MainActor
package struct WorkspaceSystemService: WorkspaceSystemIntegrating {
    private let environmentOverride: [String: String]?
    private let pasteboardName: String?

    package init(
        environmentOverride: [String: String]? = nil,
        pasteboardName: String? = nil
    ) {
        self.environmentOverride = environmentOverride
        self.pasteboardName = pasteboardName
    }

    private var effectiveEnvironment: [String: String] {
        environmentOverride ?? ProcessInfo.processInfo.environment
    }

    package func pickProjectDirectory(title: String? = nil, prompt: String? = nil) -> URL? {
        if let testOverridePath = effectiveEnvironment[WorkspaceSystemTokens.envKeyTestPickProjectPath],
           !testOverridePath.isEmpty {
            return URL(fileURLWithPath: testOverridePath, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
        }
        let panel = NSOpenPanel()
        panel.title = title ?? WorkspaceSystemTokens.defaultProjectPanelTitle
        panel.prompt = prompt ?? WorkspaceSystemTokens.defaultProjectPanelPrompt
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.resolvesAliases = true
        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            return nil
        }
        return selectedURL.resolvingSymlinksInPath().standardizedFileURL
    }

    package func pickContextFiles(
        mode: PromptContextAttachmentMode,
        title: String? = nil,
        prompt: String? = nil
    ) -> [URL] {
        if let testOverrideList = effectiveEnvironment[WorkspaceSystemTokens.envKeyTestPickContextFiles],
           !testOverrideList.isEmpty {
            return testOverrideList
                .split(separator: WorkspaceSystemTokens.testPickFilesSeparator)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .map { URL(fileURLWithPath: $0, isDirectory: false) }
        }
        let panel = NSOpenPanel()
        let defaultTitle = mode == .images
            ? WorkspaceSystemTokens.defaultContextImagesPanelTitle
            : WorkspaceSystemTokens.defaultContextFilesPanelTitle
        panel.title = title ?? defaultTitle
        panel.prompt = prompt ?? WorkspaceSystemTokens.defaultContextPanelPrompt
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        // Отключаем автоматическое разрешение алиасов/симлинков, чтобы карантин артефактов проверил их через lstat.
        panel.resolvesAliases = false
        if mode == .images {
            panel.allowedContentTypes = [.image]
        }
        guard panel.runModal() == .OK else {
            return []
        }
        return panel.urls
    }

    package func revealInFinder(url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    package func copyToPasteboard(_ text: String) {
        let pasteboard: NSPasteboard = if let pasteboardName {
            NSPasteboard(name: NSPasteboard.Name(pasteboardName))
        } else {
            .general
        }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    package func readFromPasteboard() -> String? {
        let pasteboard: NSPasteboard = if let pasteboardName {
            NSPasteboard(name: NSPasteboard.Name(pasteboardName))
        } else {
            .general
        }
        return pasteboard.string(forType: .string)
    }

    package func detectInstalledIDEs() -> [ExternalIDESelection] {
        Self.scanInstalledIDEs()
    }

    /// Фоново сканирует установленные IDE в пуле `@concurrent`, не блокируя `@MainActor`.
    @concurrent
    package nonisolated static func detectInstalledIDEsOffMainActor() async -> [ExternalIDESelection] {
        scanInstalledIDEs()
    }

    private nonisolated static func scanInstalledIDEs() -> [ExternalIDESelection] {
        var detected: [ExternalIDESelection] = []
        for known in KnownExternalIDE.allCases {
            var resolvedPath: String?
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: known.bundleIdentifier),
               FileManager.default.fileExists(atPath: appURL.path) {
                resolvedPath = appURL.path
            } else {
                for candidatePath in known.defaultApplicationPaths
                    where FileManager.default.fileExists(atPath: candidatePath) {
                    resolvedPath = candidatePath
                    break
                }
            }

            if let resolvedPath {
                detected.append(ExternalIDESelection(knownIDE: known, applicationPath: resolvedPath))
            }
        }
        return detected
    }

    package func pickExternalIDEApplication(title: String? = nil, prompt: String? = nil) -> ExternalIDESelection? {
        if let testOverridePath = effectiveEnvironment[WorkspaceSystemTokens.envKeyTestPickExternalIDEPath],
           !testOverridePath.isEmpty {
            return ExternalIDESelection(applicationURL: URL(fileURLWithPath: testOverridePath))
        }
        let panel = NSOpenPanel()
        panel.title = title ?? WorkspaceSystemTokens.defaultExternalIDEPanelTitle
        panel.prompt = prompt ?? WorkspaceSystemTokens.defaultExternalIDEPanelPrompt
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
    }

    @discardableResult
    package func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool {
        guard FileManager.default.fileExists(atPath: ide.applicationPath) else {
            return false
        }
        let appURL = URL(fileURLWithPath: ide.applicationPath, isDirectory: true)
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open(
            [targetURL],
            withApplicationAt: appURL,
            configuration: configuration,
            completionHandler: nil
        )
        return true
    }

    package func openInObsidianOrFinder(canonicalFilePath: String) {
        let fileURL = URL(fileURLWithPath: canonicalFilePath)
        if let obsidianURL = ContextGraphTokens.obsidianOpenURL(forCanonicalFilePath: canonicalFilePath),
           NSWorkspace.shared.urlForApplication(toOpen: obsidianURL) != nil {
            NSWorkspace.shared.open(obsidianURL)
            return
        }
        revealInFinder(url: fileURL)
    }

    /// Открывает файл харнесса в приложении по умолчанию или показывает его в Finder, если файл не найден напрямую.
    package func openHarnessFile(canonicalFilePath: String) {
        let expandedPath = NSString(string: canonicalFilePath).expandingTildeInPath
        let fileURL = URL(fileURLWithPath: expandedPath)
        if FileManager.default.fileExists(atPath: expandedPath),
           NSWorkspace.shared.open(fileURL) {
            return
        }
        revealInFinder(url: fileURL)
    }
}
