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
        SandboxTokens.envKeyWorkspaceRoot,
        SandboxTokens.envKeyGitAuthorName,
        SandboxTokens.envKeyGitAuthorEmail,
        SandboxTokens.envKeyGitCommitterName,
        SandboxTokens.envKeyGitCommitterEmail
    ]

    private enum GitConfigParserTokens {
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
            guard Self.isAllowedAdditionalEnvironmentKey(trimmedKey) else {
                continue
            }
            environment[trimmedKey] = value
        }

        return environment
    }

    // MARK: - Безопасное чтение user.name и user.email из .gitconfig

    /// Извлекает `user.name` и `user.email` из локального `.git/config` рабочей области или глобального `~/.gitconfig` (`~/.config/git/config`),
    /// чтобы коммиты агента внутри изолированной песочницы всегда подписывались настоящим GitHub-аккаунтом пользователя без раскрытия `HOME`.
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
                  !trimmedLine.hasPrefix(String(GitConfigParserTokens.commentHashChar)),
                  !trimmedLine.hasPrefix(String(GitConfigParserTokens.commentSemicolonChar)) else {
                continue
            }

            if trimmedLine.hasPrefix(String(GitConfigParserTokens.sectionStartChar)) {
                isInsideUserSection = (trimmedLine.lowercased() == GitConfigParserTokens.userSectionHeader)
                continue
            }

            guard isInsideUserSection,
                  let separatorIndex = trimmedLine.firstIndex(of: GitConfigParserTokens.keyValueSeparator) else {
                continue
            }

            let key = trimmedLine[..<separatorIndex]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let rawValue = trimmedLine[trimmedLine.index(after: separatorIndex)...]
            let cleanedValue = stripOptionalQuotesAndComments(from: String(rawValue))
            guard !cleanedValue.isEmpty else {
                continue
            }

            if key == GitConfigParserTokens.nameKey, foundName == nil {
                foundName = cleanedValue
            } else if key == GitConfigParserTokens.emailKey, foundEmail == nil {
                foundEmail = cleanedValue
            }
        }

        return (foundName, foundEmail)
    }

    private static func stripOptionalQuotesAndComments(from rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2,
           trimmed.first == GitConfigParserTokens.doubleQuoteChar,
           trimmed.last == GitConfigParserTokens.doubleQuoteChar {
            return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var resultScalars: [Character] = []
        for char in trimmed {
            if char == GitConfigParserTokens.commentHashChar || char == GitConfigParserTokens.commentSemicolonChar {
                break
            }
            resultScalars.append(char)
        }
        return String(resultScalars).trimmingCharacters(in: .whitespacesAndNewlines)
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
