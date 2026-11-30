// ABOUTME: EngineSandbox/Seatbelt/SeatbeltProfileBuilder.swift
// ROLE: Генератор профилей macOS Seatbelt (SBPL v1) по принципу Deny-Default с ролевыми правами RW/RO и защитой секретов хоста.
// BOUNDARIES: nonisolated; запрещены запуск sandbox-exec, мутации файловой системы и сетевые вызовы.
// CONTEXT: Собирает SBPL-профили по токенам SeatbeltProfileTokens для SandboxProcessRunner и SandboxStreamingProcessChannel.

package import Domain
package import Foundation
import Darwin

// MARK: - Политика исполнения в песочнице (SandboxExecutionPolicyKind)

/// Политика профилирования `Seatbelt`: однократная команда или долгоживущий Stdio MCP-сервер.
package enum SandboxExecutionPolicyKind: Sendable, Equatable {
    /// Однократная изолированная команда (без прямого доступа к сети, запись по правам `WorkspaceAuthority`).
    case standardCommand
    /// Долгоживущий локальный Stdio MCP-сервер с контролируемыми корнями и сетевой политикой.
    case mcpStdioServer(
        allowedRoots: [URL] = [],
        workspaceReadOnly: Bool = false,
        allowedOutboundHostnames: [String] = []
    )
}

// MARK: - Построитель профиля Seatbelt (SeatbeltProfileBuilder)

