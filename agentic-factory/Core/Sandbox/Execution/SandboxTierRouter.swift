//
//  SandboxTierRouter.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Execution
//  Гибридный маршрутизатор терминальных команд между контурами `Seatbelt` (`Tier 1`) и `Micro-VM` (`Tier 2`) поверх `ShellCommandLexer` и `ShellCommandRiskAnalyzer` (AC-5, AC-6 / Swift 6 Sendable / Zero Magic)
//

import Foundation

// MARK: - Протокол гибридной маршрутизации контура песочницы (AC-5 / DIP)

/// Контракт выбора контура изоляции (`Seatbelt` vs `Micro-VM`) и плана теневого прогона (`Shadow CoW`) для shell-команды (`AC-5`, `AC-6`).
nonisolated public protocol SandboxTierRouting: Sendable {
    func selectTier(
        for commandLine: String,
        policy: SandboxRoutingPolicy,
        isMicroVMReady: Bool
    ) -> SandboxTier

    func evaluateShadowPlan(
        for commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL?,
        homeDirectoryURL: URL
    ) -> (shouldRunInShadow: Bool, forceManualReview: Bool)
}

nonisolated public extension SandboxTierRouting {
    func evaluateShadowPlan(
        for commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL? = nil
    ) -> (shouldRunInShadow: Bool, forceManualReview: Bool) {
        evaluateShadowPlan(
            for: commandLine,
            workspaceRootURL: workspaceRootURL,
            workingDirectoryURL: workingDirectoryURL,
            homeDirectoryURL: FileManager.default.homeDirectoryForCurrentUser
        )
    }
}

// MARK: - Реализация SandboxTierRouter (AC-5)

