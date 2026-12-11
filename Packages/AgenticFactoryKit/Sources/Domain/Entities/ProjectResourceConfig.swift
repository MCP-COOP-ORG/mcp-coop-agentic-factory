// ABOUTME: Domain/Entities/ProjectResourceConfig.swift
// ROLE: Персистентная модель подключённого проекта (projects/<id>.json) со списком доверия и прав.
// BOUNDARIES: Запрещены прямой файловый ввод-вывод на диск и UI-состояния контроллеров.
// CONTEXT: Персистентная конфигурация проекта с правилами доверия, белыми списками путей и ограничениями.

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
    package var projectSecurityPolicy: ProjectSecurityPolicy
    package var maxDelegationDepth: Int {
        didSet {
            maxDelegationDepth = Self.clampedDelegationDepth(maxDelegationDepth)
        }
    }

    package var ambientRoutinePolicy: AmbientRoutinePolicy
    package var updatedAt: Date

    /// Единый источник истины — `projectSecurityPolicy.allowedEgressDomains`.
    package var allowedNetworkDomains: [String] {
        get { projectSecurityPolicy.allowedEgressDomains }
        set { projectSecurityPolicy.allowedEgressDomains = LocalPermissionTokens.normalizeDomainList(newValue) }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case folderURI
        case rootDirectoryPath
        case capabilities
        case isWorkspaceOnly
        case isTrusted
        case allowedNetworkDomains
        case projectSecurityPolicy
        case maxDelegationDepth
        case ambientRoutinePolicy
        case updatedAt
    }

    /// Ограничивает глубину делегирования допустимым диапазоном `0...maxConfigurableDelegationDepth`.
    package static func clampedDelegationDepth(_ depth: Int) -> Int {
        min(max(AgentToolTokens.minDelegationDepth, depth), AgentToolTokens.maxConfigurableDelegationDepth)
    }

    package init(
        id: UUID = UUID(),
        name: String? = nil,
        rootDirectoryURL: URL,
        capabilities: WorkspaceCapability = .defaultProjectCapabilities,
        isWorkspaceOnly: Bool = true,
        isTrusted: Bool = false,
        allowedNetworkDomains: [String] = [],
        projectSecurityPolicy: ProjectSecurityPolicy? = nil,
        maxDelegationDepth: Int = AgentToolTokens.defaultMaxDelegationDepth,
        ambientRoutinePolicy: AmbientRoutinePolicy = .disabled,
        updatedAt: Date = Date()
    ) {
        let canonicalURL = rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let normalizedDomains = LocalPermissionTokens.normalizeDomainList(allowedNetworkDomains)
        self.id = id
        self.name = name ?? canonicalURL.lastPathComponent
        self.folderURI = canonicalURL.absoluteString
        self.rootDirectoryPath = canonicalURL.path
        self.capabilities = capabilities
        self.isWorkspaceOnly = isWorkspaceOnly
        self.isTrusted = isTrusted
        if var explicitPolicy = projectSecurityPolicy {
            if explicitPolicy.allowedEgressDomains.isEmpty, !normalizedDomains.isEmpty {
                explicitPolicy.allowedEgressDomains = normalizedDomains
            }
            self.projectSecurityPolicy = explicitPolicy
        } else {
            self.projectSecurityPolicy = ProjectSecurityPolicy(
                allowedEgressDomains: normalizedDomains,
                browserDownloadPolicy: isTrusted ? .defaultForTrusted : .defaultForUntrusted
            )
        }
        self.maxDelegationDepth = Self.clampedDelegationDepth(maxDelegationDepth)
        self.ambientRoutinePolicy = ambientRoutinePolicy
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
        let decodedTrusted = try container.decodeIfPresent(Bool.self, forKey: .isTrusted) ?? false
        self.isTrusted = decodedTrusted
        let legacyDomains = try container.decodeIfPresent([String].self, forKey: .allowedNetworkDomains) ?? []
        let normalizedLegacy = LocalPermissionTokens.normalizeDomainList(legacyDomains)
        if var decodedPolicy = try container.decodeIfPresent(
            ProjectSecurityPolicy.self,
            forKey: .projectSecurityPolicy
        ) {
            if decodedPolicy.allowedEgressDomains.isEmpty, !normalizedLegacy.isEmpty {
                decodedPolicy.allowedEgressDomains = normalizedLegacy
            }
            self.projectSecurityPolicy = decodedPolicy
        } else {
            self.projectSecurityPolicy = ProjectSecurityPolicy(
                allowedEgressDomains: normalizedLegacy,
                browserDownloadPolicy: decodedTrusted ? .defaultForTrusted : .defaultForUntrusted
            )
        }
        let decodedDepth = try container.decodeIfPresent(Int.self, forKey: .maxDelegationDepth)
            ?? AgentToolTokens.defaultMaxDelegationDepth
        self.maxDelegationDepth = Self.clampedDelegationDepth(decodedDepth)
        self.ambientRoutinePolicy = try container.decodeIfPresent(
            AmbientRoutinePolicy.self,
            forKey: .ambientRoutinePolicy
        ) ?? .disabled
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
        try container.encode(projectSecurityPolicy, forKey: .projectSecurityPolicy)
        try container.encode(maxDelegationDepth, forKey: .maxDelegationDepth)
        try container.encode(ambientRoutinePolicy, forKey: .ambientRoutinePolicy)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}
