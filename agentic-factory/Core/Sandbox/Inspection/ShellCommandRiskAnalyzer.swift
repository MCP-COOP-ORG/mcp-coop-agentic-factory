//
//  ShellCommandRiskAnalyzer.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Inspection
//  Детерминированный AST/токен-анализатор риска shell-команд (< 1 ms) с разворачиванием обёрток, контролем границ воркспейса и защитой критических путей (AC-2, AC-4 / Sendable / Zero Magic)
//

import Foundation

/// Трёхуровневый вердикт статического инспектора безопасности shell-команды (`AC-2`, `AC-4`).
nonisolated public enum ShellCommandRiskAssessment: Sendable, Equatable {
    case safeReadOrTest
    case ambiguousMutationOrNetwork(reasons: [String])
    case criticalDestructive(reasons: [String])
}

/// Контракт детерминированного анализатора риска shell-строки (`AC-2`).
nonisolated public protocol ShellCommandRiskAnalyzing: Sendable {
    func analyze(
        commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL?,
        homeDirectoryURL: URL
    ) -> ShellCommandRiskAssessment
}

nonisolated public extension ShellCommandRiskAnalyzing {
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

/// Детерминированный анализатор shell-команд со временем работы `< 1 ms` без обращения к внешним процессам (`AC-2`).
nonisolated public struct ShellCommandRiskAnalyzer: ShellCommandRiskAnalyzing, Sendable {
    private enum Rules {
        static let maxUnwrapDepth = 8
        static let safeReadOnlyBinaries: Set<String> = [
            "ls", "pwd", "cat", "head", "tail", "wc", "stat", "grep", "rg", "which", "uname", "echo", "true", "false"
        ]
        static let shellInterpreters: Set<String> = ["sh", "bash", "zsh", "dash", "ksh", "fish"]
        static let remotePipeSinks: Set<String> = [
            "sh", "bash", "zsh", "dash", "ksh", "fish", "eval", "python", "python3", "ruby", "perl", "node", "osascript"
        ]
        static let networkFetchers: Set<String> = ["curl", "wget", "fetch", "nc", "ncat"]
        static let criticalSystemBinaries: Set<String> = [
            "sudo", "su", "doas", "chown", "mkfs", "dd", "diskutil", "launchctl", "killall",
            "reboot", "shutdown", "halt", "csrutil", "spctl", "security"
        ]
        static let safeSystemExecPrefixes: [String] = [
            "/usr/bin/", "/bin/", "/usr/sbin/", "/sbin/", "/opt/homebrew/bin/",
            "/usr/local/bin/", "/Library/Developer/CommandLineTools/usr/bin/"
        ]
        static let allowedDevPseudoPaths: Set<String> = ["/dev/null", "/dev/stdout", "/dev/stderr", "/dev/fd"]
        static let dangerousEnvPrefixes: [String] = ["DYLD_", "LD_", "GIT_SSH_COMMAND", "PATH="]
        static let findForbiddenFlags: Set<String> = ["-delete", "-exec", "-execdir", "-ok", "-okdir", "-fprint", "-fprintf", "-fls"]
        static let gitSafeSubcommands: Set<String> = ["status", "diff", "log", "show"]
        static let gitBranchMutatingFlags: Set<String> = [
            "-d", "-D", "--delete", "-m", "-M", "--move", "-c", "-C", "--copy", "-u", "--set-upstream-to", "-f", "--force"
        ]
        static let dangerousRootTargets: Set<String> = [
            "/", "/*", ".", "./", "..", "*", "./*", "~", "$HOME", "${HOME}", "$PWD", "${PWD}"
        ]
    }

    private struct CommandSegment {
        var words: [String] = []
        var redirections: [(kind: ShellRedirectionKind, rawToken: String, target: String?)] = []
        var subshells: [String] = []
        var precededByPipe = false
        var runsInBackground = false
    }

    private struct AnalysisContext {
        let workspaceRootPath: String
        let workingDirectoryPath: String
        let homeDirectoryPath: String
    }

    public init() {}

    public func analyze(
        commandLine: String,
        workspaceRootURL: URL,
        workingDirectoryURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> ShellCommandRiskAssessment {
        let context = AnalysisContext(
            workspaceRootPath: Self.normalizeAliasPath(workspaceRootURL.standardizedFileURL.path),
            workingDirectoryPath: Self.normalizeAliasPath((workingDirectoryURL ?? workspaceRootURL).standardizedFileURL.path),
            homeDirectoryPath: Self.normalizeAliasPath(homeDirectoryURL.standardizedFileURL.path)
        )
        return evaluateExpression(commandLine, context: context, depth: 0)
    }

    private func evaluateExpression(_ expression: String, context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        guard depth <= Rules.maxUnwrapDepth else {
            return .ambiguousMutationOrNetwork(reasons: ["Nested command wrapper depth limit exceeded"])
        }
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .safeReadOrTest }

        let lexResult = ShellCommandLexer.lex(trimmed)
        let segments = Self.buildSegments(from: lexResult.tokens)
        var critical: [String] = [], ambiguous: [String] = []
        if lexResult.hasUnterminatedConstruct {
            ambiguous.append("Command contains unterminated quote or subshell construct")
        }

        for idx in segments.indices where segments[idx].precededByPipe && idx > 0 {
            if let up = Self.primaryBinaryName(in: segments[idx - 1].words),
               let down = Self.primaryBinaryName(in: segments[idx].words),
               Rules.networkFetchers.contains(up), Rules.remotePipeSinks.contains(down) {
                critical.append("Remote network stream '\(up)' piped directly into interpreter '\(down)'")
            }
        }
        for segment in segments {
            merge(evaluateSegment(segment, context: context, depth: depth), critical: &critical, ambiguous: &ambiguous)
        }
        return finalize(critical: critical, ambiguous: ambiguous)
    }

    private func evaluateSegment(_ segment: CommandSegment, context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        var critical: [String] = [], ambiguous: [String] = []
        if segment.runsInBackground { ambiguous.append("Background execution operator '&' requires review") }
        for subshell in segment.subshells {
            merge(evaluateExpression(subshell, context: context, depth: depth + 1), critical: &critical, ambiguous: &ambiguous)
        }
        for redirect in segment.redirections {
            if let target = redirect.target { checkPathToken(target, isExec: false, context: context, critical: &critical) }
            if redirect.kind.isMutatingFileRedirect { ambiguous.append("Filesystem output redirection '\(redirect.rawToken)' mutates state") }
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
            if !assignments.isEmpty { ambiguous.append("Shell variable assignment may alter state") }
            return finalize(critical: critical, ambiguous: ambiguous)
        }

        checkPathToken(commandWords[0], isExec: true, context: context, critical: &critical)
        for arg in commandWords.dropFirst() { checkPathToken(arg, isExec: false, context: context, critical: &critical) }
        merge(evaluateCommandWords(commandWords, context: context, depth: depth), critical: &critical, ambiguous: &ambiguous)
        return finalize(critical: critical, ambiguous: ambiguous)
    }

    private func evaluateCommandWords(_ words: [String], context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        let executable = (words[0] as NSString).lastPathComponent
        let args = Array(words.dropFirst())
        if Rules.criticalSystemBinaries.contains(executable) {
            return .criticalDestructive(reasons: ["Privileged or destructive system utility '\(executable)'"])
        }

        switch executable {
        case "env":
            let unwrapped = Self.unwrapEnvArguments(args)
            return unwrapped.isEmpty ? .safeReadOrTest : evaluateCommandWords(unwrapped, context: context, depth: depth + 1)
        case "command":
            if let first = args.first, (first == "-v" || first == "-V") { return .safeReadOrTest }
            let unwrapped = Array(args.drop { $0 == "-p" || $0 == "--" })
            return unwrapped.isEmpty ? .safeReadOrTest : evaluateCommandWords(unwrapped, context: context, depth: depth + 1)
        case "nohup":
            if !args.isEmpty, case let .criticalDestructive(r) = evaluateCommandWords(args, context: context, depth: depth + 1) {
                return .criticalDestructive(reasons: r)
            }
            return .ambiguousMutationOrNetwork(reasons: ["'nohup' detaches background process and writes output"])
        case "xargs":
            let unwrapped = Self.unwrapXargsTarget(args)
            if !unwrapped.isEmpty, case let .criticalDestructive(r) = evaluateCommandWords(unwrapped, context: context, depth: depth + 1) {
                return .criticalDestructive(reasons: r)
            }
            return .ambiguousMutationOrNetwork(reasons: ["'xargs' dynamic argument execution"])
        case "eval":
            if case let .criticalDestructive(r) = evaluateExpression(args.joined(separator: " "), context: context, depth: depth + 1) {
                return .criticalDestructive(reasons: r)
            }
            return .ambiguousMutationOrNetwork(reasons: ["Dynamic 'eval' shell evaluation"])
        case _ where Rules.shellInterpreters.contains(executable):
            if let scriptExpr = Self.extractShellDashCExpression(from: args) {
                return evaluateExpression(scriptExpr, context: context, depth: depth + 1)
            }
            return .ambiguousMutationOrNetwork(reasons: ["Shell interpreter '\(executable)' script execution"])
        case "rm": return evaluateRm(args: args, context: context)
        case "chmod": return evaluateChmod(args: args)
        case "git": return evaluateGit(args: args)
        case "find": return evaluateFind(args: args, context: context, depth: depth)
        case "swift":
            return (args.count == 1 && (args[0] == "--version" || args[0] == "-version"))
                ? .safeReadOrTest : .ambiguousMutationOrNetwork(reasons: ["Swift toolchain command may build artifacts or run code"])
        case "xcodebuild":
            return (args.count == 1 && (args[0] == "-version" || args[0] == "--version"))
                ? .safeReadOrTest : .ambiguousMutationOrNetwork(reasons: ["'xcodebuild' compiles targets or mutates DerivedData"])
        case _ where Rules.safeReadOnlyBinaries.contains(executable):
            return .safeReadOrTest
        default:
            return .ambiguousMutationOrNetwork(reasons: ["Command '\(executable)' may mutate workspace or use network"])
        }
    }

    private func evaluateRm(args: [String], context: AnalysisContext) -> ShellCommandRiskAssessment {
        var hasRecursive = false, hasForce = false, parsingFlags = true, targets: [String] = []
        for arg in args {
            if parsingFlags && arg == "--" { parsingFlags = false; continue }
            if parsingFlags && arg.hasPrefix("-") && arg.count > 1 {
                if arg == "--recursive" { hasRecursive = true; continue }
                if arg == "--force" { hasForce = true; continue }
                if !arg.hasPrefix("--") {
                    if arg.dropFirst().contains(where: { $0 == "r" || $0 == "R" }) { hasRecursive = true }
                    if arg.dropFirst().contains("f") { hasForce = true }
                    continue
                }
            }
            targets.append(arg)
        }
        if hasRecursive {
            for target in targets {
                let trimmed = target.count > 1 && target.hasSuffix("/") ? String(target.dropLast()) : target
                if Rules.dangerousRootTargets.contains(target) || Rules.dangerousRootTargets.contains(trimmed)
                    || target.hasPrefix("$") || target.contains("*") {
                    return .criticalDestructive(reasons: ["Recursive 'rm' targets root, workspace root, or wildcard '\(target)'"])
                }
                let resolved = Self.resolveLexicalPath(trimmed, context: context)
                if resolved == context.workspaceRootPath || !SandboxTokens.isSubpath(resolved, withinRoot: context.workspaceRootPath) {
                    return .criticalDestructive(reasons: ["Recursive 'rm' targets workspace root or external path '\(target)'"])
                }
            }
            if hasForce && targets.isEmpty { return .criticalDestructive(reasons: ["Forced recursive 'rm' without bounded target"]) }
        }
        return .ambiguousMutationOrNetwork(reasons: ["File deletion via 'rm'"])
    }

    private func evaluateChmod(args: [String]) -> ShellCommandRiskAssessment {
        let recursive = args.contains("-R") || args.contains("--recursive")
        let worldWritable = args.contains("777") || args.contains("666") || args.contains("a+rwx")
        if recursive && worldWritable {
            return .criticalDestructive(reasons: ["Recursive world-writable permission change 'chmod -R 777'"])
        }
        return .ambiguousMutationOrNetwork(reasons: ["Permission modification via 'chmod'"])
    }

    private func evaluateGit(args: [String]) -> ShellCommandRiskAssessment {
        var idx = 0, hasConfigOverride = false
        while idx < args.count {
            let t = args[idx]
            if t == "--no-pager" || t == "--no-optional-locks" { idx += 1 }
            else if t == "-C" || t == "-c" { if t == "-c" { hasConfigOverride = true }; idx += 2 }
            else if t == "--version" || t == "-v" { return .safeReadOrTest }
            else if t.hasPrefix("-") { idx += 1 }
            else { break }
        }
        guard idx < args.count else { return .safeReadOrTest }
        let sub = args[idx], subArgs = Array(args[(idx + 1)...])

        if sub == "reset" && subArgs.contains("--hard") {
            return .criticalDestructive(reasons: ["Destructive 'git reset --hard' discards uncommitted work"])
        }
        if sub == "clean" && subArgs.contains(where: { $0 == "--force" || ($0.hasPrefix("-") && !$0.hasPrefix("--") && $0.contains("f")) }) {
            return .criticalDestructive(reasons: ["Destructive 'git clean -f' permanently removes untracked files"])
        }
        if sub == "push" && subArgs.contains(where: { $0 == "--force" || $0 == "-f" || $0.hasPrefix("--force-with-lease") || ($0.hasPrefix("+") && $0.count > 1) }) {
            return .criticalDestructive(reasons: ["Destructive 'git push --force' rewrites remote history"])
        }
        if sub == "checkout" && (subArgs == ["--", "."] || subArgs == ["."]) {
            return .criticalDestructive(reasons: ["Destructive 'git checkout -- .' discards all working tree changes"])
        }
        if Rules.gitSafeSubcommands.contains(sub) {
            if hasConfigOverride || subArgs.contains(where: { $0 == "--output" || $0.hasPrefix("--output=") }) {
                return .ambiguousMutationOrNetwork(reasons: ["'git \(sub)' with config override or file output"])
            }
            return .safeReadOrTest
        }
        if sub == "branch" {
            if hasConfigOverride || subArgs.contains(where: { Rules.gitBranchMutatingFlags.contains($0) }) || subArgs.contains(where: { !$0.hasPrefix("-") }) {
                return .ambiguousMutationOrNetwork(reasons: ["'git branch' creates, modifies, or deletes branch references"])
            }
            return .safeReadOrTest
        }
        return .ambiguousMutationOrNetwork(reasons: ["Git subcommand 'git \(sub)' mutates repository or accesses remote"])
    }

    private func evaluateFind(args: [String], context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        if let execIdx = args.firstIndex(where: { $0 == "-exec" || $0 == "-execdir" || $0 == "-ok" || $0 == "-okdir" }) {
            let tail = Array(args[(execIdx + 1)...].prefix { $0 != ";" && $0 != "+" })
            if !tail.isEmpty, case let .criticalDestructive(r) = evaluateCommandWords(tail, context: context, depth: depth + 1) {
                return .criticalDestructive(reasons: r)
            }
            return .ambiguousMutationOrNetwork(reasons: ["'find' executes external command per match"])
        }
        return args.contains(where: { Rules.findForbiddenFlags.contains($0) })
            ? .ambiguousMutationOrNetwork(reasons: ["'find' contains deleting or file-writing predicate"]) : .safeReadOrTest
    }

    private func checkPathToken(_ rawToken: String, isExec: Bool, context: AnalysisContext, critical: inout [String]) {
        let candidate = Self.extractPathCandidate(from: rawToken)
        guard !candidate.isEmpty, !candidate.contains("://"), !candidate.hasPrefix("git@"),
              !Rules.allowedDevPseudoPaths.contains(candidate) else { return }
        if isExec && Rules.safeSystemExecPrefixes.contains(where: { candidate.hasPrefix($0) }) { return }

        let looksLikePath = candidate.hasPrefix("/") || candidate.hasPrefix("~") || candidate == ".." || candidate.hasPrefix("../")
            || candidate.contains("/") || ProtectedPathPolicy.protectedRelativeSubpaths.contains(candidate)
            || ProtectedPathPolicy.hostCredentialHomeSubpaths.contains(candidate)
        guard looksLikePath else { return }

        let resolved = Self.resolveLexicalPath(candidate, context: context)
        for cred in ProtectedPathPolicy.hostCredentialHomeSubpaths where SandboxTokens.isSubpath(resolved, withinRoot: "\(context.homeDirectoryPath)/\(cred)") {
            critical.append("Command accesses protected host credential path '\(cred)'"); return
        }
        if !SandboxTokens.isSubpath(resolved, withinRoot: context.workspaceRootPath) {
            critical.append("Path '\(candidate)' escapes workspace boundary"); return
        }
        for prot in ProtectedPathPolicy.protectedRelativeSubpaths where SandboxTokens.isSubpath(resolved, withinRoot: "\(context.workspaceRootPath)/\(prot)") {
            critical.append("Command targets protected workspace path '\(prot)'"); return
        }
    }

    private static func buildSegments(from tokens: [ShellToken]) -> [CommandSegment] {
        var segments: [CommandSegment] = [], current = CommandSegment(), idx = 0
        while idx < tokens.count {
            switch tokens[idx] {
            case let .word(w): current.words.append(w); idx += 1
            case let .subshell(s): current.subshells.append(s); idx += 1
            case let .redirection(kind, raw):
                if kind != .descriptorDuplicate, idx + 1 < tokens.count, case let .word(target) = tokens[idx + 1] {
                    current.redirections.append((kind, raw, target)); idx += 2
                } else {
                    current.redirections.append((kind, raw, nil)); idx += 1
                }
            case let .controlOperator(op):
                if op == .background { current.runsInBackground = true }
                segments.append(current)
                current = CommandSegment(precededByPipe: op == .pipe || op == .pipeStderr)
                idx += 1
            }
        }
        if !current.words.isEmpty || !current.redirections.isEmpty || !current.subshells.isEmpty || current.precededByPipe {
            segments.append(current)
        }
        return segments
    }

    private static func splitLeadingEnvAssignments(from words: [String]) -> ([String], [String]) {
        var idx = 0
        while idx < words.count && isShellAssignment(words[idx]) { idx += 1 }
        return (Array(words[..<idx]), Array(words[idx...]))
    }

    private static func isShellAssignment(_ word: String) -> Bool {
        guard let eq = word.firstIndex(of: "="), eq > word.startIndex, let first = word.first, first.isLetter || first == "_" else { return false }
        return word[..<eq].allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    private static func unwrapEnvArguments(_ args: [String]) -> [String] {
        var idx = 0
        while idx < args.count {
            let a = args[idx]
            if a == "--" { idx += 1; break }
            if a == "-u" || a == "--unset" || a == "-C" || a == "--chdir" { idx += 2; continue }
            if a.hasPrefix("-") || isShellAssignment(a) { idx += 1; continue }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    private static func unwrapXargsTarget(_ args: [String]) -> [String] {
        let valued: Set<String> = ["-I", "-J", "-L", "-n", "-P", "-s", "-E", "-d", "-a"]
        var idx = 0
        while idx < args.count {
            let a = args[idx]
            if a == "--" { idx += 1; break }
            if valued.contains(a) { idx += 2; continue }
            if a.hasPrefix("-") { idx += 1; continue }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    private static func extractShellDashCExpression(from args: [String]) -> String? {
        for idx in args.indices where args[idx] == "-c" || (args[idx].hasPrefix("-") && !args[idx].hasPrefix("--") && args[idx].dropFirst().contains("c")) {
            if idx + 1 < args.count { return args[idx + 1] }
        }
        return nil
    }

    private static func primaryBinaryName(in words: [String]) -> String? {
        splitLeadingEnvAssignments(from: words).1.first.map { ($0 as NSString).lastPathComponent }
    }

    private static func extractPathCandidate(from token: String) -> String {
        if (token.hasPrefix("-") || isShellAssignment(token)), let eq = token.firstIndex(of: "=") {
            return String(token[token.index(after: eq)...])
        }
        return token.hasPrefix("-") ? "" : token
    }

    private static func resolveLexicalPath(_ rawPath: String, context: AnalysisContext) -> String {
        let expanded: String
        if rawPath == "~" { expanded = context.homeDirectoryPath }
        else if rawPath.hasPrefix("~/") { expanded = "\(context.homeDirectoryPath)/\(rawPath.dropFirst(2))" }
        else if rawPath.hasPrefix("/") { expanded = rawPath }
        else { expanded = "\(context.workingDirectoryPath)/\(rawPath)" }
        return normalizeAliasPath(URL(fileURLWithPath: expanded).standardizedFileURL.path)
    }

    private static func normalizeAliasPath(_ path: String) -> String {
        if path == "/private/var" || path.hasPrefix("/private/var/") { return "/var" + path.dropFirst("/private/var".count) }
        if path == "/private/tmp" || path.hasPrefix("/private/tmp/") { return "/tmp" + path.dropFirst("/private/tmp".count) }
        return path
    }

    private func merge(_ result: ShellCommandRiskAssessment, critical: inout [String], ambiguous: inout [String]) {
        switch result {
        case .safeReadOrTest: break
        case let .ambiguousMutationOrNetwork(r): ambiguous.append(contentsOf: r)
        case let .criticalDestructive(r): critical.append(contentsOf: r)
        }
    }

    private func finalize(critical: [String], ambiguous: [String]) -> ShellCommandRiskAssessment {
        if !critical.isEmpty { return .criticalDestructive(reasons: Self.deduplicated(critical)) }
        if !ambiguous.isEmpty { return .ambiguousMutationOrNetwork(reasons: Self.deduplicated(ambiguous)) }
        return .safeReadOrTest
    }

    private static func deduplicated(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }
}
