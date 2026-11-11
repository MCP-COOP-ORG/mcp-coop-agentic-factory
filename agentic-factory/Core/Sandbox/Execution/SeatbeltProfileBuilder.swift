//
//  SeatbeltProfileBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Генератор профилей macOS Seatbelt (`sandbox-exec`) по принципу Deny-Default с курируемым белым списком Mach-сервисов, универсальной блокировкой секретов хоста и поддержкой стандартных команд и MCP-серверов (AC-3, AC-5, AC-11, AC-12 / CVE-2026-48124 / OWASP ASI05 / Sendable / Zero Magic)
//

import Darwin
import Foundation

// MARK: - Политика исполнения в песочнице (SandboxExecutionPolicyKind)

/// Политика профилирования Seatbelt: стандартная изолированная команда или долгоживущий MCP-сервер (`AC-3`).
nonisolated public enum SandboxExecutionPolicyKind: Sendable, Equatable {
    /// Однократная изолированная команда (без доступа к сети, запись только в корень сессии/скретча).
    case standardCommand
    /// Долгоживущий локальный Stdio MCP-сервер (разрешён исходящий сетевой трафик, локальные сокеты, чтение/запись в заданные корни).
    case mcpStdioServer(
        allowedRoots: [URL] = [],
        workspaceReadOnly: Bool = false,
        allowedOutboundHostnames: [String] = []
    )
}

// MARK: - Построитель профиля Seatbelt (SeatbeltProfileBuilder)

