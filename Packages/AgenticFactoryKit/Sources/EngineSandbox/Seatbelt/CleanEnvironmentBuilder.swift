// ABOUTME: EngineSandbox/Seatbelt/CleanEnvironmentBuilder.swift
// ROLE: Построитель стерильного окружения дочерних процессов (Clean ENV) с безопасной инжекцией секретов MCP и реквизитов прокси.
// BOUNDARIES: Запрещены запуск подпроцессов, чтение Keychain напрямую и проброс родительского ProcessInfo.environment.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation

/// Построитель стерильного словаря переменных окружения (`Clean ENV`) для процессов песочницы и MCP-серверов.
package struct CleanEnvironmentBuilder: Sendable {
    // MARK: - Запрещённые паттерны секретов и неизменяемые ключи песочницы

    package static let blockedSecretKeySubstrings: [String] = [
        "TOKEN", "SECRET", "KEY", "PASSWORD", "CREDENTIAL", "SSH_AUTH_SOCK", "AWS_"
    ]

    package static let blockedLinkerPrefixes: [String] = ["DYLD_", "LD_"]

    package static let immutableSandboxEnvironmentKeys: Set<String> = [
        SandboxTokens.envKeyHome,
        SandboxTokens.envKeyPath,
        SandboxTokens.envKeyWorkspaceRoot,
        SandboxTokens.envKeyGitAuthorName,
        SandboxTokens.envKeyGitAuthorEmail,
        SandboxTokens.envKeyGitCommitterName,
        SandboxTokens.envKeyGitCommitterEmail
    ]

    private enum GitConfigTokens {
        static let userSectionHeader = "[user]"
        static let sectionStartChar: Character = "["
        static let keyValueSeparator: Character = "="
        static let commentHashChar: Character = "#"
        static let commentSemicolonChar: Character = ";"
        static let doubleQuoteChar: Character = "\""
        static let nameKey = "name"
        static let emailKey = "email"
        // periphery:ignore
        static let placeholderPrefix = "${"
        // periphery:ignore
        static let placeholderSuffix = "}"
    }

    private let userHomeDirectoryURL: URL

    package init(userHomeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.userHomeDirectoryURL = userHomeDirectoryURL
    }

    // MARK: - Подготовка сессионной временной директории (DRY SSOT)

    /// Создаёт изолированную сессионную временную папку `/tmp/mcp-coop-session-<UUID>` с правами `0o700`.
    package static func prepareSessionTempDirectory(
        for authority: WorkspaceAuthority
    ) throws(SandboxExecutionError) -> URL {
        let baseTempURL = FileManager.default.temporaryDirectory
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let sessionTempURL = baseTempURL.appendingPathComponent(
            "\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)",
            isDirectory: true
        )
        do {
            try SandboxTokens.ensureOwnerOnlyDirectory(at: sessionTempURL)
            return sessionTempURL.resolvingSymlinksInPath().standardizedFileURL
        } catch {
            throw .scratchDirectoryCreationFailed(reason: error.localizedDescription)
        }
    }

    // MARK: - Формирование стерильного окружения

    /// Собирает стерильный словарь переменных окружения с опциональной передачей `scopedServerSecrets` и
    /// `egressProxyEndpoint`.
    package func buildEnvironment(
        for authority: WorkspaceAuthority,
        actorTag: AgentActorTag = .mainAgent,
        sessionTempDirectoryURL: URL? = nil,
        additionalEnvironment: [String: String] = [:],
        scopedServerSecrets: [String: String] = [:],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> [String: String] {
        let sandboxHomePath = "\(authority.rootDirectoryPath)\(SandboxTokens.pathSeparator)\(SandboxTokens.sandboxHomeSubfolderName)"
        let tempPath = sessionTempDirectoryURL?.path ?? FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(SandboxTokens.tempDirectoryPrefix)\(authority.sessionID.uuidString)",
            isDirectory: true
        ).path

        var environment: [String: String] = [
            SandboxTokens.envKeyPath: SandboxTokens.defaultSafePathValue,
            SandboxTokens.envKeyLang: SandboxTokens.defaultLocaleValue,
            SandboxTokens.envKeyHome: sandboxHomePath,
            SandboxTokens.envKeyTmpdir: tempPath,
            SandboxTokens.envKeyWorkspaceRoot: authority.rootDirectoryPath,
            SandboxTokens.envKeyAgentTag: actorTag.code,
            SandboxTokens.envKeySessionID: authority.sessionID.uuidString,
            SandboxTokens.envKeyIsScratch: authority.mode.isScratch
                ? SandboxTokens.booleanTrueLiteral
                : SandboxTokens.booleanFalseLiteral
        ]

        let gitIdentity = Self.resolveGitUserIdentity(
            workspaceRootURL: authority.rootDirectoryURL,
            userHomeDirectoryURL: userHomeDirectoryURL
        )
        if let authorName = gitIdentity.name {
            environment[SandboxTokens.envKeyGitAuthorName] = authorName
            environment[SandboxTokens.envKeyGitCommitterName] = authorName
        }
        if let authorEmail = gitIdentity.email {
            environment[SandboxTokens.envKeyGitAuthorEmail] = authorEmail
            environment[SandboxTokens.envKeyGitCommitterEmail] = authorEmail
        }

        for (rawKey, value) in additionalEnvironment {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isAllowedAdditionalEnvironmentKey(trimmedKey) else { continue }
            environment[trimmedKey] = value
        }

        for (rawKey, value) in scopedServerSecrets {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard Self.isAllowedScopedSecretKey(trimmedKey) else { continue }
            environment[trimmedKey] = value
        }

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
    // periphery:ignore
    package func buildEnvironment(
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

    /// Упрощённый вызов построителя окружения со вложенным словарём секретов по серверам.
    // periphery:ignore
    package func buildEnvironment(
        for authority: WorkspaceAuthority,
        additionalEnvironment: [String: String] = [:],
        scopedServerSecretsByServer: [String: [String: String]],
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> [String: String] {
        let flattened = scopedServerSecretsByServer.values.reduce(into: [String: String]()) { acc, next in
            for (key, value) in next {
                acc[key] = value
            }
        }
        return buildEnvironment(
            for: authority,
            additionalEnvironment: additionalEnvironment,
            scopedServerSecrets: flattened,
            egressProxyEndpoint: egressProxyEndpoint
        )
    }

    /// Разрешает плейсхолдеры вида `${SECRET_KEY}` в строке на значения из словаря секретов.
    // periphery:ignore
    package static func resolvePlaceholders(in template: String, secrets: [String: String]) -> String {
        var result = template
        for (key, value) in secrets {
            let token = "\(GitConfigTokens.placeholderPrefix)\(key)\(GitConfigTokens.placeholderSuffix)"
            result = result.replacingOccurrences(of: token, with: value)
        }
        return result
    }

    // MARK: - Валидация ключей переменных окружения

    package static func isAllowedAdditionalEnvironmentKey(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let uppercased = trimmed.uppercased()
        guard !immutableSandboxEnvironmentKeys.contains(uppercased) else { return false }
        for prefix in blockedLinkerPrefixes where uppercased.hasPrefix(prefix) {
            return false
        }
        for blockedSubstring in blockedSecretKeySubstrings where uppercased.contains(blockedSubstring) {
            return false
        }
        return true
    }

    package static func isAllowedScopedSecretKey(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let uppercased = trimmed.uppercased()
        guard !immutableSandboxEnvironmentKeys.contains(uppercased) else { return false }
        for prefix in blockedLinkerPrefixes where uppercased.hasPrefix(prefix) {
            return false
        }
        return true
    }

    // MARK: - Безопасное чтение user.name и user.email из .gitconfig

    package static func resolveGitUserIdentity(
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
            if resolvedName == nil, let name = parsed.name, !name.isEmpty {
                resolvedName = name
            }
            if resolvedEmail == nil, let email = parsed.email, !email.isEmpty {
                resolvedEmail = email
            }
            if resolvedName != nil, resolvedEmail != nil {
                break
            }
        }
        return (resolvedName, resolvedEmail)
    }

    private static func parseGitConfigUserSection(at fileURL: URL) -> (name: String?, email: String?) {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return (nil, nil)
        }
        var isInsideUserSection = false
        var foundName: String?
        var foundEmail: String?

        for rawLine in content.components(separatedBy: .newlines) {
            let trimmedLine = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedLine.isEmpty,
                  trimmedLine.first != GitConfigTokens.commentHashChar,
                  trimmedLine.first != GitConfigTokens.commentSemicolonChar else {
                continue
            }

            if trimmedLine.first == GitConfigTokens.sectionStartChar {
                isInsideUserSection = (trimmedLine.lowercased() == GitConfigTokens.userSectionHeader)
                continue
            }
            guard isInsideUserSection,
                  let separatorIndex = trimmedLine.firstIndex(of: GitConfigTokens.keyValueSeparator) else {
                continue
            }
            let key = trimmedLine[..<separatorIndex].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let rawValue = trimmedLine[trimmedLine.index(after: separatorIndex)...]
            let cleaned = stripOptionalQuotesAndComments(from: String(rawValue))
            guard !cleaned.isEmpty else { continue }

            if key == GitConfigTokens.nameKey, foundName == nil {
                foundName = cleaned
            } else if key == GitConfigTokens.emailKey, foundEmail == nil {
                foundEmail = cleaned
            }
        }
        return (foundName, foundEmail)
    }

    private static func stripOptionalQuotesAndComments(from rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var scalarsWithoutComment: [Character] = []
        var isInsideQuotes = false
        for char in trimmed {
            if char == GitConfigTokens.doubleQuoteChar {
                isInsideQuotes.toggle()
                scalarsWithoutComment.append(char)
                continue
            }
            if !isInsideQuotes,
               char == GitConfigTokens.commentHashChar || char == GitConfigTokens.commentSemicolonChar {
                break
            }
            scalarsWithoutComment.append(char)
        }
        let uncommented = String(scalarsWithoutComment).trimmingCharacters(in: .whitespacesAndNewlines)
        if uncommented.count >= 2,
           uncommented.first == GitConfigTokens.doubleQuoteChar,
           uncommented.last == GitConfigTokens.doubleQuoteChar {
            return String(uncommented.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return uncommented
    }
}
