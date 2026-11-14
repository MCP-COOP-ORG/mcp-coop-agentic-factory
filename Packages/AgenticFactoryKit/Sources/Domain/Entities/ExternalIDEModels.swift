// ABOUTME: Domain/Entities/ExternalIDEModels.swift
// ROLE: Доменные модели конфигурации внешних сред разработки (Xcode, Cursor, VS Code, Windsurf, Zed, Antigravity).
// BOUNDARIES: Запрещены вызовы NSWorkspace, запуск внешних процессов и зависимости от AppKit.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Каталог известных внешних сред разработки (IDE) на платформе macOS.
package enum KnownExternalIDE: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    package static let systemApplicationsDirectoryPath = "/Applications"
    package static let applicationBundleExtension = "app"
    private static let visualStudioCodeBundleName = "Visual Studio Code"

    case xcode = "com.apple.dt.Xcode"
    case cursor = "com.todesktop.230313mzl4w4u92"
    case vsCode = "com.microsoft.VSCode"
    case windsurf = "com.exafunction.windsurf"
    case zed = "dev.zed.Zed"
    case antigravity = "com.google.antigravity"

    package var id: String { rawValue }
    package var bundleIdentifier: String { rawValue }

    package var displayName: String {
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

    private var applicationBundleBaseName: String {
        switch self {
        case .vsCode:
            return Self.visualStudioCodeBundleName
        case .xcode, .cursor, .windsurf, .zed, .antigravity:
            return displayName
        }
    }

    package var defaultApplicationPaths: [String] {
        [
            "\(Self.systemApplicationsDirectoryPath)/\(applicationBundleBaseName).\(Self.applicationBundleExtension)"
        ]
    }
}

/// Неизменяемая запись выбранной внешней среды разработки.
package struct ExternalIDESelection: Identifiable, Sendable, Equatable, Hashable, Codable {
    package var id: String { applicationPath }
    package let bundleIdentifier: String?
    package let applicationPath: String
    package let displayName: String

    package init(
        bundleIdentifier: String? = nil,
        applicationPath: String,
        displayName: String
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.applicationPath = applicationPath
        self.displayName = displayName
    }

    package init(knownIDE: KnownExternalIDE, applicationPath: String? = nil) {
        self.bundleIdentifier = knownIDE.bundleIdentifier
        self.applicationPath = applicationPath ?? knownIDE.defaultApplicationPaths.first ?? ""
        self.displayName = knownIDE.displayName
    }

    package init(applicationURL: URL) {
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