/// Детерминированный маршрутизатор команд между `Seatbelt` и `Micro-VM` со временем работы `< 0.5 ms` (`AC-5`).
/// Сохраняет нативную скорость macOS SDK (`swift`, `xcodebuild`, `git` всегда остаются в `Seatbelt`)
/// и изолирует интерпретаторы, пакетные менеджеры и сетевые пайплайны в `Micro-VM`.
nonisolated public struct SandboxTierRouter: SandboxTierRouting, Sendable {
    private enum Catalog {
        static let maxUnwrapDepth = 8

        /// Нативные тулчейны и системные утилиты macOS SDK, требующие хостового окружения Darwin (`AC-5`).
        static let macOSNativeToolchains: Set<String> = [
            "swift", "swiftc", "xcodebuild", "xcrun", "codesign", "plutil", "git", "sips", "osascript"
        ]

        /// Внешние интерпретаторы, менеджеры пакетов и компиляторы, изолируемые в `Micro-VM` (`AC-5`).
        static let microVMInterpreterWorkloads: Set<String> = [
            "python", "python3", "pip", "pip3", "uv",
            "node", "npm", "npx", "pnpm", "yarn", "bun", "deno",
            "ruby", "perl", "cargo", "go"
        ]

        /// Сетевые загрузчики, направляемые в `Micro-VM` при использовании в пайплайнах или скриптах (`AC-5`).
        static let networkPipelineBinaries: Set<String> = ["curl", "wget"]

        /// Оболочки POSIX/скриптов, маршрутизируемые в `Micro-VM` при запуске скриптов (`sh`, `bash` — `AC-5`).
        static let scriptShellBinaries: Set<String> = ["sh", "bash"]
        static let allUnwrappableShells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh"]

        /// Расширения исполняемых скриптовых файлов для прямой маршрутизации `./script.py`, `./setup.sh` в `Micro-VM`.
        static let scriptFileExtensions: Set<String> = ["sh", "bash", "py", "js", "mjs", "cjs", "ts", "rb", "pl"]

        /// Подкоманды Git, мутирующие объектную базу `.git`, которые выполняются напрямую без файлового теневого клона.
        static let directGitSubcommands: Set<String> = [
            "add", "commit", "push", "pull", "fetch", "branch", "tag", "stash", "remote", "status", "diff", "log", "show"
        ]
        static let directBuildToolchains: Set<String> = ["swift", "swiftc", "xcodebuild", "xcrun", "codesign"]
    }

    private struct SegmentSummary {
        var executables: [String] = []
        var hasPipe = false
        var hasNetworkFetcher = false
        var hasScriptExecution = false
    }

    private let riskAnalyzer: any ShellCommandRiskAnalyzing

    public init(riskAnalyzer: any ShellCommandRiskAnalyzing = ShellCommandRiskAnalyzer()) {
        self.riskAnalyzer = riskAnalyzer
    }

    public func selectTier(
        for commandLine: String,
        policy: SandboxRoutingPolicy,
        isMicroVMReady: Bool
    ) -> SandboxTier {
        if policy == .seatbeltOnly {
            return .seatbeltProcess
        }

        let trimmed = commandLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return policy == .preferMicroVM ? .microVMContainer : .seatbeltProcess
        }

        let summary = inspectCommandLine(trimmed, depth: 0)
        if summary.executables.contains(where: { Catalog.macOSNativeToolchains.contains($0) }) {
            return .seatbeltProcess
        }

        let isUntrustedInterpreterOrScript = summary.executables.contains(where: { Catalog.microVMInterpreterWorkloads.contains($0) })
            || summary.hasScriptExecution
            || (summary.hasNetworkFetcher && (summary.hasPipe || summary.executables.count > 1))
            || summary.executables.contains(where: { Catalog.networkPipelineBinaries.contains($0) })

        switch policy {
        case .seatbeltOnly:
            return .seatbeltProcess
        case .autoHybrid:
            if isUntrustedInterpreterOrScript {
                return isMicroVMReady ? .microVMContainer : .seatbeltProcess
            }
            return .seatbeltProcess
        case .preferMicroVM:
            return .microVMContainer
        }
    }

    public func evaluateShadowPlan(
        for commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL?,
        homeDirectoryURL: URL
    ) -> (shouldRunInShadow: Bool, forceManualReview: Bool) {
        let assessment = riskAnalyzer.analyze(
            commandLine: commandLine,
            workspaceRootURL: workspaceRootURL,
            workingDirectoryURL: workingDirectoryURL,
            homeDirectoryURL: homeDirectoryURL
        )
        switch assessment {
        case .safeReadOrTest:
            return (false, false)
        case .criticalDestructive:
            return (true, true)
        case .ambiguousMutationOrNetwork:
            if isDirectToolchainOrGitMetadataCommand(commandLine) {
                return (false, false)
            }
            return (true, hasRecursiveDeletionSegment(commandLine))
        }
    }

    private func hasRecursiveDeletionSegment(_ commandLine: String) -> Bool {
        let tokens = ShellCommandLexer.tokenize(commandLine)
        let words = tokens.compactMap { token -> String? in
            if case let .word(w) = token { return w }
            return nil
        }
        guard let first = Self.dropLeadingAssignments(from: words).first else { return false }
        let binary = (first as NSString).lastPathComponent.lowercased()
        if binary == "rm" {
            return words.dropFirst().contains { arg in
                arg.hasPrefix("-") && (arg.contains("r") || arg.contains("R"))
            }
        }
        if binary == "find" {
            return words.dropFirst().contains("-delete")
        }
        return false
    }

    // MARK: - Лексический разбор сегментов и обёрток команд

    private func inspectCommandLine(_ expression: String, depth: Int) -> SegmentSummary {
        guard depth <= Catalog.maxUnwrapDepth else { return SegmentSummary() }
        let tokens = ShellCommandLexer.tokenize(expression)
        var summary = SegmentSummary()
        var currentWords: [String] = []

        func flushSegment() {
            guard !currentWords.isEmpty else { return }
            inspectWords(currentWords, into: &summary, depth: depth)
            currentWords.removeAll(keepingCapacity: true)
        }

        var index = 0
        while index < tokens.count {
            switch tokens[index] {
            case let .word(word):
                currentWords.append(word)
                index += 1
            case let .subshell(subExpr):
                let nested = inspectCommandLine(subExpr, depth: depth + 1)
                merge(nested, into: &summary)
                index += 1
            case let .redirection(kind, _):
                if kind != .descriptorDuplicate, index + 1 < tokens.count, case .word = tokens[index + 1] {
                    index += 2
                } else {
                    index += 1
                }
            case let .controlOperator(op):
                if op == .pipe || op == .pipeStderr { summary.hasPipe = true }
                flushSegment()
                index += 1
            }
        }
        flushSegment()
        return summary
    }

    private func inspectWords(_ rawWords: [String], into summary: inout SegmentSummary, depth: Int) {
        guard depth <= Catalog.maxUnwrapDepth else { return }
        let words = Self.dropLeadingAssignments(from: rawWords)
        guard let first = words.first else { return }
        let binary = (first as NSString).lastPathComponent.lowercased()
        let args = Array(words.dropFirst())

        if binary == "env" {
            let unwrapped = Self.unwrapEnv(args)
            if !unwrapped.isEmpty { inspectWords(unwrapped, into: &summary, depth: depth + 1) }
            return
        }
        if binary == "command" || binary == "nohup" {
            let unwrapped = Array(args.drop { $0.hasPrefix("-") })
            if !unwrapped.isEmpty { inspectWords(unwrapped, into: &summary, depth: depth + 1) }
            return
        }
        if binary == "xargs" {
            let unwrapped = Array(args.drop { $0.hasPrefix("-") })
            if !unwrapped.isEmpty { inspectWords(unwrapped, into: &summary, depth: depth + 1) }
            return
        }

        if Catalog.scriptShellBinaries.contains(binary) {
            summary.hasScriptExecution = true
        }
        if Catalog.allUnwrappableShells.contains(binary), let dashC = Self.extractDashC(from: args) {
            let nested = inspectCommandLine(dashC, depth: depth + 1)
            merge(nested, into: &summary)
            if !Catalog.scriptShellBinaries.contains(binary) { return }
        }

        let ext = (first as NSString).pathExtension.lowercased()
        if Catalog.scriptFileExtensions.contains(ext) {
            summary.hasScriptExecution = true
        }
        if Catalog.networkPipelineBinaries.contains(binary) {
            summary.hasNetworkFetcher = true
        }
        summary.executables.append(binary)
    }

    private func isDirectToolchainOrGitMetadataCommand(_ commandLine: String) -> Bool {
        let tokens = ShellCommandLexer.tokenize(commandLine)
        for token in tokens {
            if case let .redirection(kind, _) = token, kind.isMutatingFileRedirect { return false }
        }
        let summary = inspectCommandLine(commandLine, depth: 0)
        guard !summary.executables.isEmpty else { return false }
        if summary.executables.allSatisfy({ Catalog.directBuildToolchains.contains($0) }) {
            return true
        }
        if summary.executables == ["git"] {
            let words = Self.dropLeadingAssignments(from: tokens.compactMap { if case let .word(w) = $0 { return w }; return nil })
            let sub = words.dropFirst().first { !$0.hasPrefix("-") } ?? ""
            return Catalog.directGitSubcommands.contains(sub)
        }
        return false
    }

    private func merge(_ other: SegmentSummary, into target: inout SegmentSummary) {
        target.executables.append(contentsOf: other.executables)
        if other.hasPipe { target.hasPipe = true }
        if other.hasNetworkFetcher { target.hasNetworkFetcher = true }
        if other.hasScriptExecution { target.hasScriptExecution = true }
    }

    private static func dropLeadingAssignments(from words: [String]) -> [String] {
        var idx = 0
        while idx < words.count, let eq = words[idx].firstIndex(of: "="), eq > words[idx].startIndex,
              words[idx][..<eq].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
            idx += 1
        }
        return Array(words[idx...])
    }

    private static func unwrapEnv(_ args: [String]) -> [String] {
        var idx = 0
        while idx < args.count {
            let item = args[idx]
            if item == "--" { idx += 1; break }
            if item == "-u" || item == "--unset" || item == "-C" || item == "--chdir" { idx += 2; continue }
            if item.hasPrefix("-") || item.contains("=") { idx += 1; continue }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    private static func extractDashC(from args: [String]) -> String? {
        for idx in args.indices where args[idx] == "-c" || (args[idx].hasPrefix("-") && !args[idx].hasPrefix("--") && args[idx].dropFirst().contains("c")) {
            if idx + 1 < args.count { return args[idx + 1] }
        }
        return nil
    }
}
