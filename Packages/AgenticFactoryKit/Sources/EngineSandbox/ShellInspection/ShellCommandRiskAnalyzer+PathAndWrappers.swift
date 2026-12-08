// ABOUTME: EngineSandbox/ShellInspection/ShellCommandRiskAnalyzer+PathAndWrappers.swift
// ROLE: Лексическая проверка границ путей, разворачивание обёрток env/xargs/shell и канонизация алиасов macOS.
// BOUNDARIES: Запрещены запуск внешних процессов, файловые I/O мутации и обращение к LLM-классификатору Decide.
// CONTEXT: Выделенное расширение ShellCommandRiskAnalyzer в модуле EngineSandbox для соблюдения лимита размера файлов.

import Domain
import Foundation

extension ShellCommandRiskAnalyzer {
    // MARK: - Лексическая проверка границ путей и секретов

    func checkPathToken(_ rawToken: String, isExec: Bool, context: AnalysisContext, critical: inout [String]) {
        let candidate = Self.extractPathCandidate(from: rawToken)
        guard !candidate.isEmpty,
              !candidate.contains(LexLiterals.schemeDelimiter),
              !candidate.hasPrefix(LexLiterals.sshGitPrefix),
              !Rules.allowedDevPseudoPaths.contains(candidate) else { return }
        if isExec, Rules.safeSystemExecPrefixes.contains(where: { candidate.hasPrefix($0) }) {
            return
        }

        let looksLikePath = Self.looksLikeInspectablePath(candidate)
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
        let relative = PathCanonicalizer.relativePath(fromRootPath: context.workspaceRootPath, toTargetPath: resolved)
        if ProtectedPathPolicy.isWriteProtected(relativePath: relative) {
            critical.append("Command targets protected workspace path '\(relative)'")
        }
    }

    private static func looksLikeInspectablePath(_ candidate: String) -> Bool {
        let prefixTokens = [
            SandboxTokens.pathSeparator,
            LexLiterals.tilde,
            LexLiterals.dollarHome,
            LexLiterals.bracedHome,
            LexLiterals.dollarPwd,
            LexLiterals.bracedPwd,
            LexLiterals.parentDotDotSlash
        ]
        if prefixTokens.contains(where: { candidate.hasPrefix($0) }) {
            return true
        }
        return candidate == LexLiterals.parentDotDot
            || candidate.contains(SandboxTokens.pathSeparator)
            || ProtectedPathPolicy.isWriteProtected(relativePath: candidate)
            || ProtectedPathPolicy.hostCredentialHomeSubpaths.contains(candidate)
    }

    // MARK: - Разворачивание обёрток env, xargs и shell -c

    func evaluateEnvWrapper(
        args: [String],
        context: AnalysisContext,
        depth: Int
    ) -> ShellCommandRiskAssessment {
        var idx = 0
        var hasEnvMutation = false
        var criticalReasons: [String] = []
        while idx < args.count {
            let arg = args[idx]
            if arg == "--" {
                idx += 1
                break
            }
            if Rules.envMutationFlagsWithArgument.contains(arg) {
                hasEnvMutation = true
                if idx + 1 < args.count {
                    checkPathToken(args[idx + 1], isExec: false, context: context, critical: &criticalReasons)
                }
                idx += 2
                continue
            }
            if arg.hasPrefix("-") {
                hasEnvMutation = true
                idx += 1
                continue
            }
            if Self.isShellAssignment(arg) {
                hasEnvMutation = true
                inspectEnvAssignment(arg, context: context, criticalReasons: &criticalReasons)
                idx += 1
                continue
            }
            break
        }
        let unwrapped = idx < args.count ? Array(args[idx...]) : []
        let inner: ShellCommandRiskAssessment = unwrapped.isEmpty
            ? .safeReadOrTest
            : evaluateCommandWords(unwrapped, context: context, depth: depth + 1)
        return Self.finalizeEnvAssessment(
            inner: inner,
            hasEnvMutation: hasEnvMutation,
            criticalReasons: criticalReasons
        )
    }

    private func inspectEnvAssignment(
        _ assignment: String,
        context: AnalysisContext,
        criticalReasons: inout [String]
    ) {
        let upper = assignment.uppercased()
        if Rules.dangerousEnvPrefixes.contains(where: { upper.hasPrefix($0) }) {
            criticalReasons.append("Dangerous environment override '\(assignment)' alters execution lookup")
        }
        checkPathToken(assignment, isExec: false, context: context, critical: &criticalReasons)
    }

    private static func finalizeEnvAssessment(
        inner: ShellCommandRiskAssessment,
        hasEnvMutation: Bool,
        criticalReasons: [String]
    ) -> ShellCommandRiskAssessment {
        if case let .criticalDestructive(innerCritical) = inner {
            return .criticalDestructive(reasons: criticalReasons + innerCritical)
        }
        if !criticalReasons.isEmpty {
            return .criticalDestructive(reasons: criticalReasons)
        }
        guard hasEnvMutation else {
            return inner
        }
        if case let .ambiguousMutationOrNetwork(reasons) = inner {
            return .ambiguousMutationOrNetwork(reasons: reasons + ["'env' modifies environment or working directory"])
        }
        return .ambiguousMutationOrNetwork(reasons: ["'env' modifies environment or working directory"])
    }

    static func unwrapXargsTarget(_ args: [String]) -> [String] {
        var idx = 0
        while idx < args.count {
            let arg = args[idx]
            if arg == "--" {
                idx += 1
                break
            }
            if Rules.xargsValuedFlags.contains(arg) {
                idx += 2
                continue
            }
            if arg.hasPrefix("-") {
                idx += 1
                continue
            }
            break
        }
        return idx < args.count ? Array(args[idx...]) : []
    }

    static func extractShellDashCExpression(from args: [String]) -> String? {
        for idx in args.indices where args[idx] == "-c"
            || (args[idx].hasPrefix("-") && !args[idx].hasPrefix("--") && args[idx].dropFirst().contains("c")) {
            if idx + 1 < args.count {
                return args[idx + 1]
            }
        }
        return nil
    }

    static func extractPathCandidate(from token: String) -> String {
        if token.hasPrefix("-") || isShellAssignment(token), let eq = token.firstIndex(of: "=") {
            return String(token[token.index(after: eq)...])
        }
        return token.hasPrefix("-") ? "" : token
    }

    // MARK: - Канонизация путей macOS

    static func resolveLexicalPath(_ rawPath: String, context: AnalysisContext) -> String {
        let prefixMappings: [(token: String, basePath: String)] = [
            (LexLiterals.tilde, context.homeDirectoryPath),
            (LexLiterals.dollarHome, context.homeDirectoryPath),
            (LexLiterals.bracedHome, context.homeDirectoryPath),
            (LexLiterals.dollarPwd, context.workingDirectoryPath),
            (LexLiterals.bracedPwd, context.workingDirectoryPath)
        ]

        var expanded: String?
        for mapping in prefixMappings {
            if rawPath == mapping.token {
                expanded = mapping.basePath
                break
            }
            if rawPath.hasPrefix("\(mapping.token)/") {
                expanded = "\(mapping.basePath)\(rawPath.dropFirst(mapping.token.count))"
                break
            }
        }

        let resolvedRaw = expanded ?? (rawPath.hasPrefix(SandboxTokens.pathSeparator)
            ? rawPath
            : "\(context.workingDirectoryPath)/\(rawPath)")
        return normalizeAliasPath(URL(fileURLWithPath: resolvedRaw).standardizedFileURL.path)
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
