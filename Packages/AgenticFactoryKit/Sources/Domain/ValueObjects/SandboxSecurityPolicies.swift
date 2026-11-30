// ABOUTME: Domain/ValueObjects/SandboxSecurityPolicies.swift
// ROLE: Доменные политики Zero-Trust Sandbox v2: квоты ресурсов, Zero-Secret биндинги, политики браузера, аудит и живой бейдж.
// BOUNDARIES: Запрещены системные вызовы Keychain/POSIX, UI-фреймворки и зависимости от EngineSandbox.
// CONTEXT: Политики ограничения системных ресурсов (память, CPU, сеть) и изоляции переменных окружения.

package import Foundation

// MARK: - Квоты ресурсов песочницы (Anti-DoS)

/// Жёсткие квоты ресурсов на выполнение команд в Tier 1 / Tier 2 с автоматическим ограничением диапазонов.
package struct SandboxResourceQuota: Sendable, Equatable, Hashable {
    package static let cpuCountRange = SandboxSecurityTokens.minCPUCount ... SandboxSecurityTokens.maxCPUCountLimit
    package static let memoryMBRange = SandboxSecurityTokens.minMemoryMB ... SandboxSecurityTokens.maxMemoryMBLimit
    package static let timeoutSecondsRange =
        SandboxSecurityTokens.minTimeoutSeconds ... SandboxSecurityTokens.maxTimeoutSecondsLimit
    package static let outputBytesRange = SandboxSecurityTokens.minOutputBytes ... SandboxSecurityTokens
        .maxOutputBytesLimit
    package static let concurrentSandboxesRange =
        SandboxSecurityTokens.minConcurrentSandboxes ... SandboxSecurityTokens.maxConcurrentSandboxesLimit

    package static let defaultValue = SandboxResourceQuota()

    package var maxCPUCount: Int
    package var maxMemoryMB: Int
    package var commandTimeoutSeconds: Int
    package var maxOutputBytes: Int
    package var maxConcurrentSandboxes: Int

    package var commandTimeoutMilliseconds: Int {
        commandTimeoutSeconds * SandboxSecurityTokens.millisecondsPerSecond
    }

    package init(
        maxCPUCount: Int = SandboxSecurityTokens.defaultCPUCount,
        maxMemoryMB: Int = SandboxSecurityTokens.defaultMemoryMB,
        commandTimeoutSeconds: Int = SandboxSecurityTokens.defaultTimeoutSeconds,
        maxOutputBytes: Int = SandboxSecurityTokens.defaultOutputBytes,
        maxConcurrentSandboxes: Int = SandboxSecurityTokens.defaultConcurrentSandboxes
    ) {
        self.maxCPUCount = maxCPUCount
        self.maxMemoryMB = maxMemoryMB
        self.commandTimeoutSeconds = commandTimeoutSeconds
        self.maxOutputBytes = maxOutputBytes
        self.maxConcurrentSandboxes = maxConcurrentSandboxes
    }

    /// Возвращает копию квот, приведённую к допустимым безопасным границам.
    package func clamped() -> SandboxResourceQuota {
        SandboxResourceQuota(
            maxCPUCount: Self.clamp(maxCPUCount, to: Self.cpuCountRange),
            maxMemoryMB: Self.clamp(maxMemoryMB, to: Self.memoryMBRange),
            commandTimeoutSeconds: Self.clamp(commandTimeoutSeconds, to: Self.timeoutSecondsRange),
            maxOutputBytes: Self.clamp(maxOutputBytes, to: Self.outputBytesRange),
            maxConcurrentSandboxes: Self.clamp(maxConcurrentSandboxes, to: Self.concurrentSandboxesRange)
        )
    }

    private static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

extension SandboxResourceQuota: Codable {
    private enum CodingKeys: String, CodingKey {
        case maxCPUCount
        case maxMemoryMB
        case commandTimeoutSeconds
        case maxOutputBytes
        case maxConcurrentSandboxes
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try SandboxResourceQuota(
            maxCPUCount: container.decodeIfPresent(Int.self, forKey: .maxCPUCount)
                ?? SandboxSecurityTokens.defaultCPUCount,
            maxMemoryMB: container.decodeIfPresent(Int.self, forKey: .maxMemoryMB)
                ?? SandboxSecurityTokens.defaultMemoryMB,
            commandTimeoutSeconds: container.decodeIfPresent(Int.self, forKey: .commandTimeoutSeconds)
                ?? SandboxSecurityTokens.defaultTimeoutSeconds,
            maxOutputBytes: container.decodeIfPresent(Int.self, forKey: .maxOutputBytes)
                ?? SandboxSecurityTokens.defaultOutputBytes,
            maxConcurrentSandboxes: container.decodeIfPresent(Int.self, forKey: .maxConcurrentSandboxes)
                ?? SandboxSecurityTokens.defaultConcurrentSandboxes
        )
        self = decoded.clamped()
    }
}

// MARK: - Маршруты Zero-Secret Gateway

/// Декларативная привязка внешнего сервиса к Zero-Secret Reverse-Proxy без утечки Keychain-секрета в песочницу.
package struct ZeroSecretServiceBinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let serviceID: String
    package let displayName: String
    package let targetBaseURL: String
    package let allowedHost: String
    package let injectionHeaderName: String
    package let injectionHeaderValuePrefix: String
    package let envVarOverrides: [String: String]
    package let placeholderEnvVar: String
    package let keychainAccount: String
    package var isKeychainConfigured: Bool

    package var id: String {
        serviceID
    }

    package var isValidHTTPS: Bool {
        targetBaseURL.lowercased().hasPrefix(SandboxSecurityTokens.httpsSchemePrefix)
    }

    package init(
        serviceID: String,
        displayName: String,
        targetBaseURL: String,
        allowedHost: String,
        injectionHeaderName: String = "Authorization",
        injectionHeaderValuePrefix: String = "Bearer ",
        envVarOverrides: [String: String] = [:],
        placeholderEnvVar: String,
        keychainAccount: String,
        isKeychainConfigured: Bool = false
    ) {
        self.serviceID = serviceID
        self.displayName = displayName
        self.targetBaseURL = targetBaseURL
        self.allowedHost = LocalPermissionTokens.normalizeDomain(allowedHost)
        self.injectionHeaderName = injectionHeaderName
        self.injectionHeaderValuePrefix = injectionHeaderValuePrefix
        self.envVarOverrides = envVarOverrides
        self.placeholderEnvVar = placeholderEnvVar
        self.keychainAccount = keychainAccount
        self.isKeychainConfigured = isKeychainConfigured
    }
}

