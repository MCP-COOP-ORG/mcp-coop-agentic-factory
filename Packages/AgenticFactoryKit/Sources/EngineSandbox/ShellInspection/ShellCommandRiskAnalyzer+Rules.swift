// ABOUTME: EngineSandbox/ShellInspection/ShellCommandRiskAnalyzer+Rules.swift
// ROLE: Предметные правила инспекции утилит (env/xargs/zsh/rm/chmod/git/find) и лексический контроль границ путей и секретов хоста.
// BOUNDARIES: Запрещены запуск внешних процессов, файловые I/O мутации и обращение к LLM-классификатору [DEC].
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

import Domain
import Foundation

extension ShellCommandRiskAnalyzer {
    // MARK: - Диспетчеризация бинарников, обёрток и вложенных интерпретаторов

    func evaluateCommandWords(_ words: [String], context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        let executable = (words[0] as NSString).lastPathComponent
        let args = Array(words.dropFirst())
        if Rules.criticalSystemBinaries.contains(executable) {
            return .criticalDestructive(reasons: ["Privileged or destructive system utility '\(executable)'"])
        }

        if let wrapperResult = evaluateWrapperOrShellCommand(
            executable: executable,
            args: args,
            context: context,
            depth: depth
        ) {
            return wrapperResult
        }

        switch executable {
        case "rm":
            return evaluateRm(args: args, context: context)
        case "chmod":
            return evaluateChmod(args: args)
        case "git":
            return evaluateGit(args: args)
        case "find":
            return evaluateFind(args: args, context: context, depth: depth)
        case "swift":
            return (args.count == 1 && (args[0] == "--version" || args[0] == "-version"))
                ? .safeReadOrTest
                : .ambiguousMutationOrNetwork(reasons: ["Swift toolchain command may build artifacts or run code"])
        case "xcodebuild":
            return (args.count == 1 && (args[0] == "-version" || args[0] == "--version"))
                ? .safeReadOrTest
                : .ambiguousMutationOrNetwork(reasons: ["'xcodebuild' compiles targets or mutates DerivedData"])
        case _ where Rules.safeReadOnlyBinaries.contains(executable):
            return .safeReadOrTest
        default:
            return .ambiguousMutationOrNetwork(reasons: ["Command '\(executable)' may mutate workspace or use network"])
        }
    }

    private func evaluateWrapperOrShellCommand(
        executable: String,
        args: [String],
        context: AnalysisContext,
        depth: Int
    ) -> ShellCommandRiskAssessment? {
        switch executable {
        case "env":
            let unwrapped = Self.unwrapEnvArguments(args)
            return unwrapped.isEmpty ? .safeReadOrTest : evaluateCommandWords(
                unwrapped,
                context: context,
                depth: depth + 1
            )
        case "command":
            if let first = args.first, first == "-v" || first == "-V" {
                return .safeReadOrTest
            }
            let unwrapped = Array(args.drop { $0 == "-p" || $0 == "--" })
            return unwrapped.isEmpty ? .safeReadOrTest : evaluateCommandWords(
                unwrapped,
                context: context,
                depth: depth + 1
            )
        case "nohup":
            if !args.isEmpty, case let .criticalDestructive(reasons) = evaluateCommandWords(
                args,
                context: context,
                depth: depth + 1
            ) {
                return .criticalDestructive(reasons: reasons)
            }
            return .ambiguousMutationOrNetwork(reasons: ["'nohup' detaches background process and writes output"])
        case "xargs":
            let unwrapped = Self.unwrapXargsTarget(args)
            if !unwrapped.isEmpty, case let .criticalDestructive(reasons) = evaluateCommandWords(
                unwrapped,
                context: context,
                depth: depth + 1
            ) {
                return .criticalDestructive(reasons: reasons)
            }
            return .ambiguousMutationOrNetwork(reasons: ["'xargs' dynamic argument execution"])
        case "eval":
            if case let .criticalDestructive(reasons) = evaluateExpression(
                args.joined(separator: " "),
                context: context,
                depth: depth + 1
            ) {
                return .criticalDestructive(reasons: reasons)
            }
            return .ambiguousMutationOrNetwork(reasons: ["Dynamic 'eval' shell evaluation"])
        case _ where Rules.shellInterpreters.contains(executable):
            if let scriptExpr = Self.extractShellDashCExpression(from: args) {
                return evaluateExpression(scriptExpr, context: context, depth: depth + 1)
            }
            return .ambiguousMutationOrNetwork(reasons: ["Shell interpreter '\(executable)' script execution"])
        default:
            return nil
        }
    }

