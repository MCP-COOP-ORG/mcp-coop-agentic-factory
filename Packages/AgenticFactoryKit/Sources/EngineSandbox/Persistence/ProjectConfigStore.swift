// ABOUTME: EngineSandbox/Persistence/ProjectConfigStore.swift
// ROLE: Файловое хранилище паспортов подключённых проектов в ~/.mcp-coop/config/projects/<id>.json с правами 0o700.
// BOUNDARIES: nonisolated; запрещены мутации рабочих директорий пользователя на диске и UI-зависимости.
// CONTEXT: Персистит ProjectResourceConfig (включая allowlist доменов и политики) для EgressPolicyCoordinator и AppComposition.

package import Domain
package import Foundation

/// Персистентное файловое хранилище паспортов проектов в `~/.mcp-coop/config/projects/<id>.json`.
package struct ProjectConfigStore: Sendable {
    package let projectsRootURL: URL

    package init(projectsRootURL: URL? = nil) {
        self.projectsRootURL = projectsRootURL ?? SandboxTokens.projectsConfigRootURL()
    }

    package func configFileURL(for projectID: UUID) -> URL {
        projectsRootURL
            .appendingPathComponent(projectID.uuidString, isDirectory: false)
            .appendingPathExtension(SandboxTokens.jsonFileExtension)
    }

    package func saveProjectConfig(_ config: ProjectResourceConfig) throws {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: projectsRootURL)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(config)
        let fileURL = configFileURL(for: config.id)
        try data.write(to: fileURL, options: .atomic)
        try SandboxTokens.ensureOwnerOnlyFilePermissions(at: fileURL)
    }

    package func loadProjectConfig(id: UUID) throws -> ProjectResourceConfig? {
        let fileURL = configFileURL(for: id)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(ProjectResourceConfig.self, from: data)
    }

    package func loadAllProjectConfigs() throws -> [ProjectResourceConfig] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: projectsRootURL.path) else {
            return []
        }
        let urls = try fileManager.contentsOfDirectory(
            at: projectsRootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let decoder = JSONDecoder()
        return urls
            .filter { $0.pathExtension == SandboxTokens.jsonFileExtension }
            .compactMap { url -> ProjectResourceConfig? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(ProjectResourceConfig.self, from: data)
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    package func deleteProjectConfig(id: UUID) throws {
        let fileURL = configFileURL(for: id)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: fileURL)
    }

    package func findProjectConfig(matchingRootPath canonicalPath: String) throws -> ProjectResourceConfig? {
        let normalizedTargetPath = Self.normalizedDirectoryPath(canonicalPath)
        return try loadAllProjectConfigs().first { config in
            Self.normalizedDirectoryPath(config.rootDirectoryPath) == normalizedTargetPath
        }
    }

    @discardableResult
    package func updateProjectSecurityPolicy(
        _ policy: ProjectSecurityPolicy,
        for projectID: UUID
    ) throws -> ProjectResourceConfig? {
        guard var config = try loadProjectConfig(id: projectID) else {
            return nil
        }
        config.projectSecurityPolicy = policy
        config.allowedNetworkDomains = policy.allowedEgressDomains
        config.updatedAt = Date()
        try saveProjectConfig(config)
        return config
    }

    private static func normalizedDirectoryPath(_ path: String) -> String {
        URL(fileURLWithPath: path, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
    }
}