// MARK: - Политики сети и браузера проекта

/// Политика обработки загрузок файлов в изолированном браузере `[SA-4]`.
package enum BrowserDownloadPolicy: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case denyAll
    case quarantineWithApproval
    case quarantineAuto

    package static let defaultForUntrusted: Self = .denyAll
    package static let defaultForTrusted: Self = .quarantineWithApproval

    package var id: String {
        rawValue
    }
}

/// Проектная политика сетевого выхода (Egress) и правил `[SA-4]` браузера.
package struct ProjectSecurityPolicy: Sendable, Equatable, Hashable {
    package static let defaultValue = ProjectSecurityPolicy()

    package var allowedEgressDomains: [String]
    package var browserAllowedDomains: [String]
    package var browserBlockedDomains: [String]
    package var browserDownloadPolicy: BrowserDownloadPolicy

    package init(
        allowedEgressDomains: [String] = [],
        browserAllowedDomains: [String] = [],
        browserBlockedDomains: [String] = [],
        browserDownloadPolicy: BrowserDownloadPolicy = .denyAll
    ) {
        self.allowedEgressDomains = LocalPermissionTokens.normalizeDomainList(allowedEgressDomains)
        self.browserAllowedDomains = LocalPermissionTokens.normalizeDomainList(browserAllowedDomains)
        self.browserBlockedDomains = LocalPermissionTokens.normalizeDomainList(browserBlockedDomains)
        self.browserDownloadPolicy = browserDownloadPolicy
    }
}

