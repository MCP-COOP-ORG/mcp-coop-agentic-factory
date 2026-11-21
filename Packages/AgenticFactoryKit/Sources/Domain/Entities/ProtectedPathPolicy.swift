// ABOUTME: Domain/Entities/ProtectedPathPolicy.swift
// ROLE: Политика защиты чувствительных путей и секретов хоста от записи и вредоносных вложений (CVE-2026-48124).
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI и логика монтирования файловых систем.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Каноническая политика защищённых путей внутри любой рабочей области.
package enum ProtectedPathPolicy: Sendable {
    package static let pathSeparator = "/"
    private static let pathSeparatorCharacter: Character = "/"

    package static let gitHooksSubpath = ".git/hooks"
    package static let gitConfigSubpath = ".git/config"
    package static let agentsDirectorySubpath = ".agents"
    package static let dotenvFilePrefix = ".env"
    package static let contextIndexSubpath = ".context/index.md"
    package static let sshDirectoryName = ".ssh"
    package static let awsDirectoryName = ".aws"
    package static let gnupgDirectoryName = ".gnupg"
    package static let kubeDirectoryName = ".kube"
    package static let gcloudConfigSubpath = ".config/gcloud"
    package static let npmrcFileName = ".npmrc"
    package static let netrcFileName = ".netrc"
    package static let keychainsSubpath = "Library/Keychains"

    package static let hostCredentialHomeSubpaths: [String] = [
        sshDirectoryName,
        awsDirectoryName,
        gnupgDirectoryName,
        kubeDirectoryName,
        gcloudConfigSubpath,
        npmrcFileName,
        netrcFileName,
        keychainsSubpath
    ]

    private static let lowercasedHostCredentialComponentSequences: [[String]] = hostCredentialHomeSubpaths
        .map { subpath in
            subpath
                .split(separator: pathSeparatorCharacter)
                .map { $0.lowercased() }
        }

    package static let gitDirectoryName = ".git"
    package static let protectedGitChildNames: Set<String> = [
        "config",
        "hooks",
        "credentials"
    ]

    package static let blockedSecretFileExtensions: Set<String> = [
        "pem",
        "key",
        "p12",
        "pfx",
        "keystore",
        "jks"
    ]

    package static let blockedSecretFileNamePrefixes: [String] = [
        "id_rsa",
        "id_ed25519",
        "id_ecdsa",
        "id_dsa"
    ]

    package static let protectedRelativeSubpaths: [String] = [
        gitHooksSubpath,
        gitConfigSubpath,
        agentsDirectorySubpath,
        dotenvFilePrefix
    ]

    /// Проверяет, защищён ли относительный путь внутри рабочей области от записи.
    package static func isWriteProtected(relativePath: String) -> Bool {
        let trimmed = relativePath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: pathSeparator))
        guard !trimmed.isEmpty else {
            return false
        }

        let components = trimmed.split(separator: pathSeparatorCharacter).map(String.init)
        if let first = components.first {
            if first == agentsDirectorySubpath || first.hasPrefix(dotenvFilePrefix) {
                return true
            }
        }
        if let last = components.last, last.hasPrefix(dotenvFilePrefix) {
            return true
        }
        if trimmed == gitHooksSubpath || trimmed.hasPrefix("\(gitHooksSubpath)\(pathSeparator)") {
            return true
        }
        if trimmed == gitConfigSubpath || trimmed.hasPrefix("\(gitConfigSubpath)\(pathSeparator)") {
            return true
        }
        return false
    }

    /// Проверяет, является ли прикрепляемый или читаемый файл секретом хоста.
    package static func isSecretOrProtectedAttachment(url: URL, relativePath: String? = nil) -> Bool {
        if let relativePath, isWriteProtected(relativePath: relativePath) {
            return true
        }

        let standardizedPath = url.standardizedFileURL.path
        let lowercasedComponents = standardizedPath
            .split(separator: pathSeparatorCharacter)
            .map { $0.lowercased() }

        if lowercasedHostCredentialComponentSequences.contains(where: {
            containsComponentSequence($0, in: lowercasedComponents)
        }) {
            return true
        }

        for (index, component) in lowercasedComponents.enumerated() where component == gitDirectoryName {
            let nextIndex = index + 1
            if nextIndex < lowercasedComponents.count {
                let gitChild = lowercasedComponents[nextIndex]
                if protectedGitChildNames.contains(gitChild) {
                    return true
                }
            }
        }

        let rawFileName = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if rawFileName.hasPrefix(dotenvFilePrefix) {
            return true
        }
        if blockedSecretFileNamePrefixes.contains(where: { rawFileName.hasPrefix($0) }) {
            return true
        }

        let ext = url.pathExtension.lowercased()
        if blockedSecretFileExtensions.contains(ext) {
            return true
        }
        return false
    }

    private static func containsComponentSequence(_ sequence: [String], in components: [String]) -> Bool {
        guard !sequence.isEmpty, components.count >= sequence.count else {
            return false
        }
        let maxStartIndex = components.count - sequence.count
        for startIndex in 0 ... maxStartIndex {
            if components[startIndex ..< (startIndex + sequence.count)].elementsEqual(sequence) {
                return true
            }
        }
        return false
    }
}

/// Намерение доступа к файловой системе рабочей области.
package enum WorkspaceAccessIntent: String, Sendable, Equatable, Hashable, Codable {
    case read
    case write
    case execute
}
