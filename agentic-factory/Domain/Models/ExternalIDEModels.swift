//
//  ExternalIDEModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели конфигурации внешних IDE разработчика (Xcode, Cursor, VS Code, Windsurf, Zed, Antigravity)
//  для открытия файлов и рабочих областей рабочей директории (Clean Architecture / SOLID / DRY / Zero Magic Strings)
//

import Foundation

/// Каталог известных внешних сред разработки (IDE) на платформе macOS, поддерживаемых из коробки.
nonisolated public enum KnownExternalIDE: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Системная директория приложений macOS.
    public static let systemApplicationsDirectoryPath = "/Applications"
    /// Расширение пакета приложения macOS.
    public static let applicationBundleExtension = "app"
    private static let visualStudioCodeBundleName = "Visual Studio Code"

    /// Apple Xcode IDE.
    case xcode = "com.apple.dt.Xcode"
    /// Cursor AI IDE.
    case cursor = "com.todesktop.230313mzl4w4u92"
    /// Microsoft Visual Studio Code.
    case vsCode = "com.microsoft.VSCode"
    /// Codeium Windsurf AI IDE.
    case windsurf = "com.exafunction.windsurf"
    /// Zed High-Performance Code Editor.
    case zed = "dev.zed.Zed"
    /// Google Antigravity Agentic IDE.
    case antigravity = "com.google.antigravity"

    /// Уникальный строковый идентификатор среды (Bundle Identifier).
    public var id: String { rawValue }

    /// Канонический Bundle Identifier приложения на macOS.
    public var bundleIdentifier: String { rawValue }

    /// Пользовательское отображаемое имя среды разработки.
    public var displayName: String {
        switch self {
        case .xcode:
            return "Xcode"
        case .cursor:
            return "Cursor"
        case .vsCode:
            return "VS Code"
        case .windsurf:
            return "Windsurf"
        case .zed:
            return "Zed"
        case .antigravity:
            return "Antigravity"
        }
    }

    /// Имя бандла `.app` в директории `/Applications` (`100% DRY`).
    private var applicationBundleBaseName: String {
        switch self {
        case .vsCode:
            return Self.visualStudioCodeBundleName
        case .xcode, .cursor, .windsurf, .zed, .antigravity:
            return displayName
        }
    }

    /// Список стандартных путей установки приложения в файловой системе macOS.
    public var defaultApplicationPaths: [String] {
        [
            "\(Self.systemApplicationsDirectoryPath)/\(applicationBundleBaseName).\(Self.applicationBundleExtension)"
        ]
    }
}

/// Неизменяемая запись выбранной внешней среды разработки (предустановленной или произвольного .app).
nonisolated public struct ExternalIDESelection: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Уникальный идентификатор выбора (канонический путь к приложению на диске).
    public var id: String { applicationPath }

    /// Bundle Identifier приложения (если известен).
    public let bundleIdentifier: String?

    /// Абсолютный путь к файлу приложения `.app` на диске.
    public let applicationPath: String

    /// Отображаемое имя приложения (например, «Xcode» или «Cursor»).
    public let displayName: String

    public init(
        bundleIdentifier: String? = nil,
        applicationPath: String,
        displayName: String
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.applicationPath = applicationPath
        self.displayName = displayName
    }

    /// Инициализатор из известного пресета `KnownExternalIDE`.
    public init(knownIDE: KnownExternalIDE, applicationPath: String? = nil) {
        self.bundleIdentifier = knownIDE.bundleIdentifier
        self.applicationPath = applicationPath ?? knownIDE.defaultApplicationPaths.first ?? ""
        self.displayName = knownIDE.displayName
    }

    /// Инициализатор из файлового `URL` выбранного пользователем пакета `.app` (`100% DRY`).
    public init(applicationURL: URL) {
        let bundleID = Bundle(url: applicationURL)?.bundleIdentifier
        let rawName = applicationURL.deletingPathExtension().lastPathComponent
        let resolvedDisplayName = rawName.isEmpty ? applicationURL.lastPathComponent : rawName
        self.init(
            bundleIdentifier: bundleID,
            applicationPath: applicationURL.path,
            displayName: resolvedDisplayName
        )
    }
}