/// Построитель строгих профилей `Seatbelt` (`SBPL version 1`) для изоляции дочерних процессов (`AC-3`, `AC-5`, `AC-11`, `AC-12`).
nonisolated public struct SeatbeltProfileBuilder: Sendable {
    // MARK: - Константы синтаксиса SBPL (Zero Magic Strings)

    private enum Directives {
        static let version = "(version 1)"
        static let denyDefault = "(deny default)"
        static let importBsdProfile = "(import \"bsd.sb\")"
        static let denyNetwork = "(deny network*)"
        static let allowNetworkOutbound = "(allow network-outbound)"
        static let allowNetworkOutboundLocalProxyPrefix = "(allow network-outbound (remote ip \"localhost:"
        static let allowNetworkOutboundLocalProxySuffix = "\"))"
        static let allowSystemSocket = "(allow system-socket)"
        static let allowNetworkBindLocal = "(allow network-bind (local ip \"localhost:*\"))"
        static let allowNetworkInboundLocal = "(allow network-inbound (local ip \"localhost:*\"))"
        static let allowProcessExec = "(allow process-exec*)"
        static let allowProcessFork = "(allow process-fork)"
        static let allowProcessInfo = "(allow process-info*)"
        static let allowFileReadMetadata = "(allow file-read-metadata)"
        static let allowFileMapExecutable = "(allow file-map-executable)"
        static let allowSysctlRead = "(allow sysctl-read)"
        static let allowMachLookupPrefix = "(allow mach-lookup"
        static let denyMachLookupPrefix = "(deny mach-lookup"
        static let globalNamePrefix = "(global-name \""
        static let globalNameSuffix = "\")"
        static let allowFileReadPrefix = "(allow file-read*"
        static let allowFileWritePrefix = "(allow file-write*"
        static let denyFileWritePrefix = "(deny file-write*"
        static let denyFileReadWritePrefix = "(deny file-read* file-write*"
        static let subpathPrefix = "(subpath \""
        static let subpathSuffix = "\")"
        static let clauseSeparator = " "
        static let closingParenthesis = ")"
        static let backslash = "\\"
        static let escapedBackslash = "\\\\"
        static let doubleQuote = "\""
        static let escapedDoubleQuote = "\\\""
        static let lineBreak = "\n"
    }

    public init() {}

    // MARK: - Генерация профиля Seatbelt (AC-3, AC-5, AC-11, AC-12)

    /// Формирует полный текст профиля `sandbox-exec` с учётом политики `SandboxExecutionPolicyKind`,
    /// курируемого белого списка Mach-сервисов (`AC-11`), локального прокси-туннеля (`AC-7`) и универсального запрета домашних учётных данных хоста (`AC-12`).
    public func buildProfile(
        for authority: WorkspaceAuthority,
        sessionTempDirectoryURL: URL = FileManager.default.temporaryDirectory,
        policy: SandboxExecutionPolicyKind = .standardCommand,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        egressProxyEndpoint: SandboxEgressProxyEndpoint? = nil
    ) -> String {
        let canonicalRootPath = Self.resolveKernelPath(
            Self.trimmedTrailingSlash(from: authority.rootDirectoryPath)
        )
        let escapedRootPath = Self.escapePath(canonicalRootPath)
        let escapedTempPath = Self.escapePath(
            Self.resolveKernelPath(
                Self.trimmedTrailingSlash(from: sessionTempDirectoryURL.path)
            )
        )

        var lines: [String] = [
            Directives.version,
            Directives.denyDefault,
            Directives.importBsdProfile
        ]

        if let egressProxyEndpoint {
            // AC-7: когда передан локальный прокси, сужаем исходящий трафик строго до loopback-порта прокси для всех политик.
            if case .mcpStdioServer = policy {
                lines.append(Directives.allowNetworkBindLocal)
                lines.append(Directives.allowNetworkInboundLocal)
            }
            lines.append(
                "\(Directives.allowNetworkOutboundLocalProxyPrefix)\(egressProxyEndpoint.port)\(Directives.allowNetworkOutboundLocalProxySuffix)"
            )
        } else {
            switch policy {
            case .standardCommand:
                lines.append(Directives.denyNetwork)
            case let .mcpStdioServer(_, _, allowedOutboundHostnames):
                lines.append(Directives.allowSystemSocket)
                lines.append(Directives.allowNetworkBindLocal)
                lines.append(Directives.allowNetworkInboundLocal)
                if !allowedOutboundHostnames.isEmpty {
                    lines.append(Directives.allowNetworkOutbound)
                }
            }
        }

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
            lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedSystemPath))
        }

        lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedTempPath))

        switch policy {
        case .standardCommand:
            lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedRootPath))
            let tempClause = "\(Directives.subpathPrefix)\(escapedTempPath)\(Directives.subpathSuffix)"
            if authority.capabilities.contains(.writeWorkspace) {
                let rootClause = "\(Directives.subpathPrefix)\(escapedRootPath)\(Directives.subpathSuffix)"
                lines.append("\(Directives.allowFileWritePrefix) \(rootClause) \(tempClause)\(Directives.closingParenthesis)")
                appendProtectedDenials(to: &lines, rootPath: canonicalRootPath)
            } else {
                // Read-only роль (например, Reviewer с filesystemWriteAllowed == false — AC-8):
                // разрешаем запись только во временную директорию сессии (/tmp) для git/swift/xcodebuild,
                // удерживая корень рабочей области строго только для чтения на уровне ядра XNU.
                lines.append("\(Directives.allowFileWritePrefix) \(tempClause)\(Directives.closingParenthesis)")
            }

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
                if !workspaceReadOnly {
                    lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileWritePrefix, escapedPath: escaped))
                    appendProtectedDenials(to: &lines, rootPath: root)
                }
            }

            let tempClause = "\(Directives.subpathPrefix)\(escapedTempPath)\(Directives.subpathSuffix)"
            lines.append("\(Directives.allowFileWritePrefix) \(tempClause)\(Directives.closingParenthesis)")
        }

        appendHostCredentialsDenials(to: &lines, homeDirectoryURL: homeDirectoryURL)

        return lines.joined(separator: Directives.lineBreak)
    }

    /// Формирует целевой белый список системных Mach-сервисов и явный защитный запрет высокорисковых XPC-демонов (`AC-11`).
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
            lines.append(Self.makeSingleSubpathRule(prefix: Directives.denyFileWritePrefix, escapedPath: escapedProtectedPath))
        }
    }

    /// Безусловно закрывает чтение и запись домашних директорий/файлов секретов хоста (`ProtectedPathPolicy.hostCredentialHomeSubpaths`) во всех режимах песочницы (`AC-12`).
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

    // MARK: - Экранирование путей (Защита от инъекций в SBPL)

    /// Экранирует обратные слэши `\` и двойные кавычки `"` в файловом пути перед подстановкой в `(subpath "...")`.
    public static func escapePath(_ rawPath: String) -> String {
        rawPath
            .replacingOccurrences(of: Directives.backslash, with: Directives.escapedBackslash)
            .replacingOccurrences(of: Directives.doubleQuote, with: Directives.escapedDoubleQuote)
    }

    private static func makeMachLookupRule(prefix: String, serviceNames: [String]) -> String? {
        guard !serviceNames.isEmpty else {
            return nil
        }
        let clauses = serviceNames.map { serviceName in
            let escapedServiceName = escapePath(serviceName)
            return "\(Directives.globalNamePrefix)\(escapedServiceName)\(Directives.globalNameSuffix)"
        }.joined(separator: Directives.clauseSeparator)
        return "\(prefix) \(clauses)\(Directives.closingParenthesis)"
    }

    private static func makeSingleSubpathRule(prefix: String, escapedPath: String) -> String {
        "\(prefix) \(Directives.subpathPrefix)\(escapedPath)\(Directives.subpathSuffix)\(Directives.closingParenthesis)"
    }

    private static func trimmedTrailingSlash(from path: String) -> String {
        guard path.count > 1, path.hasSuffix(SandboxTokens.pathSeparator) else {
            return path
        }
        return String(path.dropLast())
    }

    /// Разрешает реальный путь ядра XNU через POSIX `realpath(3)` (сохраняя префикс `/private/var` и `/private/tmp`, который `NSURL.resolvingSymlinksInPath()` удаляет).
    public static func resolveKernelPath(_ rawPath: String) -> String {
        if let resolvedPointer = Darwin.realpath(rawPath, nil) {
            defer { free(resolvedPointer) }
            return trimmedTrailingSlash(from: String(cString: resolvedPointer))
        }
        return trimmedTrailingSlash(from: rawPath)
    }
}
