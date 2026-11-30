// ABOUTME: Domain/Contracts/SandboxRuntimeContracts.swift
// ROLE: Унифицированный AAIF OpenSandbox-совместимый контракт песочницы, снимки здоровья и статусы OCI-образа.
// BOUNDARIES: Запрещены импорты Virtualization, Containerization, POSIX и UI-фреймворков.
// CONTEXT: Стандартизированный порт песочницы OpenSandbox для запуска изолированных процессов и микро-ВМ.

package import Foundation

/// Идентификатор изолированной сессии песочницы.
package typealias SandboxSessionID = UUID

/// Состояние OCI-образа для Tier 2 Micro-VM рантайма.
package enum OCIImageStatusSnapshot: Codable, Sendable, Equatable, Hashable {
    case notInstalled
    case pulling(progress: Double)
    case ready(reference: String, digest: String, totalBytes: Int64)
    case unavailable(reason: String)
    case failed(message: String)

    package var isReady: Bool {
        if case .ready = self {
            return true
        }
        return false
    }

    package var isBusy: Bool {
        if case .pulling = self {
            return true
        }
        return false
    }
}

/// Снимок готовности и нагрузки конкретного бэкенда песочницы.
package struct SandboxRuntimeHealthSnapshot: Codable, Sendable, Equatable, Hashable {
    package let tier: SandboxTier
    package let isAvailable: Bool
    package let imageStatus: OCIImageStatusSnapshot?
    package let activeSessionCount: Int
    package let detailMessage: String?
    package let checkedAt: Date

    package init(
        tier: SandboxTier,
        isAvailable: Bool,
        imageStatus: OCIImageStatusSnapshot? = nil,
        activeSessionCount: Int = 0,
        detailMessage: String? = nil,
        checkedAt: Date = Date()
    ) {
        self.tier = tier
        self.isAvailable = isAvailable
        self.imageStatus = imageStatus
        self.activeSessionCount = max(0, activeSessionCount)
        self.detailMessage = detailMessage
        self.checkedAt = checkedAt
    }
}

/// Запрос на создание изолированной сессии песочницы (OpenSandbox Create).
package struct SandboxSessionCreateRequest: Codable, Sendable, Equatable, Hashable {
    package let sessionID: SandboxSessionID
    package let workspaceAuthority: WorkspaceAuthority
    package let resourceQuota: SandboxResourceQuota
    package let isReadOnlyWorkspace: Bool
    package let ociImageReference: String?
    package let egressProxyEndpoint: SandboxEgressProxyEndpoint?
    package let zeroSecretEnvironment: [String: String]
    package let zeroSecretGatewayPort: UInt16?

    package init(
        sessionID: SandboxSessionID = UUID(),
        workspaceAuthority: WorkspaceAuthority,
        resourceQuota: SandboxResourceQuota = .defaultValue,
        isReadOnlyWorkspace: Bool = false,
        ociImageReference: String? = nil,
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
        zeroSecretEnvironment: [String: String] = [:],
        zeroSecretGatewayPort: UInt16? = nil
    ) {
        self.sessionID = sessionID
        self.workspaceAuthority = workspaceAuthority
        self.resourceQuota = resourceQuota.clamped()
        self.isReadOnlyWorkspace = isReadOnlyWorkspace
        self.ociImageReference = ociImageReference
        self.egressProxyEndpoint = egressProxyEndpoint
        self.zeroSecretEnvironment = zeroSecretEnvironment
        self.zeroSecretGatewayPort = zeroSecretGatewayPort
    }
}

/// Дескриптор активной сессии песочницы.
package struct SandboxSessionHandle: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let sessionID: SandboxSessionID
    package let tier: SandboxTier
    package let workspaceRootPath: String
    package let isReadOnlyWorkspace: Bool
    package let createdAt: Date

    package var id: SandboxSessionID {
        sessionID
    }

    package init(
        sessionID: SandboxSessionID,
        tier: SandboxTier,
        workspaceRootPath: String,
        isReadOnlyWorkspace: Bool = false,
        createdAt: Date = Date()
    ) {
        self.sessionID = sessionID
        self.tier = tier
        self.workspaceRootPath = workspaceRootPath
        self.isReadOnlyWorkspace = isReadOnlyWorkspace
        self.createdAt = createdAt
    }
}

/// Запрос на выполнение команды внутри активной сессии песочницы (OpenSandbox Exec).
package struct SandboxExecRequest: Codable, Sendable, Equatable, Hashable {
    package let sessionID: SandboxSessionID
    package let commandSpec: SandboxCommandSpec
    package let resourceQuota: SandboxResourceQuota

    package init(
        sessionID: SandboxSessionID,
        commandSpec: SandboxCommandSpec,
        resourceQuota: SandboxResourceQuota = .defaultValue
    ) {
        self.sessionID = sessionID
        self.commandSpec = commandSpec
        self.resourceQuota = resourceQuota.clamped()
    }
}

/// Унифицированный AAIF `OpenSandbox`-совместимый порт управления песочницей (Tier 1 Seatbelt / Tier 2 OCI Micro-VM).
package protocol SandboxRuntimePort: Sendable {
    func createSession(_ request: SandboxSessionCreateRequest) async throws(SandboxExecutionError)
        -> SandboxSessionHandle
    func execute(_ request: SandboxExecRequest) async throws(SandboxExecutionError) -> SandboxExecutionResult
    func destroySession(sessionID: SandboxSessionID) async
}
