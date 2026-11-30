// ABOUTME: EngineSandbox/Seatbelt/SandboxTierRouter.swift
// ROLE: Гибридный маршрутизатор команд между контурами Seatbelt (Tier 1) и Micro-VM (Tier 2) с оценкой плана Shadow CoW.
// BOUNDARIES: nonisolated; запрещены запуск процессов, сетевые запросы и обращение к Virtualization.framework.
// CONTEXT: Реализует SandboxTierRouting поверх ShellCommandRiskAnalyzer, выбирая контур исполнения для EngineRuntime и ShadowWorkspaceDryRunService.

package import Domain
package import Foundation

// MARK: - Протокол гибридной маршрутизации контура песочницы

/// Контракт выбора контура изоляции (`Seatbelt` vs `Micro-VM`) и плана теневого прогона (`Shadow CoW`) для
/// shell-команды.
package protocol SandboxTierRouting: Sendable {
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

package extension SandboxTierRouting {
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

// MARK: - Реализация SandboxTierRouter

/// Детерминированный маршрутизатор команд между `Seatbelt` и `Micro-VM` поверх `ShellCommandLexer` и
/// `ShellCommandRiskAnalyzer`.
/// Сохраняет нативную скорость macOS SDK (`swift`, `xcodebuild`, `git` всегда остаются в `Seatbelt`)
/// и изолирует внешние интерпретаторы, пакетные менеджеры и сетевые пайплайны в `Micro-VM`.
package struct SandboxTierRouter: SandboxTierRouting, Sendable {
    private enum Catalog {
        static let maxUnwrapDepth = 8
        static let optionPrefix = "-"
        static let longOptionPrefix = "--"
        static let assignmentSeparator: Character = "="
        static let underscoreChar: Character = "_"
        static let dashCShortFlag = "-c"
        static let dashCChar: Character = "c"
        static let recursiveLowerChar: Character = "r"
        static let recursiveUpperChar: Character = "R"
        static let findDeleteFlag = "-delete"
        static let rmBinary = "rm"
        static let findBinary = "find"
        static let envBinary = "env"
        static let commandBinary = "command"
        static let nohupBinary = "nohup"
        static let xargsBinary = "xargs"
        static let gitBinary = "git"
        static let envFlagsWithArgument: Set<String> = ["-u", "--unset", "-C", "--chdir"]

        static let macOSNativeToolchains: Set<String> = [
            "swift", "swiftc", "xcodebuild", "xcrun", "codesign", "plutil", "git", "sips"
        ]

        static let microVMInterpreterWorkloads: Set<String> = [
            "python", "python3", "pip", "pip3", "uv",
            "node", "npm", "npx", "pnpm", "yarn", "bun", "deno",
            "ruby", "perl", "cargo", "go"
        ]

        static let networkPipelineBinaries: Set<String> = ["curl", "wget"]
        static let scriptShellBinaries: Set<String> = ["sh", "bash"]
        static let allUnwrappableShells: Set<String> = ["sh", "bash", "zsh", "dash", "ksh"]
        static let scriptFileExtensions: Set<String> = ["sh", "bash", "py", "js", "mjs", "cjs", "ts", "rb", "pl"]

        static let directGitSubcommands: Set<String> = [
            "add", "commit", "push", "pull", "fetch", "branch", "tag", "stash", "remote", "status", "diff", "log",
            "show"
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

    package init(riskAnalyzer: any ShellCommandRiskAnalyzing = ShellCommandRiskAnalyzer()) {
        self.riskAnalyzer = riskAnalyzer
    }

    package func selectTier(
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
        let isPureNativeToolchain = !summary.executables.isEmpty
            && summary.executables.allSatisfy { Catalog.macOSNativeToolchains.contains($0) }
            && !summary.hasScriptExecution
            && !summary.hasNetworkFetcher
        if isPureNativeToolchain {
            return .seatbeltProcess
        }

        let isUntrustedInterpreterOrScript = summary.executables
            .contains(where: { Catalog.microVMInterpreterWorkloads.contains($0) })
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

    package func evaluateShadowPlan(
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

    /// Разрешает прямой запуск в Micro-VM без APFS CoW только для сугубо read-only команд инспекции гостевой
    /// ОС/воркспейса
    /// (без редиректов, подоболочек, переменных, секретов хоста и защищённых путей).
    package func isReadOnlyMicroVMGuestInspection(
        _ commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let trimmed = commandLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lexResult = ShellCommandLexer.lex(trimmed)
        guard !lexResult.hasUnterminatedConstruct, !lexResult.hasVariableExpansion else {
            return false
        }

        let summary = inspectCommandLine(trimmed, depth: 0)
        guard !summary.executables.isEmpty,
              !summary.hasScriptExecution,
              !summary.hasNetworkFetcher,
              summary.executables.allSatisfy({ SandboxTokens.ShellInspection.safeReadOnlyBinaries.contains($0) }) else {
            return false
        }

        var currentWords: [String] = []
        let resolvedWorkDir = (workingDirectoryURL ?? workspaceRootURL).standardizedFileURL
        for token in lexResult.tokens {
            switch token {
            case .redirection, .subshell:
                return false
            case let .controlOperator(op):
                if op == .background || !Self.areMicroVMReadOnlyWordsSafe(
                    currentWords,
                    workspaceRootURL: workspaceRootURL,
                    workingDirectoryURL: resolvedWorkDir,
                    homeDirectoryURL: homeDirectoryURL
                ) {
                    return false
                }
                currentWords.removeAll(keepingCapacity: true)
            case let .word(word):
                currentWords.append(word)
            }
        }
        return Self.areMicroVMReadOnlyWordsSafe(
            currentWords,
            workspaceRootURL: workspaceRootURL,
            workingDirectoryURL: resolvedWorkDir,
            homeDirectoryURL: homeDirectoryURL
        )
    }

    private static func areMicroVMReadOnlyWordsSafe(
        _ words: [String],
        workspaceRootURL: URL,
        workingDirectoryURL: URL,
        homeDirectoryURL: URL
    ) -> Bool {
        guard !words.isEmpty else { return false }
        let stripped = dropLeadingAssignments(from: words)
        guard stripped.count == words.count,
              let commandWord = stripped.first,
              !commandWord.contains(SandboxTokens.pathSeparator),
              SandboxTokens.ShellInspection.safeReadOnlyBinaries.contains(commandWord.lowercased()) else {
            return false
        }
        let homePath = homeDirectoryURL.standardizedFileURL.path
        for token in stripped.dropFirst() where !token.hasPrefix(Catalog.optionPrefix) {
            if ProtectedPathPolicy.isWriteProtected(relativePath: token)
                || ProtectedPathPolicy.isSecretOrProtectedAttachment(
                    url: URL(fileURLWithPath: token, relativeTo: workingDirectoryURL),
                    relativePath: token
                ) {
                return false
            }
            if token.hasPrefix("~/") || token.hasPrefix(homePath) || token.hasPrefix("/Users/") {
                return false
            }
            let resolvedURL = URL(fileURLWithPath: token, relativeTo: workingDirectoryURL).standardizedFileURL
            let relPath = PathCanonicalizer.relativePath(
                fromRootPath: workspaceRootURL.standardizedFileURL.path,
                toTargetPath: resolvedURL.path
            )
            if ProtectedPathPolicy.isWriteProtected(relativePath: relPath)
                || ProtectedPathPolicy.isSecretOrProtectedAttachment(url: resolvedURL, relativePath: relPath) {
                return false
            }
        }
        return true
    }

    private func hasRecursiveDeletionSegment(_ commandLine: String) -> Bool {
        let tokens = ShellCommandLexer.tokenize(commandLine)
        let words = tokens.compactMap { token -> String? in
            if case let .word(word) = token {
                return word
            }
            return nil
        }
        guard let first = Self.dropLeadingAssignments(from: words).first else { return false }
        let binary = (first as NSString).lastPathComponent.lowercased()
        if binary == Catalog.rmBinary {
            return words.dropFirst().contains { arg in
                arg.hasPrefix(Catalog.optionPrefix)
                    && (arg.contains(Catalog.recursiveLowerChar) || arg.contains(Catalog.recursiveUpperChar))
            }
        }
        if binary == Catalog.findBinary {
            return words.dropFirst().contains(Catalog.findDeleteFlag)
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
                if op == .pipe || op == .pipeStderr {
                    summary.hasPipe = true
                }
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

        if let unwrapped = Self.unwrapWrapperArguments(binary: binary, args: args) {
            if !unwrapped.isEmpty {
                inspectWords(unwrapped, into: &summary, depth: depth + 1)
            }
            return
        }

        if Catalog.scriptShellBinaries.contains(binary) {
            summary.hasScriptExecution = true
        }
        if Catalog.allUnwrappableShells.contains(binary), let dashC = Self.extractDashC(from: args) {
            let nested = inspectCommandLine(dashC, depth: depth + 1)
            merge(nested, into: &summary)
            if !Catalog.scriptShellBinaries.contains(binary) {
                return
            }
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

    private static func unwrapWrapperArguments(binary: String, args: [String]) -> [String]? {
        if binary == Catalog.envBinary {
            return unwrapEnv(args)
        }
        if binary == Catalog.commandBinary || binary == Catalog.nohupBinary || binary == Catalog.xargsBinary {
            return Array(args.drop { $0.hasPrefix(Catalog.optionPrefix) })
        }
        return nil
    }

    private func isDirectToolchainOrGitMetadataCommand(_ commandLine: String) -> Bool {
        let tokens = ShellCommandLexer.tokenize(commandLine)
        for token in tokens {
            if case let .redirection(kind, _) = token, kind.isMutatingFileRedirect {
                return false
            }
        }
        let summary = inspectCommandLine(commandLine, depth: 0)
        guard !summary.executables.isEmpty else { return false }
        if summary.executables.allSatisfy({ Catalog.directBuildToolchains.contains($0) }) {
            return true
        }
        if summary.executables == [Catalog.gitBinary] {
            let words = Self.dropLeadingAssignments(from: tokens.compactMap { token in
                if case let .word(word) = token {
                    return word
                }
                return nil
            })
            let sub = words.dropFirst().first { !$0.hasPrefix(Catalog.optionPrefix) } ?? SandboxTokens
                .emptyEnvironmentValue
            return Catalog.directGitSubcommands.contains(sub)
        }
        return false
    }

    private func merge(_ other: SegmentSummary, into target: inout SegmentSummary) {
        target.executables.append(contentsOf: other.executables)
        if other.hasPipe {
            target.hasPipe = true
        }
        if other.hasNetworkFetcher {
            target.hasNetworkFetcher = true
        }
        if other.hasScriptExecution {
            target.hasScriptExecution = true
        }
    }

    private static func dropLeadingAssignments(from words: [String]) -> [String] {
        var idx = 0
        while idx < words.count,
              let eq = words[idx].firstIndex(of: Catalog.assignmentSeparator),
              eq > words[idx].startIndex,
              words[idx][..<eq].allSatisfy({ $0.isLetter || $0.isNumber || $0 == Catalog.underscoreChar }) {
            idx += 1
        }
        return Array(words[idx...])
    }

    private static func unwrapEnv(_ args: [String]) -> [String] {
        var idx = 0
        while idx < args.count {
            let item = args[idx]
            if item == Catalog.longOptionPrefix {
                idx += 1; break
            }
            if Catalog.envFlagsWithArgument.contains(item) {
                idx += 2; continue
            }
            if item.hasPrefix(Catalog.optionPrefix) || item.contains(Catalog.assignmentSeparator) {
                idx += 1; continue
            }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    private static func extractDashC(from args: [String]) -> String? {
        for idx in args.indices where args[idx] == Catalog.dashCShortFlag
            || (args[idx].hasPrefix(Catalog.optionPrefix)
                && !args[idx].hasPrefix(Catalog.longOptionPrefix)
                && args[idx].dropFirst().contains(Catalog.dashCChar)) {
            if idx + 1 < args.count {
                return args[idx + 1]
            }
        }
        return nil
    }
}
