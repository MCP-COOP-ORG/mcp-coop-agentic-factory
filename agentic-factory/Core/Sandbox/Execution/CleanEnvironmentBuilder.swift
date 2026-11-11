//
//  CleanEnvironmentBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Построитель стерильного окружения дочерних процессов (Clean ENV) с поддержкой безопасной инжекции секретов MCP-серверов (AC-3, AC-6 / Zero-Trust / Sendable / Zero Magic)
//

import Foundation

/// Построитель стерильного словаря переменных окружения (`Clean ENV`) для процессов песочницы и MCP-серверов (`AC-3`, `AC-6`).
nonisolated public struct CleanEnvironmentBuilder: Sendable {
    // MARK: - Запрещённые паттерны секретов и защищённые ключи (Zero Magic Strings)

    public static let blockedSecretKeySubstrings: [String] = [
        "TOKEN", "SECRET", "KEY", "PASSWORD", "CREDENTIAL", "SSH_AUTH_SOCK", "AWS_"
    ]

    public static let blockedLinkerPrefixes: [String] = ["DYLD_", "LD_"]

    public static let immutableSandboxEnvironmentKeys: Set<String> = [
        SandboxTokens.envKeyHome, SandboxTokens.envKeyPath, SandboxTokens.envKeyWorkspaceRoot,
        SandboxTokens.envKeyGitAuthorName, SandboxTokens.envKeyGitAuthorEmail,
        SandboxTokens.envKeyGitCommitterName, SandboxTokens.envKeyGitCommitterEmail
    ]

    private enum GitTokens {
        static let userSectionHeader = "[user]"
        static let sectionStartChar: Character = "["
        static let keyValueSeparator: Character = "="
        static let commentHashChar: Character = "#"
        static let commentSemicolonChar: Character = ";"
        static let doubleQuoteChar: Character = "\""
        static let nameKey = "name"
        static let emailKey = "email"
    }

    private let userHomeDirectoryURL: URL

    public init(userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.userHomeDirectoryURL = userHomeDirectoryURL
    }

    // MARK: - Формирование стерильного окружения (AC-3, AC-6)

    /// Собирает стерильный словарь переменных окружения с опциональной передачей `scopedServerSecrets` для MCP и `egressProxyEndpoint` (`AC-3`, `AC-7`).
    public func buildEnvironment(
        for authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        sessionTempDirectoryURL: URL? = nil,
        additionalEnvironment: [String: String] = [:],
        scopedServerSecrets: [String: String] = [:],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> [String: String] {
        let sandboxHomePath = "\(authority.rootDirectoryPath)\(SandboxTokens.pathSeparator)\(SandboxTokens.sandboxHomeSubfolderName)"
        let tempPath = sessionTempDirectoryURL?.path ?? FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)", isDirectory: true
        ).path

        var environment: [String: String] = [
            SandboxTokens.envKeyPath: SandboxTokens.defaultSafePathValue,
            SandboxTokens.envKeyLang: SandboxTokens.defaultLocaleValue,
            SandboxTokens.envKeyHome: sandboxHomePath,
            SandboxTokens.envKeyTmpdir: tempPath,
            SandboxTokens.envKeyWorkspaceRoot: authority.rootDirectoryPath,
            SandboxTokens.envKeyAgentTag: actorTag.code,
            SandboxTokens.envKeySessionID: authority.sessionID.uuidString,
            SandboxTokens.envKeyIsScratch: authority.mode.isScratch ? SandboxTokens.booleanTrueLiteral : SandboxTokens.booleanFalseLiteral
        ]

        let gitIdentity = Self.resolveGitUserIdentity(workspaceRootURL: authority.rootDirectoryURL, userHomeDirectoryURL: userHomeDirectoryURL)
        if let authorName = gitIdentity.name {
            environment[SandboxTokens.envKeyGitAuthorName] = authorName
            environment[SandboxTokens.envKeyGitCommitterName] = authorName
        }
        if let authorEmail = gitIdentity.email {
            environment[SandboxTokens.envKeyGitAuthorEmail] = authorEmail
            environment[SandboxTokens.envKeyGitCommitterEmail] = authorEmail
        }

        // Пользовательские переменные окружения общего назначения с фильтрацией секретов
        for (rawKey, value) in additionalEnvironment {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isAllowedAdditionalEnvironmentKey(trimmedKey) else { continue }
            environment[trimmedKey] = value
        }

        // Изолированные секреты конкретного MCP-сервера без блокировки по KEY/TOKEN, но с защитой от DYLD_/LD_ инъекций
        for (rawKey, value) in scopedServerSecrets {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isAllowedScopedSecretKey(trimmedKey) else { continue }
            environment[trimmedKey] = value
        }

        // Инжекция реквизитов сессионного loopback-прокси поверх любых пользовательских ключей (AC-7).
        if let egressProxyEndpoint {
            let proxyURL = egressProxyEndpoint.proxyURLString
            environment[SandboxTokens.envKeyHTTPProxy] = proxyURL
            environment[SandboxTokens.envKeyHTTPSProxy] = proxyURL
            environment[SandboxTokens.envKeyAllProxy] = proxyURL
            environment[SandboxTokens.envKeyHTTPProxyLowercase] = proxyURL
            environment[SandboxTokens.envKeyHTTPSProxyLowercase] = proxyURL
            environment[SandboxTokens.envKeyAllProxyLowercase] = proxyURL
            environment[SandboxTokens.envKeyNoProxy] = SandboxTokens.emptyEnvironmentValue
            environment[SandboxTokens.envKeyNoProxyLowercase] = SandboxTokens.emptyEnvironmentValue
        }

        return environment
    }

    /// Упрощённый вызов построителя окружения для MCP-серверов.
    public func buildEnvironment(
        for authority: WorkspaceAuthority,
        additionalEnvironment: [String: String] = [:],
        scopedServerSecrets: [String: String] = [:],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> [String: String] {
        buildEnvironment(
            for: authority,
            actorTag: .mainAgent,
            sessionTempDirectoryURL: nil,
            additionalEnvironment: additionalEnvironment,
            scopedServerSecrets: scopedServerSecrets,
            egressProxyEndpoint: egressProxyEndpoint
        )
    }

    /// Упрощённый вызов построителя окружения со вложенным словарём секретов по серверам (`["github": ["GITHUB_TOKEN": "ghp_..."]]`).
    public func buildEnvironment(
        for authority: WorkspaceAuthority,
        additionalEnvironment: [String: String] = [:],
        scopedServerSecretsByServer: [String: [String: String]],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> [String: String] {
        let flattened = scopedServerSecretsByServer.values.reduce(into: [String: String]()) { acc, next in
            for (k, v) in next { acc[k] = v }
        }
        return buildEnvironment(
            for: authority,
            additionalEnvironment: additionalEnvironment,
            scopedServerSecrets: flattened,
            egressProxyEndpoint: egressProxyEndpoint
        )
    }

    /// Разрешает плейсхолдеры вида `${SECRET_KEY}` в строке на значения из переданного словаря секретов (`AC-4`).
    public static func resolvePlaceholders(in template: String, secrets: [String: String]) -> String {
        var result = template
        for (key, val) in secrets {
            result = result.replacingOccurrences(of: "${\(key)}", with: val)
        }
        return result
    }

    // MARK: - Валидация ключей переменных окружения

    public static func isAllowedAdditionalEnvironmentKey(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let uppercased = trimmed.uppercased()
        guard !immutableSandboxEnvironmentKeys.contains(uppercased) else { return false }
        for blockedSubstring in blockedSecretKeySubstrings {
            if uppercased.contains(blockedSubstring) { return false }
        }
        return true
    }

    public static func isAllowedScopedSecretKey(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let uppercased = trimmed.uppercased()
        guard !immutableSandboxEnvironmentKeys.contains(uppercased) else { return false }
        for prefix in blockedLinkerPrefixes {
            if uppercased.hasPrefix(prefix) { return false }
        }
        return true
    }

    // MARK: - Безопасное чтение user.name и user.email из .gitconfig

    public static func resolveGitUserIdentity(
        workspaceRootURL: URL,
        userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> (name: String?, email: String?) {
        let candidateURLs: [URL] = [
            workspaceRootURL.appendingPathComponent(ProtectedPathPolicy.gitConfigSubpath, isDirectory: false),
            userHomeDirectoryURL.appendingPathComponent(SandboxTokens.globalGitConfigFileName, isDirectory: false),
            userHomeDirectoryURL.appendingPathComponent(SandboxTokens.xdgGitConfigSubpath, isDirectory: false)
        ]
        var resolvedName: String?
        var resolvedEmail: String?

        for configURL in candidateURLs {
            let parsed = parseGitConfigUserSection(at: configURL)
            if resolvedName == nil, let name = parsed.name, !name.isEmpty { resolvedName = name }
            if resolvedEmail == nil, let email = parsed.email, !email.isEmpty { resolvedEmail = email }
            if resolvedName != nil, resolvedEmail != nil { break }
        }
        return (resolvedName, resolvedEmail)
    }

    private static func parseGitConfigUserSection(at fileURL: URL) -> (name: String?, email: String?) {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return (nil, nil) }
        var isInsideUserSection = false
        var foundName: String?
        var foundEmail: String?

        for rawLine in content.components(separatedBy: .newlines) {
            let trimmedLine = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedLine.isEmpty,
                  !trimmedLine.hasPrefix(String(GitTokens.commentHashChar)),
                  !trimmedLine.hasPrefix(String(GitTokens.commentSemicolonChar)) else { continue }

            if trimmedLine.hasPrefix(String(GitTokens.sectionStartChar)) {
                isInsideUserSection = (trimmedLine.lowercased() == GitTokens.userSectionHeader)
                continue
            }
            guard isInsideUserSection, let separatorIndex = trimmedLine.firstIndex(of: GitTokens.keyValueSeparator) else { continue }
            let key = trimmedLine[..<separatorIndex].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let rawValue = trimmedLine[trimmedLine.index(after: separatorIndex)...]
            let cleaned = stripOptionalQuotesAndComments(from: String(rawValue))
            guard !cleaned.isEmpty else { continue }

            if key == GitTokens.nameKey, foundName == nil { foundName = cleaned }
            else if key == GitTokens.emailKey, foundEmail == nil { foundEmail = cleaned }
        }
        return (foundName, foundEmail)
    }

    private static func stripOptionalQuotesAndComments(from rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2, trimmed.first == GitTokens.doubleQuoteChar, trimmed.last == GitTokens.doubleQuoteChar {
            return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var resultScalars: [Character] = []
        for char in trimmed {
            if char == GitTokens.commentHashChar || char == GitTokens.commentSemicolonChar { break }
            resultScalars.append(char)
        }
        return String(resultScalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
