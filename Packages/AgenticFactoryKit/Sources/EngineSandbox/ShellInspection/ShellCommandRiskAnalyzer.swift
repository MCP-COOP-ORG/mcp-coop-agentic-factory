// ABOUTME: EngineSandbox/ShellInspection/ShellCommandRiskAnalyzer.swift
// ROLE: Ядро оркестрации статического анализатора риска shell-команд (сегментация конвейеров, подоболочек и агрегация вердиктов).
// BOUNDARIES: Запрещены запуск внешних процессов, обращение к LLM-классификатору [DEC] и предметные правила конкретных утилит (вынесены в +Rules).
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Foundation

/// Трёхуровневый вердикт статического инспектора безопасности shell-команды.
package enum ShellCommandRiskAssessment: Sendable, Equatable {
    case safeReadOrTest
    case ambiguousMutationOrNetwork(reasons: [String])
    case criticalDestructive(reasons: [String])
}

/// Контракт детерминированного анализатора риска shell-строки.
package protocol ShellCommandRiskAnalyzing: Sendable {
    func analyze(
        commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL?,
        homeDirectoryURL: URL
    ) -> ShellCommandRiskAssessment
}

package extension ShellCommandRiskAnalyzing {
    // periphery:ignore
    func analyze(
        commandLine: String,
        workspaceRootURL: URL
    ) -> ShellCommandRiskAssessment {
        analyze(
            commandLine: commandLine,
            workspaceRootURL: workspaceRootURL,
            workingDirectoryURL: nil,
            homeDirectoryURL: FileManager.default.homeDirectoryForCurrentUser
        )
    }

    // periphery:ignore
    func analyze(
        commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL?
    ) -> ShellCommandRiskAssessment {
        analyze(
            commandLine: commandLine,
            workspaceRootURL: workspaceRootURL,
            workingDirectoryURL: workingDirectoryURL,
            homeDirectoryURL: FileManager.default.homeDirectoryForCurrentUser
        )
    }
}

