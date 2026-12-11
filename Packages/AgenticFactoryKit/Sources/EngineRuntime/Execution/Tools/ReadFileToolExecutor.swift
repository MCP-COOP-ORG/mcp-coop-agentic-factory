// ABOUTME: EngineRuntime/Execution/Tools/ReadFileToolExecutor.swift
// ROLE: Исполнитель инструмента read_file с пагинацией строк, защитой границ и ETag-дедупликацией чтения.
// BOUNDARIES: Nonisolated-структура; запрещены UI/SwiftUI и запуск процессов; чтение ограничено разрешёнными путями WorkspaceAuthority и SKILL.md.
// CONTEXT: Регистрируется в AgentToolDispatcher и интегрируется с ToolOutputReadCacheStore (Контур #4) для экономии входных токенов.

package import Domain
package import EngineSandbox
import CommonFoundation
import Foundation
import SystemHarness

/// Исполнитель чтения файлов рабочей области и активных навыков (`read_file`).
package struct ReadFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let fileNotFoundPrefix = "File not found or unreadable at path: "
        static let protectedPathBlockedPrefix = "Access denied: protected or secret path cannot be read via read_file: "
        static let steeringReadBlockedPrefix = "Access denied: path is frozen by active mission steering scope: "
        static let emptyFileNotice = "[Empty file]"
        static let rangeHeaderPrefix = "Showing lines "
        static let rangeHeaderInfix = "-"
        static let rangeHeaderTotalPrefix = " of "
        static let linePrefixSeparator = ": "
        static let dlpSourceName = "read_file"
        static let firstLineIndex = 1
        static let fallbackStepIndex = 0
    }

    package let kind: AgentToolKind = .readFile
    private let boundaryValidator: PathCanonicalizer
    private let readCacheStore: ToolOutputReadCacheStore?
    private let dlpScrubber: any OutputDLPScrubbing?

    package init(
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        readCacheStore: ToolOutputReadCacheStore? = nil,
        dlpScrubber: any OutputDLPScrubbing? = OutputDLPScrubber()
    ) {
        self.boundaryValidator = boundaryValidator
        self.readCacheStore = readCacheStore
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
            try await executeDecodedRead(callID: callID, args: args, context: context)
        }
    }

    private func executeDecodedRead(
        callID: String,
        args: [String: Any],
        context: AgentToolExecutionContext
    ) async throws(AgentToolValidationError) -> AgentToolResult {
        let resolved = try AgentToolArgumentDecoder.resolveValidatedPathParameter(
            in: args,
            intent: .read,
            context: context,
            boundaryValidator: boundaryValidator
        )

        if ProtectedPathPolicy.isSecretOrProtectedAttachment(
            url: resolved.canonicalURL,
            relativePath: resolved.relativeWorkspacePath
        ) {
            return errorResult(
                callID: callID,
                content: "\(Tokens.protectedPathBlockedPrefix)\(resolved.rawPath)"
            )
        }

        if let relativePath = resolved.relativeWorkspacePath,
           let steeringScope = context.steeringScope,
           !steeringScope.isReadAllowed(relativePath: relativePath, in: context.contextGraphSnapshot) {
            return errorResult(
                callID: callID,
                content: "\(Tokens.steeringReadBlockedPrefix)\(relativePath)"
            )
        }

        guard let content = try? String(contentsOf: resolved.canonicalURL, encoding: .utf8) else {
            return errorResult(
                callID: callID,
                content: AgentToolArgumentDecoder.formatMissingPathError(
                    prefix: Tokens.fileNotFoundPrefix,
                    rawPath: resolved.rawPath,
                    in: context.workspaceAuthority.rootDirectoryURL
                )
            )
        }

        let rawStart = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.startLineParam, in: args)
        let rawEnd = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.endLineParam, in: args)
        let formattedOutput = Self.formatReadOutput(content: content, rawStart: rawStart, rawEnd: rawEnd)
        let scrubbedOutput = await scrubOutput(formattedOutput, sessionID: context.sessionID)
        let targetPathKey = resolved.relativeWorkspacePath ?? resolved.canonicalURL.path
        let finalOutput = deduplicateReadOutput(
            scrubbedOutput: scrubbedOutput,
            rawContent: content,
            targetPathKey: targetPathKey,
            range: (rawStart, rawEnd),
            context: context
        )
        return successResult(callID: callID, content: finalOutput)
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

    private func deduplicateReadOutput(
        scrubbedOutput: String,
        rawContent: String,
        targetPathKey: String,
        range: (startLine: Int?, endLine: Int?),
        context: AgentToolExecutionContext
    ) -> String {
        guard let readCacheStore else { return scrubbedOutput }
        let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(
            path: targetPathKey,
            startLine: range.startLine,
            endLine: range.endLine
        )
        let fileGuardDigest = SHA256Digest.hex(for: rawContent)
        return readCacheStore.deduplicateIfUnchanged(
            branch: AgentBranchCacheKey(
                sessionID: context.sessionID,
                actorTag: context.actorTag,
                moduleKind: context.activeModuleKind ?? .thinking
            ),
            stepIndex: Tokens.fallbackStepIndex,
            toolName: kind.rawValue,
            targetKey: targetKey,
            freshOutput: scrubbedOutput,
            fileModificationGuardSHA256: fileGuardDigest
        ).output
    }

    private static func formatReadOutput(content: String, rawStart: Int?, rawEnd: Int?) -> String {
        guard !content.isEmpty else {
            return Tokens.emptyFileNotice
        }
        let allLines = content.components(separatedBy: .newlines)
        let totalLines = allLines.count
        let requestedStart = max(Tokens.firstLineIndex, rawStart ?? Tokens.firstLineIndex)
        let clampedStart = min(requestedStart, totalLines)
        let defaultEnd = min(totalLines, clampedStart + AgentToolTokens.maxReadLines - Tokens.firstLineIndex)
        let requestedEnd = rawEnd ?? defaultEnd
        let clampedEnd = max(
            clampedStart,
            min(
                totalLines,
                min(requestedEnd, clampedStart + AgentToolTokens.maxReadLines - Tokens.firstLineIndex)
            )
        )

        var formattedLines = [
            "\(Tokens.rangeHeaderPrefix)\(clampedStart)\(Tokens.rangeHeaderInfix)\(clampedEnd)\(Tokens.rangeHeaderTotalPrefix)\(totalLines)"
        ]
        for lineNumber in clampedStart ... clampedEnd {
            let lineText = allLines[lineNumber - Tokens.firstLineIndex]
            formattedLines.append("\(lineNumber)\(Tokens.linePrefixSeparator)\(lineText)")
        }
        let joined = formattedLines.joined(separator: AgentToolTokens.newlineString)
        return AgentToolArgumentDecoder.truncateOutputIfNeeded(joined)
    }
}
