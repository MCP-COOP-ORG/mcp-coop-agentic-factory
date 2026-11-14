// ABOUTME: Domain/Entities/ProjectResourceConfig.swift
// ROLE: Персистентная модель подключённого проекта (projects/<id>.json) со списком доверия и прав.
// BOUNDARIES: Запрещены прямой файловый ввод-вывод на диск и UI-состояния контроллеров.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Персистентная модель конфигурации подключённого проекта в `~/.mcp-coop/config/projects/<id>.json`.
package struct ProjectResourceConfig: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package var name: String
    package var folderURI: String
    package var rootDirectoryPath: String
    package var capabilities: WorkspaceCapability
    package var isWorkspaceOnly: Bool
    package var isTrusted: Bool
    package var allowedNetworkDomains: [String]
    package var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case folderURI
        case rootDirectoryPath
        case capabilities
        case isWorkspaceOnly
        case isTrusted
        case allowedNetworkDomains
        case updatedAt
    }

    package init(
        id: UUID = UUID(),
        name: String? = nil,
        rootDirectoryURL: URL,
        capabilities: WorkspaceCapability = .defaultProjectCapabilities,
        isWorkspaceOnly: Bool = true,
        isTrusted: Bool = false,
        allowedNetworkDomains: [String] = [],
        updatedAt: Date = Date()
    ) {
        let canonicalURL = rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        self.id = id
        self.name = name ?? canonicalURL.lastPathComponent
        self.folderURI = canonicalURL.absoluteString
        self.rootDirectoryPath = canonicalURL.path
        self.capabilities = capabilities
        self.isWorkspaceOnly = isWorkspaceOnly
        self.isTrusted = isTrusted
        self.allowedNetworkDomains = LocalPermissionTokens.normalizeDomainList(allowedNetworkDomains)
        self.updatedAt = updatedAt
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.folderURI = try container.decode(String.self, forKey: .folderURI)
        self.rootDirectoryPath = try container.decode(String.self, forKey: .rootDirectoryPath)
        self.capabilities = try container.decode(WorkspaceCapability.self, forKey: .capabilities)
        self.isWorkspaceOnly = try container.decode(Bool.self, forKey: .isWorkspaceOnly)
        self.isTrusted = try container.decodeIfPresent(Bool.self, forKey: .isTrusted) ?? false
        let decodedDomains = try container.decodeIfPresent([String].self, forKey: .allowedNetworkDomains) ?? []
        self.allowedNetworkDomains = LocalPermissionTokens.normalizeDomainList(decodedDomains)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(folderURI, forKey: .folderURI)
        try container.encode(rootDirectoryPath, forKey: .rootDirectoryPath)
        try container.encode(capabilities, forKey: .capabilities)
        try container.encode(isWorkspaceOnly, forKey: .isWorkspaceOnly)
        try container.encode(isTrusted, forKey: .isTrusted)
        try container.encode(allowedNetworkDomains, forKey: .allowedNetworkDomains)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}