/// Построитель строгих профилей `Seatbelt` (`SBPL version 1`) для изоляции дочерних процессов.
package struct SeatbeltProfileBuilder: Sendable {
    private enum Directives {
        static let version = "(version 1)"
        static let denyDefault = "(deny default)"
        static let importBsdProfile = "(import \"bsd.sb\")"
        static let denyNetwork = "(deny network*)"
        static let allowNetworkOutboundLocalProxyPrefix = "(allow network-outbound (remote ip \"localhost:"
        static let allowNetworkOutboundLocalProxySuffix = "\"))"
        static let allowSystemSocket = "(allow system-socket)"
        static let allowNetworkBindLocal = "(allow network-bind (local ip \"localhost:*\"))"
        static let allowNetworkInboundLocal = "(allow network-inbound (local ip \"localhost:*\"))"
        static let allowProcessExec = "(allow process-exec*)"
        static let allowProcessFork = "(allow process-fork)"
        static let allowProcessInfo = "(allow process-info* (target same-sandbox))"
        static let allowFileReadMetadata = "(allow file-read-metadata)"
        static let allowFileMapExecutable = "(allow file-map-executable)"
        static let allowSysctlRead = "(allow sysctl-read)"
        static let allowMachLookupPrefix = "(allow mach-lookup"
        static let denyMachLookupPrefix = "(deny mach-lookup"
        static let globalNamePrefix = "(global-name \""
        static let globalNameSuffix = "\")"
        static let allowFileReadPrefix = "(allow file-read*"
        static let denyFileReadPrefix = "(deny file-read*"
        static let allowFileWritePrefix = "(allow file-write*"
        static let denyFileWritePrefix = "(deny file-write*"
        static let denyFileReadWritePrefix = "(deny file-read* file-write*"
        static let subpathPrefix = "(subpath \""
        static let pathPrefixFilter = "(prefix \""
        static let regexPrefix = "(regex #\""
        static let regexSuffix = "\")"
        static let regexAnchorStart = "^"
        static let regexEnd = "$"
        static let regexOptionalSubdirPrefix = "/(.*/)?"
        static let regexSegmentBoundary = "(/|$)"
        static let regexAnyNonSlashStar = "[^/]*"
        static let regexAnyNonSlashPlus = "[^/]+"
        static let regexAnyNonSlashChar = "[^/]"
        static let regexEscapedDot = "\\."
        static let regexAlternation = "|"
        static let regexOpenGroup = "("
        static let regexCloseGroup = ")"
        static let keyFileExtension = "key"
        static let pemFileExtension = "pem"
        static let sshKeyFileNames = ["id_rsa", "id_ed25519", "id_ecdsa", "id_dsa"]
        static let regexMetacharacters: Set<Character> = [
            "\\", "^", "$", ".", "|", "?", "*", "+", "(", ")", "[", "]", "{", "}"
        ]
        static let subpathSuffix = "\")"
        static let clauseSeparator = " "
        static let closingParenthesis = ")"
        static let backslash = "\\"
        static let escapedBackslash = "\\\\"
        static let doubleQuote = "\""
        static let escapedDoubleQuote = "\\\""
        static let lineBreak = "\n"
        static let gitWorktreesSubdirectory = "worktrees"
    }

    package init() {}

    package struct ProfileBuildInput: Sendable {
        package let authority: WorkspaceAuthority
        package let sessionTempDirectoryURL: URL
        package let policy: SandboxExecutionPolicyKind
        package let homeDirectoryURL: URL
        package let egressProxyEndpoint: SandboxEgressProxyEndpoint?
        package let zeroSecretGatewayPort: UInt16?

        package init(
            authority: WorkspaceAuthority,
            sessionTempDirectoryURL: URL = FileManager.default.temporaryDirectory,
            policy: SandboxExecutionPolicyKind = .standardCommand,
            homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
            egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil,
            zeroSecretGatewayPort: UInt16? = nil
        ) {
            self.authority = authority
            self.sessionTempDirectoryURL = sessionTempDirectoryURL
            self.policy = policy
            self.homeDirectoryURL = homeDirectoryURL
            self.egressProxyEndpoint = egressProxyEndpoint
            self.zeroSecretGatewayPort = zeroSecretGatewayPort
        }
    }

    // MARK: - Генерация профиля Seatbelt

    /// Формирует полный текст профиля `sandbox-exec` с учётом ролевых полномочий `WorkspaceAuthority`,
    /// белого списка Mach-сервисов, локального прокси-туннеля и запрета чтения домашних секретов хоста.
    package func buildProfile(
        for authority: WorkspaceAuthority,
        sessionTempDirectoryURL: URL = FileManager.default.temporaryDirectory,
        policy: SandboxExecutionPolicyKind = .standardCommand,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> String {
        buildProfile(
            ProfileBuildInput(
                authority: authority,
                sessionTempDirectoryURL: sessionTempDirectoryURL,
                policy: policy,
                homeDirectoryURL: homeDirectoryURL,
                egressProxyEndpoint: egressProxyEndpoint
            )
        )
    }

    /// Формирует полный текст профиля `sandbox-exec` по структурированному входу `ProfileBuildInput`.
    package func buildProfile(_ input: ProfileBuildInput) -> String {
        let canonicalRootPath = Self.resolveKernelPath(
            Self.trimmedTrailingSlash(from: input.authority.rootDirectoryPath)
        )
        let escapedRootPath = Self.escapePath(canonicalRootPath)
        let escapedTempPath = Self.escapePath(
            Self.resolveKernelPath(
                Self.trimmedTrailingSlash(from: input.sessionTempDirectoryURL.path)
            )
        )

        var lines: [String] = [
            Directives.version,
            Directives.denyDefault,
            Directives.importBsdProfile
        ]

        appendNetworkPolicy(
            to: &lines,
            policy: input.policy,
            egressProxyEndpoint: input.egressProxyEndpoint,
            zeroSecretGatewayPort: input.zeroSecretGatewayPort
        )

        lines.append(contentsOf: [
            Directives.allowProcessExec,
            Directives.allowProcessFork,
            Directives.allowProcessInfo,
            Directives.allowFileReadMetadata,
            Directives.allowFileMapExecutable,
            Directives.allowSysctlRead
        ])

        appendMachLookupPolicy(to: &lines)

        for systemSubpath in SandboxTokens.seatbeltReadOnlySystemSubpaths {
            let escapedSystemPath = Self.escapePath(systemSubpath)
            lines.append(Self.makeSingleSubpathRule(
                prefix: Directives.allowFileReadPrefix,
                escapedPath: escapedSystemPath
            ))
        }

        lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedTempPath))
        appendWorkspacePolicy(
            to: &lines,
            policy: input.policy,
            authority: input.authority,
            canonicalRootPath: canonicalRootPath,
            escapedRootPath: escapedRootPath,
            escapedTempPath: escapedTempPath
        )

        appendHostCredentialsDenials(to: &lines, homeDirectoryURL: input.homeDirectoryURL)

        return lines.joined(separator: Directives.lineBreak)
    }

    private func appendNetworkPolicy(
        to lines: inout [String],
        policy: SandboxExecutionPolicyKind,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?,
        zeroSecretGatewayPort: UInt16? = nil
    ) {
        if let zeroSecretGatewayPort, zeroSecretGatewayPort > 0 {
            lines.append(
                "\(Directives.allowNetworkOutboundLocalProxyPrefix)\(zeroSecretGatewayPort)\(Directives.allowNetworkOutboundLocalProxySuffix)"
            )
        }
        if let egressProxyEndpoint {
            if case .mcpStdioServer = policy {
                lines.append(Directives.allowNetworkBindLocal)
                lines.append(Directives.allowNetworkInboundLocal)
            }
            lines.append(
                "\(Directives.allowNetworkOutboundLocalProxyPrefix)\(egressProxyEndpoint.port)\(Directives.allowNetworkOutboundLocalProxySuffix)"
            )
            return
        }
        switch policy {
        case .standardCommand:
            if zeroSecretGatewayPort == nil || zeroSecretGatewayPort == 0 {
                lines.append(Directives.denyNetwork)
            }
        case .mcpStdioServer:
            lines.append(Directives.allowSystemSocket)
            lines.append(Directives.allowNetworkBindLocal)
            lines.append(Directives.allowNetworkInboundLocal)
        }
    }

    private func appendWorkspacePolicy(
        to lines: inout [String],
        policy: SandboxExecutionPolicyKind,
        authority: WorkspaceAuthority,
        canonicalRootPath: String,
        escapedRootPath: String,
        escapedTempPath: String
    ) {
        let tempClause = "\(Directives.subpathPrefix)\(escapedTempPath)\(Directives.subpathSuffix)"
        switch policy {
        case .standardCommand:
            lines.append(Self.makeSingleSubpathRule(
                prefix: Directives.allowFileReadPrefix,
                escapedPath: escapedRootPath
            ))
            appendWorkspaceSecretReadDenials(to: &lines, rootPath: canonicalRootPath)
            if authority.capabilities.contains(.writeWorkspace) {
                let rootClause = "\(Directives.subpathPrefix)\(escapedRootPath)\(Directives.subpathSuffix)"
                lines.append(
                    "\(Directives.allowFileWritePrefix) \(rootClause) \(tempClause)\(Directives.closingParenthesis)"
                )
                appendProtectedDenials(to: &lines, rootPath: canonicalRootPath)
            } else {
                // Роли только для чтения (Explorer / Reviewer без .writeWorkspace): запись разрешена только во
                // временный каталог сессии.
                lines.append("\(Directives.allowFileWritePrefix) \(tempClause)\(Directives.closingParenthesis)")
            }
            appendIsolatedWorktreeGitRules(to: &lines, authority: authority)

        case let .mcpStdioServer(allowedRoots, workspaceReadOnly, _):
            var allRoots = [canonicalRootPath]
            for rootURL in allowedRoots {
                let resolved = Self.resolveKernelPath(Self.trimmedTrailingSlash(from: rootURL.path))
                if !allRoots.contains(resolved) {
                    allRoots.append(resolved)
                }
            }

            for root in allRoots {
                let escaped = Self.escapePath(root)
                lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escaped))
                appendWorkspaceSecretReadDenials(to: &lines, rootPath: root)
                if !workspaceReadOnly {
                    lines.append(Self.makeSingleSubpathRule(
                        prefix: Directives.allowFileWritePrefix,
                        escapedPath: escaped
                    ))
                    appendProtectedDenials(to: &lines, rootPath: root)
                }
            }

            lines.append("\(Directives.allowFileWritePrefix) \(tempClause)\(Directives.closingParenthesis)")
        }
    }

    private func appendIsolatedWorktreeGitRules(to lines: inout [String], authority: WorkspaceAuthority) {
        guard let checkout = authority.checkoutContext,
              checkout.isGitRepository,
              checkout.isolationMode == .isolatedSnapshot,
              let isolatedPath = checkout.isolatedDirectoryPath,
              !isolatedPath.isEmpty else {
            return
        }
        let projectGitPath = Self.resolveKernelPath(
            Self.trimmedTrailingSlash(from: checkout.projectRootDirectoryPath)
                + SandboxTokens.pathSeparator
                + SandboxTokens.gitDirectoryName
        )
        lines.append(Self.makeSingleSubpathRule(
            prefix: Directives.allowFileReadPrefix,
            escapedPath: Self.escapePath(projectGitPath)
        ))
        if authority.capabilities.contains(.writeWorkspace) {
            let worktreeName = URL(fileURLWithPath: isolatedPath, isDirectory: true).lastPathComponent
            if !worktreeName.isEmpty {
                let worktreeGitAdminPath = projectGitPath
                    + SandboxTokens.pathSeparator
                    + Directives.gitWorktreesSubdirectory
                    + SandboxTokens.pathSeparator
                    + worktreeName
                lines.append(Self.makeSingleSubpathRule(
                    prefix: Directives.allowFileWritePrefix,
                    escapedPath: Self.escapePath(worktreeGitAdminPath)
                ))
            }
        }
    }

    private func appendMachLookupPolicy(to lines: inout [String]) {
        if let allowRule = Self.makeMachLookupRule(
            prefix: Directives.allowMachLookupPrefix,
            serviceNames: SandboxTokens.seatbeltAllowedMachServiceNames
        ) {
            lines.append(allowRule)
        }
        if let denyRule = Self.makeMachLookupRule(
            prefix: Directives.denyMachLookupPrefix,
            serviceNames: SandboxTokens.seatbeltDeniedMachServiceNames
        ) {
            lines.append(denyRule)
        }
    }

    private func appendProtectedDenials(to lines: inout [String], rootPath: String) {
        for protectedSubpath in ProtectedPathPolicy.protectedRelativeSubpaths {
            let rawProtectedPath = "\(rootPath)\(SandboxTokens.pathSeparator)\(protectedSubpath)"
            let escapedProtectedPath = Self.escapePath(rawProtectedPath)
            lines.append(Self.makeSingleSubpathRule(
                prefix: Directives.denyFileWritePrefix,
                escapedPath: escapedProtectedPath
            ))
            if protectedSubpath == ProtectedPathPolicy.dotenvFilePrefix {
                let dotenvPrefixRule = "\(Directives.denyFileWritePrefix) \(Directives.pathPrefixFilter)\(escapedProtectedPath)\(Directives.subpathSuffix)\(Directives.closingParenthesis)"
                lines.append(dotenvPrefixRule)
            }
        }

        let regexRootPrefix = "\(Directives.regexAnchorStart)\(Self.escapeRegexLiteral(rootPath))\(Directives.regexOptionalSubdirPrefix)"
        let gitChildrenPattern = ProtectedPathPolicy.protectedGitChildNames
            .sorted()
            .map { Self.caseInsensitiveRegexLiteral($0) }
            .joined(separator: Directives.regexAlternation)
        let gitPattern = "\(regexRootPrefix)\(Self.caseInsensitiveRegexLiteral(ProtectedPathPolicy.gitDirectoryName))/\(Directives.regexOpenGroup)\(gitChildrenPattern)\(Directives.regexCloseGroup)\(Directives.regexSegmentBoundary)"
        lines
            .append(
                "\(Directives.denyFileWritePrefix) \(Directives.regexPrefix)\(gitPattern)\(Directives.regexSuffix)\(Directives.closingParenthesis)"
            )

        let harnessAlternation = ProtectedPathPolicy.protectedHarnessNames
            .sorted()
            .map { Self.caseInsensitiveRegexLiteral($0) }
            .joined(separator: Directives.regexAlternation)
        let harnessPattern = "\(regexRootPrefix)\(Directives.regexOpenGroup)\(harnessAlternation)\(Directives.regexCloseGroup)\(Directives.regexSegmentBoundary)"
        lines
            .append(
                "\(Directives.denyFileWritePrefix) \(Directives.regexPrefix)\(harnessPattern)\(Directives.regexSuffix)\(Directives.closingParenthesis)"
            )

        let dotenvPattern = "\(regexRootPrefix)\(Self.caseInsensitiveRegexLiteral(ProtectedPathPolicy.dotenvFilePrefix))\(Directives.regexAnyNonSlashStar)\(Directives.regexSegmentBoundary)"
        lines
            .append(
                "\(Directives.denyFileWritePrefix) \(Directives.regexPrefix)\(dotenvPattern)\(Directives.regexSuffix)\(Directives.closingParenthesis)"
            )
    }

    private func appendWorkspaceSecretReadDenials(to lines: inout [String], rootPath: String) {
        let regexRootPrefix = "\(Directives.regexAnchorStart)\(Self.escapeRegexLiteral(rootPath))\(Directives.regexOptionalSubdirPrefix)"
        let dotenvPattern = "\(regexRootPrefix)\(Self.caseInsensitiveRegexLiteral(ProtectedPathPolicy.dotenvFilePrefix))\(Directives.regexAnyNonSlashStar)\(Directives.regexSegmentBoundary)"
        lines.append(
            "\(Directives.denyFileReadPrefix) \(Directives.regexPrefix)\(dotenvPattern)\(Directives.regexSuffix)\(Directives.closingParenthesis)"
        )

        let extAlternation = [Directives.keyFileExtension, Directives.pemFileExtension]
            .map { Self.caseInsensitiveRegexLiteral($0) }
            .joined(separator: Directives.regexAlternation)
        let keyPemPattern = "\(regexRootPrefix)\(Directives.regexAnyNonSlashPlus)\(Directives.regexEscapedDot)\(Directives.regexOpenGroup)\(extAlternation)\(Directives.regexCloseGroup)\(Directives.regexEnd)"
        lines.append(
            "\(Directives.denyFileReadPrefix) \(Directives.regexPrefix)\(keyPemPattern)\(Directives.regexSuffix)\(Directives.closingParenthesis)"
        )

        let sshNamesAlternation = Directives.sshKeyFileNames
            .map { Self.caseInsensitiveRegexLiteral($0) }
            .joined(separator: Directives.regexAlternation)
        let sshKeyPattern = "\(regexRootPrefix)\(Directives.regexOpenGroup)\(sshNamesAlternation)\(Directives.regexCloseGroup)\(Directives.regexAnyNonSlashStar)\(Directives.regexEnd)"
        lines.append(
            "\(Directives.denyFileReadPrefix) \(Directives.regexPrefix)\(sshKeyPattern)\(Directives.regexSuffix)\(Directives.closingParenthesis)"
        )
    }

    private func appendHostCredentialsDenials(to lines: inout [String], homeDirectoryURL: URL) {
        let canonicalHomePath = Self.resolveKernelPath(
            Self.trimmedTrailingSlash(from: homeDirectoryURL.path)
        )
        for credentialSubpath in ProtectedPathPolicy.hostCredentialHomeSubpaths {
            let candidatePath = "\(canonicalHomePath)\(SandboxTokens.pathSeparator)\(credentialSubpath)"
            let resolvedPath = Self.resolveKernelPath(candidatePath)
            let escapedPath = Self.escapePath(resolvedPath)
            lines.append(
                Self.makeSingleSubpathRule(
                    prefix: Directives.denyFileReadWritePrefix,
                    escapedPath: escapedPath
                )
            )
        }
    }

    // MARK: - Экранирование и канонизация путей ядра XNU

    /// Экранирует обратные слэши `\` и двойные кавычки `"` перед подстановкой в `(subpath "...")`.
    package static func escapePath(_ rawPath: String) -> String {
        rawPath
            .replacingOccurrences(of: Directives.backslash, with: Directives.escapedBackslash)
            .replacingOccurrences(of: Directives.doubleQuote, with: Directives.escapedDoubleQuote)
    }

    /// Разрешает реальный путь ядра XNU через POSIX `realpath(3)` с сохранением префиксов `/private/var` и
    /// `/private/tmp`.
    package static func resolveKernelPath(_ rawPath: String) -> String {
        // Буфер, выделенный Darwin.realpath, копируется в String и немедленно освобождается через defer free.
        if let resolvedPointer = unsafe Darwin.realpath(rawPath, nil) {
            defer { unsafe free(resolvedPointer) }
            return trimmedTrailingSlash(from: unsafe String(cString: resolvedPointer))
        }
        return trimmedTrailingSlash(from: rawPath)
    }

    private static func makeMachLookupRule(prefix: String, serviceNames: [String]) -> String? {
        guard !serviceNames.isEmpty else { return nil }
        let clauses = serviceNames.map { serviceName in
            let escapedServiceName = escapePath(serviceName)
            return "\(Directives.globalNamePrefix)\(escapedServiceName)\(Directives.globalNameSuffix)"
        }.joined(separator: Directives.clauseSeparator)
        return "\(prefix) \(clauses)\(Directives.closingParenthesis)"
    }

    private static func makeSingleSubpathRule(prefix: String, escapedPath: String) -> String {
        "\(prefix) \(Directives.subpathPrefix)\(escapedPath)\(Directives.subpathSuffix)\(Directives.closingParenthesis)"
    }

    private static func escapeRegexLiteral(_ raw: String) -> String {
        var result = ""
        result.reserveCapacity(raw.count)
        for character in raw {
            if character == "\"" {
                result.append(Directives.regexAnyNonSlashChar)
            } else if Directives.regexMetacharacters.contains(character) {
                result.append(Directives.backslash)
                result.append(character)
            } else {
                result.append(character)
            }
        }
        return result
    }

    private static func caseInsensitiveRegexLiteral(_ raw: String) -> String {
        var result = ""
        for character in raw {
            let lower = String(character).lowercased()
            let upper = String(character).uppercased()
            if lower != upper {
                result.append("[\(lower)\(upper)]")
            } else if Directives.regexMetacharacters.contains(character) {
                result.append(Directives.backslash)
                result.append(character)
            } else {
                result.append(character)
            }
        }
        return result
    }

    private static func trimmedTrailingSlash(from path: String) -> String {
        guard path.count > 1, path.hasSuffix(SandboxTokens.pathSeparator) else {
            return path
        }
        return String(path.dropLast())
    }
}
