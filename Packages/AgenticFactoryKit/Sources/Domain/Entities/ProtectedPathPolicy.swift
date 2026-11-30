// ABOUTME: Domain/Entities/ProtectedPathPolicy.swift
// ROLE: Политика защиты чувствительных путей и секретов хоста от записи и вредоносных вложений (CVE-2026-48124).
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI и логика монтирования файловых систем.
// CONTEXT: Политики защиты чувствительных путей хостовой системы (.ssh, .aws, системные файлы) от доступа агента.

package import Foundation

/// Каноническая политика защищённых путей внутри любой рабочей области.
package enum ProtectedPathPolicy: Sendable {
    package static let pathSeparator = "/"
    private static let pathSeparatorCharacter: Character = "/"

    package static let gitHooksSubpath = ".git/hooks"
    package static let gitConfigSubpath = ".git/config"
    package static let gitCredentialsSubpath = ".git/credentials"
    package static let gitInfoSubpath = ".git/info"
    package static let gitModulesSubpath = ".git/modules"
    package static let agentsDirectorySubpath = ".agents"
    package static let agentDirectorySubpath = ".agent"
    package static let claudeDirectorySubpath = ".claude"
    package static let claudePluginDirectorySubpath = ".claude-plugin"
    package static let dotMCPConfigFileName = ".mcp.json"
    package static let mcpConfigFileName = "mcp_config.json"
    package static let hooksConfigFileName = "hooks.json"
    package static let dotenvFilePrefix = ".env"
    private static let currentDirectorySegment = "."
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
        "credentials",
        "info",
        "modules"
    ]

    package static let protectedHarnessNames: Set<String> = [
        agentsDirectorySubpath,
        agentDirectorySubpath,
        claudeDirectorySubpath,
        claudePluginDirectorySubpath,
        dotMCPConfigFileName,
        mcpConfigFileName,
        hooksConfigFileName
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
        gitCredentialsSubpath,
        gitInfoSubpath,
        gitModulesSubpath,
        agentsDirectorySubpath,
        agentDirectorySubpath,
        claudeDirectorySubpath,
        claudePluginDirectorySubpath,
        dotMCPConfigFileName,
        mcpConfigFileName,
        hooksConfigFileName,
        dotenvFilePrefix
    ]

    /// Проверяет, защищён ли относительный путь внутри рабочей области от записи (с учётом NFC и регистра APFS).
    package static func isWriteProtected(relativePath: String) -> Bool {
        let normalized = relativePath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: pathSeparator))
            .precomposedStringWithCanonicalMapping
            .lowercased()
        guard !normalized.isEmpty else {
            return false
        }

        let components = normalized
            .split(separator: pathSeparatorCharacter)
            .map(String.init)
            .filter { !$0.isEmpty && $0 != currentDirectorySegment }
        guard !components.isEmpty else {
            return false
        }

        for (index, component) in components.enumerated() {
            if component.hasPrefix(dotenvFilePrefix) || protectedHarnessNames.contains(component) {
                return true
            }
            if component == gitDirectoryName {
                let nextIndex = index + 1
                if nextIndex < components.count, protectedGitChildNames.contains(components[nextIndex]) {
                    return true
                }
            }
        }
        return false
    }

    /// Проверяет, является ли прикрепляемый или читаемый файл секретом хоста.
    package static func isSecretOrProtectedAttachment(url: URL, relativePath: String? = nil) -> Bool {
        if let relativePath, isWriteProtected(relativePath: relativePath) {
            return true
        }

        let standardizedPath = url.standardizedFileURL.path.precomposedStringWithCanonicalMapping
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
            if nextIndex < lowercasedComponents.count,
               protectedGitChildNames.contains(lowercasedComponents[nextIndex]) {
                return true
            }
        }

        let rawFileName = url.lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
            .lowercased()
        if rawFileName.hasPrefix(dotenvFilePrefix) {
            return true
        }
        if blockedSecretFileNamePrefixes.contains(where: { rawFileName.hasPrefix($0) }) {
            return true
        }

        let ext = url.pathExtension.precomposedStringWithCanonicalMapping.lowercased()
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