    // MARK: - Специализированные правила rm, chmod, git и find

    private func evaluateRm(args: [String], context: AnalysisContext) -> ShellCommandRiskAssessment {
        let (hasRecursive, hasForce, targets) = Self.parseRmFlagsAndTargets(args)
        if hasRecursive {
            for target in targets {
                if let failure = Self.validateRecursiveRmTarget(target, context: context) {
                    return failure
                }
            }
            if hasForce, targets.isEmpty {
                return .criticalDestructive(reasons: ["Forced recursive 'rm' without bounded target"])
            }
        }
        return .ambiguousMutationOrNetwork(reasons: ["File deletion via 'rm'"])
    }

    private static func parseRmFlagsAndTargets(_ args: [String])
        -> (hasRecursive: Bool, hasForce: Bool, targets: [String]) {
        var hasRecursive = false, hasForce = false, parsingFlags = true
        var targets: [String] = []
        for arg in args {
            if parsingFlags, arg == SandboxTokens.gitPathspecSeparator {
                parsingFlags = false
                continue
            }
            if parsingFlags, arg.hasPrefix("-"), arg.count > 1, !arg.hasPrefix("--") {
                if arg.dropFirst().contains(where: { $0 == "r" || $0 == "R" }) {
                    hasRecursive = true
                }
                if arg.dropFirst().contains("f") {
                    hasForce = true
                }
                continue
            }
            if parsingFlags, arg == "--recursive" {
                hasRecursive = true
                continue
            }
            if parsingFlags, arg == SandboxTokens.gitWorktreeFlagForce {
                hasForce = true
                continue
            }
            targets.append(arg)
        }
        return (hasRecursive, hasForce, targets)
    }

    private static func validateRecursiveRmTarget(
        _ target: String,
        context: AnalysisContext
    ) -> ShellCommandRiskAssessment? {
        let trimmed = target.count > 1 && target.hasSuffix(SandboxTokens.pathSeparator)
            ? String(target.dropLast())
            : target
        if Rules.dangerousRootTargets.contains(target)
            || Rules.dangerousRootTargets.contains(trimmed)
            || target.hasPrefix("$")
            || target.contains("*") {
            return .criticalDestructive(
                reasons: ["Recursive 'rm' targets root, workspace root, or wildcard '\(target)'"]
            )
        }
        let resolved = resolveLexicalPath(trimmed, context: context)
        if resolved == context.workspaceRootPath || !SandboxTokens.isSubpath(
            resolved,
            withinRoot: context.workspaceRootPath
        ) {
            return .criticalDestructive(
                reasons: ["Recursive 'rm' targets workspace root or external path '\(target)'"]
            )
        }
        return nil
    }

    private func evaluateChmod(args: [String]) -> ShellCommandRiskAssessment {
        let recursive = args.contains("-R") || args.contains("--recursive")
        let worldWritable = args.contains("777") || args.contains("666") || args.contains("a+rwx")
        if recursive, worldWritable {
            return .criticalDestructive(reasons: ["Recursive world-writable permission change 'chmod -R 777'"])
        }
        return .ambiguousMutationOrNetwork(reasons: ["Permission modification via 'chmod'"])
    }

    private func evaluateGit(args: [String]) -> ShellCommandRiskAssessment {
        var idx = 0, hasConfigOverride = false
        while idx < args.count {
            let token = args[idx]
            if token == "--no-pager" || token == SandboxTokens.gitFlagNoOptionalLocks {
                idx += 1
            } else if token == SandboxTokens.gitFlagRepositoryPath || token == SandboxTokens.gitFlagConfigOverride {
                if token == SandboxTokens.gitFlagConfigOverride {
                    hasConfigOverride = true
                }
                idx += 2
            } else if token == "--version" || token == "-v" {
                return .safeReadOrTest
            } else if token.hasPrefix("-") {
                idx += 1
            } else {
                break
            }
        }
        guard idx < args.count else { return .safeReadOrTest }
        return evaluateGitSubcommand(
            sub: args[idx],
            subArgs: Array(args[(idx + 1)...]),
            hasConfigOverride: hasConfigOverride
        )
    }

