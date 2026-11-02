//
//  SeatbeltProfileBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Генератор профилей macOS Seatbelt (`sandbox-exec`) по принципу Deny-Default с полной блокировкой сети, экранированием литеральных путей и принудительной защитой от записи в критические директории (AC-3, AC-5 / CVE-2026-48124 / Sendable / Zero Magic)
//

import Darwin
import Foundation

/// Построитель строгих профилей `Seatbelt` (`SBPL version 1`) для изоляции дочерних процессов агента (`AC-3`, `AC-5`).
/// Гарантирует:
/// 1. Базовый запрет всех операций `(deny default)` и полное отключение сети `(deny network*)`.
/// 2. Безопасное экранирование символов `\` и `"` в путях для исключения инъекций правил и glob-путаницы.
/// 3. Точечный запрет модификации `.git/hooks`, `.git/config`, `.agents` и `.env` поверх разрешённого на запись корня рабочей области (`CVE-2026-48124`).
nonisolated public struct SeatbeltProfileBuilder: Sendable {
    // MARK: - Константы синтаксиса SBPL (Zero Magic Strings)

    private enum Directives {
        static let version = "(version 1)"
        static let denyDefault = "(deny default)"
        static let importBsdProfile = "(import \"bsd.sb\")"
        static let denyNetwork = "(deny network*)"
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
        static let subpathPrefix = "(subpath \""
        static let subpathSuffix = "\")"
        static let closingParenthesis = ")"
        static let backslash = "\\"
        static let escapedBackslash = "\\\\"
        static let doubleQuote = "\""
        static let escapedDoubleQuote = "\\\""
        static let lineBreak = "\n"
    }

    public init() {}

    // MARK: - Генерация профиля Seatbelt (AC-3, AC-5)

    /// Формирует полный текст профиля `sandbox-exec` для заданного паспорта полномочий `WorkspaceAuthority` и временной папки сессии.
    public func buildProfile(
        for authority: WorkspaceAuthority,
        sessionTempDirectoryURL: URL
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
            Directives.importBsdProfile,
            Directives.denyNetwork,
            Directives.allowProcessExec,
            Directives.allowProcessFork,
            Directives.allowProcessInfo,
            Directives.allowFileReadMetadata,
            Directives.allowFileMapExecutable,
            Directives.allowSysctlRead,
            Directives.allowMachLookup
        ]

        for systemSubpath in SandboxTokens.seatbeltReadOnlySystemSubpaths {
            let escapedSystemPath = Self.escapePath(systemSubpath)
            lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedSystemPath))
        }

        lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedRootPath))
        lines.append(Self.makeSingleSubpathRule(prefix: Directives.allowFileReadPrefix, escapedPath: escapedTempPath))

        if authority.capabilities.contains(.writeWorkspace) {
            let rootClause = "\(Directives.subpathPrefix)\(escapedRootPath)\(Directives.subpathSuffix)"
            let tempClause = "\(Directives.subpathPrefix)\(escapedTempPath)\(Directives.subpathSuffix)"
            lines.append("\(Directives.allowFileWritePrefix) \(rootClause) \(tempClause)\(Directives.closingParenthesis)")

            for protectedSubpath in ProtectedPathPolicy.protectedRelativeSubpaths {
                let rawProtectedPath = "\(canonicalRootPath)\(SandboxTokens.pathSeparator)\(protectedSubpath)"
                let escapedProtectedPath = Self.escapePath(rawProtectedPath)
                lines.append(Self.makeSingleSubpathRule(prefix: Directives.denyFileWritePrefix, escapedPath: escapedProtectedPath))
            }
        }

        return lines.joined(separator: Directives.lineBreak)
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