extension ProjectSecurityPolicy: Codable {
    private enum CodingKeys: String, CodingKey {
        case allowedEgressDomains
        case browserAllowedDomains
        case browserBlockedDomains
        case browserDownloadPolicy
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let egress = try container.decodeIfPresent([String].self, forKey: .allowedEgressDomains) ?? []
        let allowed = try container.decodeIfPresent([String].self, forKey: .browserAllowedDomains) ?? []
        let blocked = try container.decodeIfPresent([String].self, forKey: .browserBlockedDomains) ?? []
        let downloadPolicy = try container.decodeIfPresent(
            BrowserDownloadPolicy.self,
            forKey: .browserDownloadPolicy
        ) ?? .denyAll

        self.init(
            allowedEgressDomains: egress,
            browserAllowedDomains: allowed,
            browserBlockedDomains: blocked,
            browserDownloadPolicy: downloadPolicy
        )
    }
}

// MARK: - События аудита безопасности и живой индикатор контура

/// Типизированный классификатор инцидентов и защитных срабатываний Zero-Trust контуров.
package enum SecurityAuditEventKind: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case pathBoundaryBlocked
    case protectedPathBlocked
    case egressDomainBlocked
    case ssrfBlocked
    case secretExfiltrationAttempt
    case dlpSecretRedacted
    case quotaExceeded
    case tierFallback
    case browserPolicyBlocked
    case browserPromptInjectionStripped
    case microVMFailClosed

    package var id: String {
        rawValue
    }

    package var isHighSeverity: Bool {
        switch self {
        case .pathBoundaryBlocked,
             .protectedPathBlocked,
             .ssrfBlocked,
             .secretExfiltrationAttempt,
             .microVMFailClosed:
            true
        case .egressDomainBlocked,
             .dlpSecretRedacted,
             .quotaExceeded,
             .tierFallback,
             .browserPolicyBlocked,
             .browserPromptInjectionStripped:
            false
        }
    }
}

/// Запись append-only журнала аудита безопасности (`security-audit.jsonl`).
package struct SecurityAuditEvent: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: UUID
    package let timestamp: Date
    package let sessionID: UUID?
    package let kind: SecurityAuditEventKind
    package let summary: String
    package let target: String?
    package let tier: SandboxTier?
    package let metadata: [String: String]

    package init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        sessionID: UUID? = nil,
        kind: SecurityAuditEventKind,
        summary: String,
        target: String? = nil,
        tier: SandboxTier? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.sessionID = sessionID
        self.kind = kind
        self.summary = summary
        self.target = target
        self.tier = tier
        self.metadata = metadata
    }
}

/// Компактное состояние живого UI-бейджа активного контура изоляции и счётчика угроз.
package struct ActiveSandboxContourBadge: Codable, Sendable, Equatable, Hashable {
    package static let initial = ActiveSandboxContourBadge(
        tier: .seatbeltProcess,
        isShadowDryRunActive: false,
        blockedThreatsCount: 0,
        latestEventKind: nil
    )

    package let tier: SandboxTier
    package let isShadowDryRunActive: Bool
    package let blockedThreatsCount: Int
    package let latestEventKind: SecurityAuditEventKind?

    package init(
        tier: SandboxTier,
        isShadowDryRunActive: Bool = false,
        blockedThreatsCount: Int = 0,
        latestEventKind: SecurityAuditEventKind? = nil
    ) {
        self.tier = tier
        self.isShadowDryRunActive = isShadowDryRunActive
        self.blockedThreatsCount = max(0, blockedThreatsCount)
        self.latestEventKind = latestEventKind
    }
}
