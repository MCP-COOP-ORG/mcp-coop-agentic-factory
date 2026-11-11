//
//  SeatbeltProfileBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Генератор профилей macOS Seatbelt (`sandbox-exec`) по принципу Deny-Default с поддержкой стандартных команд и долгоживущих MCP-серверов (AC-3, AC-5 / CVE-2026-48124 / Sendable / Zero Magic)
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

/// Построитель строгих профилей `Seatbelt` (`SBPL version 1`) для изоляции дочерних процессов (`AC-3`, `AC-5`).
nonisolated public struct SeatbeltProfileBuilder: Sendable {
    // MARK: - Константы синтаксиса SBPL (Zero Magic Strings)

    private enum Directives {
        static let version = "(version 1)"
        static let denyDefault = "(deny default)"
        static let importBsdProfile = "(import \"bsd.sb\")"
        static let denyNetwork = "(deny network*)"
        static let allowNetworkOutbound = "(allow network-outbound)"
        static let allowSystemSocket = "(allow system-socket)"
        static let allowNetworkBindLocal = "(allow network-bind (local ip \"localhost:*\"))"
        static let allowNetworkInboundLocal = "(allow network-inbound (local ip \"localhost:*\"))"
        static let allowProcessExec = "(allow process-exec*)"
        static let allowProcessFork = "(allow process-fork)"
        static let allowProcessInfo = "(allow process-info*)"
        static let allowFileReadMetadata = "(allow file-read-metadata)"
        static let allowFileMapExecutable = "(allow file-map-executable)"
        static let allowSysctlRead = "(allow sysctl-read)"
        static let allowMachLookup = "(allow mach-lookup)"
        static let allowFileReadPrefix = "(allow file-read*"
        static let allowFileWritePrefix = "(allow file-write*"
        static let denyFileWritePrefix = "(deny file-write*"
        static let denyFileReadWritePrefix = "(deny file-read* file-write*"
        static let subpathPrefix = "(subpath \""
        static let subpathSuffix = "\")"
        static let closingParenthesis = ")"
        static let backslash = "\\"
        static let escapedBackslash = "\\\\"
        static let doubleQuote = "\""
        static let escapedDoubleQuote = "\\\""
        static let lineBreak = "\n"
        static let dotSSH = "/.ssh"
        static let dotAWS = "/.aws"
        static let dotGNUPG = "/.gnupg"
    }

    public init() {}

    // MARK: - Генерация профиля Seatbelt (AC-3, AC-5)

    /// Формирует полный текст профиля `sandbox-exec` с учётом политики `SandboxExecutionPolicyKind`.
    public func buildProfile(
        for authority: WorkspaceAuthority,
        sessionTempDirectoryURL: URL = FileManager.default.temporaryDirectory,
        policy: SandboxExecutionPolicyKind = .standardCommand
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

        lines.append(contentsOf: [
            Directives.allowProcessExec,
            Directives.allowProcessFork,
            Directives.allowProcessInfo,
            Directives.allowFileReadMetadata,
            Directives.allowFileMapExecutable,
            Directives.allowSysctlRead,
            Directives.allowMachLookup
        ])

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
            appendHostCredentialsDenials(to: &lines)
        }

        return lines.joined(separator: Directives.lineBreak)
    }

    private func appendProtectedDenials(to lines: inout [String], rootPath: String) {
        for protectedSubpath in ProtectedPathPolicy.protectedRelativeSubpaths {
            let rawProtectedPath = "\(rootPath)\(SandboxTokens.pathSeparator)\(protectedSubpath)"
            let escapedProtectedPath = Self.escapePath(rawProtectedPath)
            lines.append(Self.makeSingleSubpathRule(prefix: Directives.denyFileWritePrefix, escapedPath: escapedProtectedPath))
        }
    }

    private func appendHostCredentialsDenials(to lines: inout [String]) {
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        let sshPath = Self.escapePath(Self.resolveKernelPath("\(homePath)\(Directives.dotSSH)"))
        let awsPath = Self.escapePath(Self.resolveKernelPath("\(homePath)\(Directives.dotAWS)"))
        let gnupgPath = Self.escapePath(Self.resolveKernelPath("\(homePath)\(Directives.dotGNUPG)"))
        lines.append(Self.makeSingleSubpathRule(prefix: Directives.denyFileReadWritePrefix, escapedPath: sshPath))
        lines.append(Self.makeSingleSubpathRule(prefix: Directives.denyFileReadWritePrefix, escapedPath: awsPath))
        lines.append(Self.makeSingleSubpathRule(prefix: Directives.denyFileReadWritePrefix, escapedPath: gnupgPath))
    }

    // MARK: - Экранирование путей (Защита от инъекций в SBPL)

    /// Экранирует обратные слэши `\` и двойные кавычки `"` в файловом пути перед подстановкой в `(subpath "...")`.
    public static func escapePath(_ rawPath: String) -> String {
        rawPath
            .replacingOccurrences(of: Directives.backslash, with: Directives.escapedBackslash)
            .replacingOccurrences(of: Directives.doubleQuote, with: Directives.escapedDoubleQuote)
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
