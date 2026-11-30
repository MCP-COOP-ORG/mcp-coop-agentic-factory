// ABOUTME: EngineRuntime/Execution/Tools/SearchCodebaseToolExecutor.swift
// ROLE: Исполнитель инструмента search_codebase (режимы grep и glob) поверх безопасного обхода WorkspaceSafeFileWalker.
// BOUNDARIES: Nonisolated-структура; разрешено только чтение внутри WorkspaceAuthority без вызова внешних процессов оболочки и SwiftUI.
// CONTEXT: Регистрируется в AgentToolDispatcher для детерминированного поиска по исходникам и символам в границах рабочей области.

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель поиска по файлам и содержимому внутри `WorkspaceAuthority` (`search_codebase`).
package struct SearchCodebaseToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let noMatchesFound = "No matches found."
        static let pathNotFoundPrefix = "Search path not found in workspace: "
        static let matchSeparator = ":"
        static let matchTextSeparator = ": "
        static let dlpSourceName = "search_codebase"
        static let lineIndexOffset = 1
    }

    package let kind: AgentToolKind = .searchCodebase
    private let boundaryValidator: PathCanonicalizer
    private let dlpScrubber: any OutputDLPScrubbing?

    package init(
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        dlpScrubber: any OutputDLPScrubbing? = OutputDLPScrubber()
    ) {
        self.boundaryValidator = boundaryValidator
        self.dlpScrubber = dlpScrubber
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            try await executeDecodedSearch(callID: callID, args: args, context: context)
        }
    }

    private func executeDecodedSearch(
        callID: String,
        args: [String: Any],
        context: AgentToolExecutionContext
    ) async throws(AgentToolValidationError) -> AgentToolResult {
        let query = try AgentToolArgumentDecoder.requireString(AgentToolTokens.queryParam, in: args)
        let rawPath = AgentToolArgumentDecoder.optionalString(AgentToolTokens.pathParam, in: args)
            ?? AgentToolTokens.currentDirectoryDot
        let filePattern = AgentToolArgumentDecoder.optionalString(AgentToolTokens.filePatternParam, in: args)
        let mode = (AgentToolArgumentDecoder.optionalString(AgentToolTokens.modeParam, in: args)
            ?? AgentToolTokens.searchModeGrep).lowercased()

        let resolvedRoot = try AgentToolArgumentDecoder.resolveValidatedURL(
            rawPath: rawPath,
            intent: .read,
            context: context,
            boundaryValidator: boundaryValidator
        )

        guard FileManager.default.fileExists(atPath: resolvedRoot.canonicalURL.path) else {
            return errorResult(
                callID: callID,
                content: AgentToolArgumentDecoder.formatMissingPathError(
                    prefix: Tokens.pathNotFoundPrefix,
                    rawPath: rawPath,
                    in: context.workspaceAuthority.rootDirectoryURL
                )
            )
        }

        let workspaceRootPath = context.workspaceAuthority.rootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let candidateFiles = collectCandidateFiles(
            under: resolvedRoot.canonicalURL,
            workspaceRootPath: workspaceRootPath,
            filePattern: filePattern,
            authority: context.workspaceAuthority
        )
        let matches = Self.collectMatches(
            query: query,
            isGlobMode: mode == AgentToolTokens.searchModeGlob,
            candidateFiles: candidateFiles
        )
        if matches.isEmpty {
            return successResult(callID: callID, content: Tokens.noMatchesFound)
        }

        let joined = matches.joined(separator: AgentToolTokens.newlineString)
        let truncated = AgentToolArgumentDecoder.truncateOutputIfNeeded(joined)
        let scrubbedOutput = await scrubOutput(truncated, sessionID: context.sessionID)
        return successResult(callID: callID, content: scrubbedOutput)
    }

    private func scrubOutput(_ text: String, sessionID: UUID) async -> String {
        guard let dlpScrubber else { return text }
        return await dlpScrubber.scrubAndAudit(
            text,
            sessionSecrets: [],
            sessionID: sessionID,
            source: Tokens.dlpSourceName,
            tier: nil
        ).text
    }

    private static func collectMatches(
        query: String,
        isGlobMode: Bool,
        candidateFiles: [(url: URL, relativePath: String)]
    ) -> [String] {
        var matches: [String] = []
        for file in candidateFiles {
            if matches.count >= AgentToolTokens.maxSearchMatches {
                break
            }
            if isGlobMode {
                if file.relativePath.localizedCaseInsensitiveContains(query)
                    || file.url.lastPathComponent.localizedCaseInsensitiveContains(query) {
                    matches.append(file.relativePath)
                }
            } else {
                guard let content = try? String(contentsOf: file.url, encoding: .utf8) else { continue }
                let lines = content.components(separatedBy: .newlines)
                for (idx, line) in lines.enumerated() {
                    if matches.count >= AgentToolTokens.maxSearchMatches {
                        break
                    }
                    if line.localizedCaseInsensitiveContains(query) {
                        let preview = String(line.prefix(AgentToolTokens.maxSearchLinePreviewLength))
                        let lineNum = idx + Tokens.lineIndexOffset
                        matches.append(
                            "\(file.relativePath)\(Tokens.matchSeparator)\(lineNum)\(Tokens.matchTextSeparator)\(preview)"
                        )
                    }
                }
            }
        }
        return matches
    }

    private func collectCandidateFiles(
        under searchRootURL: URL,
        workspaceRootPath: String,
        filePattern: String?,
        authority: WorkspaceAuthority
    ) -> [(url: URL, relativePath: String)] {
        let relativeSubpath = AgentToolArgumentDecoder.makeRelativePath(
            from: workspaceRootPath,
            to: searchRootURL.path
        )
        let entries = WorkspaceSafeFileWalker.walkFiles(
            in: authority,
            subpath: relativeSubpath.isEmpty ? nil : relativeSubpath,
            filePattern: filePattern
        )
        return entries.map { ($0.url, $0.relativePath) }
    }
}
