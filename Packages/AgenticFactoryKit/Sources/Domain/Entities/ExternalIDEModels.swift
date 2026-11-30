// ABOUTME: Domain/Entities/ExternalIDEModels.swift
// ROLE: Доменные сущности обнаружения установленных внешних IDE и генерации URL-схем открытия файлов.
// BOUNDARIES: Запрещены системные вызовы NSWorkspace, чтение файловой системы и UI-компоненты.
// CONTEXT: Моделирует поддерживаемые внешние среды разработки (VS Code, Cursor, Xcode) и статус их обнаружения.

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

    package var id: String {
        rawValue
    }

    package var bundleIdentifier: String {
        rawValue
    }

    package var displayName: String {
        switch self {
        case .xcode:
            "Xcode"
        case .cursor:
            "Cursor"
        case .vsCode:
            "VS Code"
        case .windsurf:
            "Windsurf"
        case .zed:
            "Zed"
        case .antigravity:
            "Antigravity"
        }
    }

    private var applicationBundleBaseName: String {
        switch self {
        case .vsCode:
            Self.visualStudioCodeBundleName
        case .xcode, .cursor, .windsurf, .zed, .antigravity:
            displayName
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
    package var id: String {
        applicationPath
    }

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