    private func evaluateGitSubcommand(
        sub: String,
        subArgs: [String],
        hasConfigOverride: Bool
    ) -> ShellCommandRiskAssessment {
        if let destructive = Self.destructiveGitAssessment(sub: sub, subArgs: subArgs) {
            return destructive
        }
        if Rules.gitSafeSubcommands.contains(sub) {
            if hasConfigOverride || subArgs.contains(where: { $0 == "--output" || $0.hasPrefix("--output=") }) {
                return .ambiguousMutationOrNetwork(reasons: ["'git \(sub)' with config override or file output"])
            }
            return .safeReadOrTest
        }
        if sub == "branch" {
            let mutates = hasConfigOverride
                || subArgs.contains(where: { Rules.gitBranchMutatingFlags.contains($0) })
                || subArgs.contains(where: { !$0.hasPrefix("-") })
            return mutates
                ? .ambiguousMutationOrNetwork(reasons: ["'git branch' creates, modifies, or deletes branch references"])
                : .safeReadOrTest
        }
        return .ambiguousMutationOrNetwork(
            reasons: ["Git subcommand 'git \(sub)' mutates repository or accesses remote"]
        )
    }

    private static func destructiveGitAssessment(sub: String, subArgs: [String]) -> ShellCommandRiskAssessment? {
        if sub == "reset", subArgs.contains("--hard") {
            return .criticalDestructive(reasons: ["Destructive 'git reset --hard' discards uncommitted work"])
        }
        if sub == "clean",
           subArgs
               .contains(where: { $0 == "--force" || ($0.hasPrefix("-") && !$0.hasPrefix("--") && $0.contains("f")) }) {
            return .criticalDestructive(reasons: ["Destructive 'git clean -f' permanently removes untracked files"])
        }
        if sub == SandboxTokens.gitSubcommandPush, subArgs.contains(where: {
            $0 == "--force" || $0 == "-f" || $0.hasPrefix("--force-with-lease") || ($0.hasPrefix("+") && $0.count > 1)
        }) {
            return .criticalDestructive(reasons: ["Destructive 'git push --force' rewrites remote history"])
        }
        if sub == SandboxTokens.gitSubcommandCheckout, subArgs == ["--", "."] || subArgs == ["."] {
            return .criticalDestructive(reasons: ["Destructive 'git checkout -- .' discards all working tree changes"])
        }
        return nil
    }

    private func evaluateFind(args: [String], context: AnalysisContext, depth: Int) -> ShellCommandRiskAssessment {
        if let execIdx = args
            .firstIndex(where: { $0 == "-exec" || $0 == "-execdir" || $0 == "-ok" || $0 == "-okdir" }) {
            let tail = Array(args[(execIdx + 1)...].prefix { $0 != ";" && $0 != "+" })
            if !tail.isEmpty, case let .criticalDestructive(reasons) = evaluateCommandWords(
                tail,
                context: context,
                depth: depth + 1
            ) {
                return .criticalDestructive(reasons: reasons)
            }
            return .ambiguousMutationOrNetwork(reasons: ["'find' executes external command per match"])
        }
        return args.contains(where: { Rules.findForbiddenFlags.contains($0) })
            ? .ambiguousMutationOrNetwork(reasons: ["'find' contains deleting or file-writing predicate"])
            : .safeReadOrTest
    }

    // MARK: - Лексическая проверка границ путей, учётных данных и разворачивание флагов

