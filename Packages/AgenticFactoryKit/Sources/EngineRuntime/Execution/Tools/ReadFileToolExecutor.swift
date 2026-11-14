// ABOUTME: EngineRuntime/Execution/Tools/ReadFileToolExecutor.swift
// ROLE: Исполнитель инструмента read_file с пагинацией строк, защитой границ и ETag-дедупликацией чтения.
// BOUNDARIES: Без UI/SwiftUI и запуска процессов; чтение ограничено разрешёнными путями WorkspaceAuthority и SKILL.md.
// CONTEXT: .context/entities/modules/mod-core-runtime.md, spec/phase-2-headless-engine-sdd.md (§4 Slice 2.6a).

import CommonFoundation
package import Domain
import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель чтения файлов рабочей области и активных навыков (`read_file`).
package struct ReadFileToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let fileNotFoundPrefix = "File not found or unreadable at path: "
        static let emptyFileNotice = "[Empty file]"
        static let rangeHeaderPrefix = "Showing lines "
        static let rangeHeaderInfix = "-"
        static let rangeHeaderTotalPrefix = " of "
        static let linePrefixSeparator = ": "
        static let firstLineIndex = 1
        static let fallbackStepIndex = 0
    }

    package let kind: AgentToolKind = .readFile
    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let readCacheStore: ToolOutputReadCacheStore?

    package init(
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        readCacheStore: ToolOutputReadCacheStore? = nil
    ) {
        self.boundaryValidator = boundaryValidator
        self.readCacheStore = readCacheStore
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID, argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            let rawPath = try AgentToolArgumentDecoder.requireString(AgentToolTokens.pathParam, in: args)
            let resolved = try AgentToolArgumentDecoder.resolveValidatedURL(
                rawPath: rawPath,
                intent: .read,
                context: context,
                boundaryValidator: boundaryValidator
            )

            guard let content = try? String(contentsOf: resolved.canonicalURL, encoding: .utf8) else {
                return errorResult(
                    callID: callID,
                    content: AgentToolArgumentDecoder.formatMissingPathError(
                        prefix: Tokens.fileNotFoundPrefix,
                        rawPath: rawPath,
                        in: context.workspaceAuthority.rootDirectoryURL
                    )
                )
            }

            let rawStart = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.startLineParam, in: args)
            let rawEnd = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.endLineParam, in: args)

            let formattedOutput: String
            if content.isEmpty {
                formattedOutput = Tokens.emptyFileNotice
            } else {
                let allLines = content.components(separatedBy: .newlines)
                let totalLines = allLines.count
                let requestedStart = max(Tokens.firstLineIndex, rawStart ?? Tokens.firstLineIndex)
                let clampedStart = min(requestedStart, totalLines)
                let defaultEnd = min(totalLines, clampedStart + AgentToolTokens.maxReadLines - Tokens.firstLineIndex)
                let requestedEnd = rawEnd ?? defaultEnd
                let clampedEnd = max(
                    clampedStart,
                    min(totalLines, min(requestedEnd, clampedStart + AgentToolTokens.maxReadLines - Tokens.firstLineIndex))
                )

                var formattedLines: [String] = [
                    "\(Tokens.rangeHeaderPrefix)\(clampedStart)\(Tokens.rangeHeaderInfix)\(clampedEnd)\(Tokens.rangeHeaderTotalPrefix)\(totalLines)"
                ]

                for lineNumber in clampedStart...clampedEnd {
                    let lineText = allLines[lineNumber - Tokens.firstLineIndex]
                    formattedLines.append("\(lineNumber)\(Tokens.linePrefixSeparator)\(lineText)")
                }

                let joined = formattedLines.joined(separator: AgentToolTokens.newlineString)
                formattedOutput = AgentToolArgumentDecoder.truncateOutputIfNeeded(joined)
            }

            if let readCacheStore {
                let targetPathKey = resolved.relativeWorkspacePath ?? resolved.canonicalURL.path
                let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(
                    path: targetPathKey,
                    startLine: rawStart,
                    endLine: rawEnd
                )
                let fileGuardDigest = SHA256Digest.hex(for: content)
                let deduplicated = readCacheStore.deduplicateIfUnchanged(
                    sessionID: context.sessionID,
                    actorTag: context.actorTag,
                    moduleKind: context.activeModuleKind ?? .thinking,
                    stepIndex: Tokens.fallbackStepIndex,
                    toolName: kind.rawValue,
                    targetKey: targetKey,
                    freshOutput: formattedOutput,
                    fileModificationGuardSHA256: fileGuardDigest
                )
                return successResult(callID: callID, content: deduplicated.output)
            }

            return successResult(callID: callID, content: formattedOutput)
        }
    }
}