/// Детерминированный анализатор shell-команд со временем работы `< 1 ms` без обращения к внешним процессам.
package struct ShellCommandRiskAnalyzer: ShellCommandRiskAnalyzing, Sendable {
    typealias Rules = SandboxTokens.ShellInspection

    enum LexLiterals {
        static let privateVarPrefix = "/private/var"
        static let privateVarSlashPrefix = "/private/var/"
        static let varPrefix = "/var"
        static let privateTmpPrefix = "/private/tmp"
        static let privateTmpSlashPrefix = "/private/tmp/"
        static let tmpPrefix = "/tmp"
        static let tilde = "~"
        static let tildeSlash = "~/"
        static let parentDotDot = ".."
        static let parentDotDotSlash = "../"
        static let schemeDelimiter = "://"
        static let sshGitPrefix = "git@"
    }

    struct CommandSegment {
        var words: [String] = []
        var redirections: [(kind: ShellRedirectionKind, rawToken: String, target: String?)] = []
        var subshells: [String] = []
        var precededByPipe = false
        var runsInBackground = false
    }

    struct AnalysisContext {
        let workspaceRootPath: String
        let workingDirectoryPath: String
        let homeDirectoryPath: String
    }

    package init() {}

    package func analyze(
        commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> ShellCommandRiskAssessment {
        let context = AnalysisContext(
            workspaceRootPath: Self.normalizeAliasPath(workspaceRootURL.standardizedFileURL.path),
            workingDirectoryPath: Self
                .normalizeAliasPath((workingDirectoryURL ?? workspaceRootURL).standardizedFileURL.path),
            homeDirectoryPath: Self.normalizeAliasPath(homeDirectoryURL.standardizedFileURL.path)
        )
        return evaluateExpression(commandLine, context: context, depth: 0)
    }

    func evaluateExpression(_ expression: String, context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        guard depth <= Rules.maxUnwrapDepth else {
            return .ambiguousMutationOrNetwork(reasons: ["Nested command wrapper depth limit exceeded"])
        }
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .safeReadOrTest }

        let lexResult = ShellCommandLexer.lex(trimmed)
        let segments = Self.buildSegments(from: lexResult.tokens)
        var critical: [String] = []
        var ambiguous: [String] = []
        if lexResult.hasUnterminatedConstruct {
            ambiguous.append("Command contains unterminated quote or subshell construct")
        }

        for idx in segments.indices where segments[idx].precededByPipe && idx > 0 {
            if let upstream = Self.primaryBinaryName(in: segments[idx - 1].words),
               let downstream = Self.primaryBinaryName(in: segments[idx].words),
               Rules.networkFetchers.contains(upstream),
               Rules.remotePipeSinks.contains(downstream) {
                critical.append("Remote network stream '\(upstream)' piped directly into interpreter '\(downstream)'")
            }
        }
        for segment in segments {
            merge(evaluateSegment(segment, context: context, depth: depth), critical: &critical, ambiguous: &ambiguous)
        }
        return finalize(critical: critical, ambiguous: ambiguous)
    }

    private func evaluateSegment(_ segment: CommandSegment, context: AnalysisContext,
                                 depth: Int) -> ShellCommandRiskAssessment {
        var critical: [String] = []
        var ambiguous: [String] = []
        if segment.runsInBackground {
            ambiguous.append("Background execution operator '&' requires review")
        }
        for subshell in segment.subshells {
            merge(
                evaluateExpression(subshell, context: context, depth: depth + 1),
                critical: &critical,
                ambiguous: &ambiguous
            )
        }
        for redirect in segment.redirections {
            if let target = redirect.target {
                checkPathToken(target, isExec: false, context: context, critical: &critical)
            }
            if redirect.kind.isMutatingFileRedirect {
                ambiguous.append("Filesystem output redirection '\(redirect.rawToken)' mutates state")
            }
        }

        let (assignments, commandWords) = Self.splitLeadingEnvAssignments(from: segment.words)
        for assignment in assignments {
            let upper = assignment.uppercased()
            if Rules.dangerousEnvPrefixes.contains(where: { upper.hasPrefix($0) }) {
                ambiguous.append("Environment override '\(assignment)' alters execution lookup")
            }
            checkPathToken(assignment, isExec: false, context: context, critical: &critical)
        }
        guard !commandWords.isEmpty else {
            if !assignments.isEmpty {
                ambiguous.append("Shell variable assignment may alter state")
            }
            return finalize(critical: critical, ambiguous: ambiguous)
        }

        checkPathToken(commandWords[0], isExec: true, context: context, critical: &critical)
        for arg in commandWords.dropFirst() {
            checkPathToken(arg, isExec: false, context: context, critical: &critical)
        }
        merge(
            evaluateCommandWords(commandWords, context: context, depth: depth),
            critical: &critical,
            ambiguous: &ambiguous
        )
        return finalize(critical: critical, ambiguous: ambiguous)
    }

    private static func buildSegments(from tokens: [ShellToken]) -> [CommandSegment] {
        var segments: [CommandSegment] = []
        var current = CommandSegment()
        var idx = 0
        while idx < tokens.count {
            switch tokens[idx] {
            case let .word(word):
                current.words.append(word)
                idx += 1
            case let .subshell(sub):
                current.subshells.append(sub)
                idx += 1
            case let .redirection(kind, raw):
                if kind != .descriptorDuplicate, idx + 1 < tokens.count, case let .word(target) = tokens[idx + 1] {
                    current.redirections.append((kind, raw, target))
                    idx += 2
                } else {
                    current.redirections.append((kind, raw, nil))
                    idx += 1
                }
            case let .controlOperator(op):
                if op == .background {
                    current.runsInBackground = true
                }
                segments.append(current)
                current = CommandSegment(precededByPipe: op == .pipe || op == .pipeStderr)
                idx += 1
            }
        }
        if !current.words.isEmpty || !current.redirections.isEmpty || !current.subshells.isEmpty || current
            .precededByPipe {
            segments.append(current)
        }
        return segments
    }

    static func splitLeadingEnvAssignments(from words: [String]) -> ([String], [String]) {
        var idx = 0
        while idx < words.count, isShellAssignment(words[idx]) {
            idx += 1
        }
        return (Array(words[..<idx]), Array(words[idx...]))
    }

    static func isShellAssignment(_ word: String) -> Bool {
        guard let eq = word.firstIndex(of: "="),
              eq > word.startIndex,
              let first = word.first,
              first.isLetter || first == "_" else { return false }
        return word[..<eq].allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    private static func primaryBinaryName(in words: [String]) -> String? {
        splitLeadingEnvAssignments(from: words).1.first.map { ($0 as NSString).lastPathComponent }
    }

    private func merge(_ result: ShellCommandRiskAssessment, critical: inout [String], ambiguous: inout [String]) {
        switch result {
        case .safeReadOrTest:
            break
        case let .ambiguousMutationOrNetwork(reasons):
            ambiguous.append(contentsOf: reasons)
        case let .criticalDestructive(reasons):
            critical.append(contentsOf: reasons)
        }
    }

    private func finalize(critical: [String], ambiguous: [String]) -> ShellCommandRiskAssessment {
        if !critical.isEmpty {
            return .criticalDestructive(reasons: Self.deduplicated(critical))
        }
        if !ambiguous.isEmpty {
            return .ambiguousMutationOrNetwork(reasons: Self.deduplicated(ambiguous))
        }
        return .safeReadOrTest
    }

    private static func deduplicated(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }
}