    func checkPathToken(_ rawToken: String, isExec: Bool, context: AnalysisContext, critical: inout [String]) {
        let candidate = Self.extractPathCandidate(from: rawToken)
        guard !candidate.isEmpty,
              !candidate.contains(LexLiterals.schemeDelimiter),
              !candidate.hasPrefix(LexLiterals.sshGitPrefix),
              !Rules.allowedDevPseudoPaths.contains(candidate) else { return }
        if isExec, Rules.safeSystemExecPrefixes.contains(where: { candidate.hasPrefix($0) }) {
            return
        }

        let looksLikePath = candidate.hasPrefix(SandboxTokens.pathSeparator)
            || candidate.hasPrefix(LexLiterals.tilde)
            || candidate == LexLiterals.parentDotDot
            || candidate.hasPrefix(LexLiterals.parentDotDotSlash)
            || candidate.contains(SandboxTokens.pathSeparator)
            || ProtectedPathPolicy.protectedRelativeSubpaths.contains(candidate)
            || ProtectedPathPolicy.hostCredentialHomeSubpaths.contains(candidate)
        guard looksLikePath else { return }

        let resolved = Self.resolveLexicalPath(candidate, context: context)
        for cred in ProtectedPathPolicy.hostCredentialHomeSubpaths
            where SandboxTokens.isSubpath(resolved, withinRoot: "\(context.homeDirectoryPath)/\(cred)") {
            critical.append("Command accesses protected host credential path '\(cred)'")
            return
        }
        if !SandboxTokens.isSubpath(resolved, withinRoot: context.workspaceRootPath) {
            critical.append("Path '\(candidate)' escapes workspace boundary")
            return
        }
        for prot in ProtectedPathPolicy.protectedRelativeSubpaths
            where SandboxTokens.isSubpath(resolved, withinRoot: "\(context.workspaceRootPath)/\(prot)") {
            critical.append("Command targets protected workspace path '\(prot)'")
            return
        }
    }

    private static func unwrapEnvArguments(_ args: [String]) -> [String] {
        var idx = 0
        while idx < args.count {
            let arg = args[idx]
            if arg == "--" {
                idx += 1; break
            }
            if arg == "-u" || arg == "--unset" || arg == "-C" || arg == "--chdir" {
                idx += 2; continue
            }
            if arg.hasPrefix("-") || isShellAssignment(arg) {
                idx += 1; continue
            }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    private static func unwrapXargsTarget(_ args: [String]) -> [String] {
        var idx = 0
        while idx < args.count {
            let arg = args[idx]
            if arg == "--" {
                idx += 1; break
            }
            if Rules.xargsValuedFlags.contains(arg) {
                idx += 2; continue
            }
            if arg.hasPrefix("-") {
                idx += 1; continue
            }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    private static func extractShellDashCExpression(from args: [String]) -> String? {
        for idx in args.indices where args[idx] == "-c"
            || (args[idx].hasPrefix("-") && !args[idx].hasPrefix("--") && args[idx].dropFirst().contains("c")) {
            if idx + 1 < args.count {
                return args[idx + 1]
            }
        }
        return nil
    }

    private static func extractPathCandidate(from token: String) -> String {
        if token.hasPrefix("-") || isShellAssignment(token), let eq = token.firstIndex(of: "=") {
            return String(token[token.index(after: eq)...])
        }
        return token.hasPrefix("-") ? "" : token
    }

    static func resolveLexicalPath(_ rawPath: String, context: AnalysisContext) -> String {
        let expanded: String = if rawPath == LexLiterals.tilde {
            context.homeDirectoryPath
        } else if rawPath.hasPrefix(LexLiterals.tildeSlash) {
            "\(context.homeDirectoryPath)/\(rawPath.dropFirst(2))"
        } else if rawPath.hasPrefix(SandboxTokens.pathSeparator) {
            rawPath
        } else {
            "\(context.workingDirectoryPath)/\(rawPath)"
        }
        return normalizeAliasPath(URL(fileURLWithPath: expanded).standardizedFileURL.path)
    }

    static func normalizeAliasPath(_ path: String) -> String {
        if path == LexLiterals.privateVarPrefix || path.hasPrefix(LexLiterals.privateVarSlashPrefix) {
            return LexLiterals.varPrefix + path.dropFirst(LexLiterals.privateVarPrefix.count)
        }
        if path == LexLiterals.privateTmpPrefix || path.hasPrefix(LexLiterals.privateTmpSlashPrefix) {
            return LexLiterals.tmpPrefix + path.dropFirst(LexLiterals.privateTmpPrefix.count)
        }
        return path
    }
}
