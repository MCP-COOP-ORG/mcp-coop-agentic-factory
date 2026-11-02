//
//  CleanEnvironmentBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Построитель стерильного окружения дочерних процессов (Clean ENV), исключающий утечку секретов хоста из ProcessInfo.processInfo.environment и блокирующий переопределение критических переменных песочницы (AC-6 / Zero-Trust / Sendable / Zero Magic)
//

import Foundation

/// Построитель стерильного словаря переменных окружения (`Clean ENV`) для изолированных процессов и хуков (`AC-6`).
/// Принципиально не обращается к `ProcessInfo.processInfo.environment`, предотвращая утечку `SSH_AUTH_SOCK`,
/// облачных ключей (`AWS_*`), токенов (`*_TOKEN`, `*_API_KEY`) и паролей хост-системы в дочерние процессы.
nonisolated public struct CleanEnvironmentBuilder: Sendable {
    // MARK: - Запрещённые паттерны секретов и защищённые ключи (Zero Magic Strings)

    /// Подстроки в именах переменных окружения (в верхнем регистре), которые категорически запрещено пробрасывать через `additionalEnvironment`.
    public static let blockedSecretKeySubstrings: [String] = [
        "TOKEN",
        "SECRET",
        "KEY",
        "PASSWORD",
        "CREDENTIAL",
        "SSH_AUTH_SOCK",
        "AWS_"
    ]

    /// Критические системные ключи песочницы, которые не могут быть переопределены через `additionalEnvironment`.
    public static let immutableSandboxEnvironmentKeys: Set<String> = [
        SandboxTokens.envKeyHome,
        SandboxTokens.envKeyPath,
        SandboxTokens.envKeyWorkspaceRoot
    ]

    public init() {}

    // MARK: - Формирование стерильного окружения (AC-6)

    /// Собирает стерильный словарь переменных окружения для заданной рабочей области `WorkspaceAuthority` и роли агента `AgentActorTag`.
    public func buildEnvironment(
        for authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        sessionTempDirectoryURL: URL,
        additionalEnvironment: [String: String] = [:]
    ) -> [String: String] {
        let sandboxHomePath = "\(authority.rootDirectoryPath)\(SandboxTokens.pathSeparator)\(SandboxTokens.sandboxHomeSubfolderName)"
        var environment: [String: String] = [
            SandboxTokens.envKeyPath: SandboxTokens.defaultSafePathValue,
            SandboxTokens.envKeyLang: SandboxTokens.defaultLocaleValue,
            SandboxTokens.envKeyHome: sandboxHomePath,
            SandboxTokens.envKeyTmpdir: sessionTempDirectoryURL.path,
            SandboxTokens.envKeyWorkspaceRoot: authority.rootDirectoryPath,
            SandboxTokens.envKeyAgentTag: actorTag.code,
            SandboxTokens.envKeySessionID: authority.sessionID.uuidString,
            SandboxTokens.envKeyIsScratch: authority.mode.isScratch
                ? SandboxTokens.booleanTrueLiteral
                : SandboxTokens.booleanFalseLiteral
        ]

        for (rawKey, value) in additionalEnvironment {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isAllowedAdditionalEnvironmentKey(trimmedKey) else {
                continue
            }
            environment[trimmedKey] = value
        }

        return environment
    }

    // MARK: - Фильтрация пользовательских ключей окружения

    /// Проверяет, допустима ли дополнительная переменная окружения (не содержит секретных паттернов и не переопределяет `HOME`, `PATH`, `MCP_COOP_WORKSPACE_ROOT`).
    public static func isAllowedAdditionalEnvironmentKey(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return false
        }
        let uppercased = trimmed.uppercased()
        guard !immutableSandboxEnvironmentKeys.contains(uppercased) else {
            return false
        }
        for blockedSubstring in blockedSecretKeySubstrings {
            if uppercased.contains(blockedSubstring) {
                return false
            }
        }
        return true
    }
}
