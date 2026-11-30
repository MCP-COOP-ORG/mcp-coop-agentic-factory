// ABOUTME: EngineRuntime/Harness/AtMentions/AtMentionPassportBuilders.swift
// ROLE: Генераторы прогрессивных XML-паспортов контекста @-меншенов (файлы, AST-срезы, папки, граф контекста, Git, артефакты и сабагенты).
// BOUNDARIES: Чистый nonisolated-построитель; запрещены SwiftUI и прямая сетевая активность (только локальное чтение и SafeGitCommandRunner).
// CONTEXT: Обслуживает AtMentionContextResolver для компактного и канонического форматирования прикреплённого контекста в промпт хода.

package import Domain
package import Foundation
import CommonFoundation
import EngineContext
import EngineSandbox

/// Типизированные XML-атрибуты, аргументы `git` и шаблоны паспортов `@`-меншенов.
package enum AtMentionPassportTokens: Sendable {
    package static let numberedColonSeparator = ": "
    package static let newline = AgentToolTokens.newlineString
    package static let defaultStartLine = 1
    package static let emptyFileNotice = "[Empty file]"
    package static let swiftFileExtension = ".swift"
    package static let kindFile = "file"
    package static let kindSymbol = "symbol"
    package static let kindDirectory = "directory"
    package static let kindContextNode = "context_node"
    package static let kindGit = "git"
    package static let kindArtifact = "artifact"
    package static let attributeID = "id"
    package static let attributeName = "name"
    package static let directoryTrailingSlash = "/"
    package static let listBulletPrefix = "- "
    package static let commaRoleSeparator = ", "
    package static let gitCleanWorkingTreeNotice = "[Git working tree has no uncommitted changes.]"
    package static let gitDiffHeadArgs = ["diff", "HEAD"]
    package static let gitDiffStatHeadArgs = ["diff", "--stat", "HEAD"]
    package static let gitShowCommitPrefixArgs = ["show", "--stat", "--patch"]
}

/// Генераторы XML-блоков и паспортов прогрессивного раскрытия `@`-меншенов с сохранением детерминизма `SHA-256` кэша
/// чтения.
package enum AtMentionPassportBuilders: Sendable {
    /// Форматирует строки с 1-базированной нумерацией идентично `ReadFileToolExecutor` для совпадения `SHA-256` в
    /// Read-Cache.
    package static func formatNumberedLines(
        lines: [String],
        startLineIndex: Int = AtMentionPassportTokens.defaultStartLine,
        totalLinesInFile: Int? = nil
    ) -> String {
        let total = totalLinesInFile ?? (startLineIndex + lines.count - 1)
        let endLineIndex = startLineIndex + lines.count - 1
        var buffer = ["Showing lines \(startLineIndex)-\(endLineIndex) of \(total)"]

        for (offset, line) in lines.enumerated() {
            let lineNumber = startLineIndex + offset
            buffer.append("\(lineNumber)\(AtMentionPassportTokens.numberedColonSeparator)\(line)")
        }
        return buffer.joined(separator: AtMentionPassportTokens.newline)
    }

    /// Строит блок меншена файла: полное содержимое в пределах лимитов или структурный паспорт с AST-оглавлением.
    package static func buildFileMention(
        token: String,
        relativePath: String,
        fileURL: URL
    ) -> BuiltFileMention? {
        guard let data = try? Data(contentsOf: fileURL),
              let content = String(data: data, encoding: .utf8) else {
            return nil
        }

        let lines = content.components(separatedBy: .newlines)
        if data.count <= AtMentionTokens.maxFullFileBytes,
           lines.count <= AtMentionTokens.maxFullFileLines {
            return buildFullFileMention(token: token, relativePath: relativePath, content: content, lines: lines)
        }
        return buildStructuralFilePassport(
            token: token,
            relativePath: relativePath,
            content: content,
            lines: lines,
            byteCount: data.count
        )
    }

    package struct BuiltFileMention: Sendable {
        package let xml: String
        package let mode: AtMentionInjectionMode
        package let sha256Hex: String
        package let fullContent: String
        package let isTruncated: Bool
    }

    private static func buildFullFileMention(
        token: String,
        relativePath: String,
        content: String,
        lines: [String]
    ) -> BuiltFileMention {
        let formatted = content.isEmpty
            ? AtMentionPassportTokens.emptyFileNotice
            : AgentToolArgumentDecoder.truncateOutputIfNeeded(
                formatNumberedLines(
                    lines: lines,
                    startLineIndex: AtMentionPassportTokens.defaultStartLine,
                    totalLinesInFile: lines.count
                )
            )
        let outputSHA256Hex = SHA256Digest.hex(for: formatted)
        let shortSHA = String(outputSHA256Hex.prefix(AgentCacheTokens.shortHashPrefixLength))
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindFile)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionTokens.attributePath)="\(relativePath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.full.rawValue)" \(AtMentionTokens.attributeLines)="\(AtMentionPassportTokens.defaultStartLine)-\(lines.count)" \(AtMentionTokens.attributeSHA256)="\(shortSHA)">
        \(formatted)
        \(AtMentionTokens.mentionCloseTag)
        """
        return BuiltFileMention(
            xml: xml,
            mode: .full,
            sha256Hex: outputSHA256Hex,
            fullContent: formatted,
            isTruncated: false
        )
    }

    private static func buildStructuralFilePassport(
        token: String,
        relativePath: String,
        content: String,
        lines: [String],
        byteCount: Int
    ) -> BuiltFileMention {
        let rawSHA256Hex = SHA256Digest.hex(for: content)
        let previewCount = min(lines.count, AtMentionTokens.oversizedFilePreviewLines)
        let previewNumbered = formatNumberedLines(
            lines: Array(lines.prefix(previewCount)),
            startLineIndex: AtMentionPassportTokens.defaultStartLine,
            totalLinesInFile: lines.count
        )

        var outlineSection = ""
        if relativePath.hasSuffix(AtMentionPassportTokens.swiftFileExtension) {
            let symbols = SwiftASTSymbolScanner().scanSymbols(in: content, relativeFilePath: relativePath)
            if !symbols.isEmpty {
                let signatures = symbols.map { "\(AtMentionPassportTokens.listBulletPrefix)\($0.formattedSignature)" }
                outlineSection =
                    "\n[Swift AST Declarations Outline — \(symbols.count) symbols]:\n"
                        + signatures.joined(separator: AtMentionPassportTokens.newline)
            }
        }

        let passportBody = """
        [File Structural Passport — \(lines.count) lines, \(byteCount) bytes. File exceeds inline injection limit (\(AtMentionTokens.maxFullFileBytes) bytes / \(AtMentionTokens.maxFullFileLines) lines). Use read_file(path: "\(relativePath)", start_line: N, end_line: M) to inspect specific sections.]
        \(previewNumbered)\(outlineSection)
        """

        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindFile)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionTokens.attributePath)="\(relativePath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.structuralPassport.rawValue)" \(AtMentionTokens.attributeLines)="\(AtMentionPassportTokens.defaultStartLine)-\(previewCount)">
        \(passportBody)
        \(AtMentionTokens.mentionCloseTag)
        """
        return BuiltFileMention(
            xml: xml,
            mode: .structuralPassport,
            sha256Hex: rawSHA256Hex,
            fullContent: passportBody,
            isTruncated: true
        )
    }

    /// Строит точечный срез AST-символа с окрестностью строк `[line - 10 ... line + 45]`.
    package static func buildSymbolSliceMention(
        token: String,
        relativeFilePath: String,
        symbolName: String,
        line: Int,
        workspaceAuthority: WorkspaceAuthority
    ) -> (xml: String, mode: AtMentionInjectionMode)? {
        _ = symbolName
        let fileURL = workspaceAuthority.rootDirectoryURL.appendingPathComponent(relativeFilePath).standardizedFileURL
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }
        let allLines = content.components(separatedBy: .newlines)
        guard !allLines.isEmpty else {
            return nil
        }

        let targetLine = max(AtMentionPassportTokens.defaultStartLine, line)
        let startLine = max(
            AtMentionPassportTokens.defaultStartLine,
            targetLine - AtMentionTokens.symbolContextLeadingLines
        )
        let endLine = min(allLines.count, targetLine + AtMentionTokens.symbolContextTrailingLines)

        let slice = Array(allLines[(startLine - 1) ..< endLine])
        let formatted = formatNumberedLines(lines: slice, startLineIndex: startLine, totalLinesInFile: allLines.count)

        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindSymbol)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionTokens.attributePath)="\(relativeFilePath)" \(AtMentionTokens.attributeLines)="\(startLine)-\(endLine)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.symbolSlice.rawValue)">
        \(formatted)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .symbolSlice)
    }

    /// Строит компактный структурный паспорт директории рабочей области.
    package static func buildDirectoryPassport(
        token: String,
        relativePath: String,
        workspaceAuthority: WorkspaceAuthority
    ) -> (xml: String, mode: AtMentionInjectionMode) {
        let directoryURL = workspaceAuthority.rootDirectoryURL.appendingPathComponent(relativePath).standardizedFileURL
        let entries = WorkspaceSafeFileWalker.childEntries(
            in: directoryURL,
            workspaceAuthority: workspaceAuthority,
            maxEntries: AtMentionTokens.maxDirectoryPassportEntries
        )

        var linesBuffer = [
            "[Directory Structural Passport — \(entries.count) items. Use read_file(path, start_line, end_line) for specific sections.]"
        ]

        for entry in entries {
            let indicator = entry.isDirectory ? AtMentionPassportTokens.directoryTrailingSlash : ""
            let sizeInfo = entry.isDirectory ? "" : " (\(entry.byteCount) bytes)"
            linesBuffer
                .append(
                    "\(AtMentionPassportTokens.listBulletPrefix)\(entry.url.lastPathComponent)\(indicator)\(sizeInfo)"
                )
        }

        let body = linesBuffer.joined(separator: AtMentionPassportTokens.newline)
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindDirectory)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionTokens.attributePath)="\(relativePath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.structuralPassport.rawValue)">
        \(body)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .structuralPassport)
    }

    /// Строит инжекцию узла `.context/`, переиспользуя `QueryContextToolExecutor.formatSliceResponse` для 100%
    /// совпадения с Read-Cache.
    package static func buildContextNodeMention(
        token: String,
        node: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot
    ) -> (xml: String, mode: AtMentionInjectionMode, seedContent: String) {
        let sliceContent = QueryContextToolExecutor.formatSliceResponse(
            target: node,
            snapshot: snapshot,
            depth: ContextGraphTokens.defaultQueryDepth,
            includeAST: true
        )
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindContextNode)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionPassportTokens.attributeID)="\(node.id)" \(AtMentionTokens.attributePath)="\(node.relativeDisplayPath)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.full.rawValue)">
        \(sliceContent)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .full, seedContent: sliceContent)
    }

    /// Строит инжекцию Git-контекста (полный diff или усечённый паспорт со статистикой при превышении лимита).
    package static func buildGitContextMention(
        token: String,
        target: AtMentionTarget,
        workspaceAuthority: WorkspaceAuthority
    ) -> (xml: String, mode: AtMentionInjectionMode, isTruncated: Bool)? {
        let runner = SafeGitCommandRunner()
        let rootURL = workspaceAuthority.rootDirectoryURL

        guard runner.isGitRepository(at: rootURL) else {
            return nil
        }

        let subcommandArgs: [String]? = switch target {
        case .gitWorkingDiff:
            AtMentionPassportTokens.gitDiffHeadArgs
        case let .gitCommit(_, fullSHA, _):
            AtMentionPassportTokens.gitShowCommitPrefixArgs + [
                fullSHA.isEmpty ? token.replacingOccurrences(of: AtMentionTokens.gitCommitPrefix, with: "") : fullSHA
            ]
        default:
            nil
        }
        guard let subcommandArgs else {
            return nil
        }
        let output = runner.runGit(subcommandArguments: subcommandArgs, in: rootURL)

        guard output.isSuccess else {
            return nil
        }

        let diffText = output.stdoutUTF8
        if diffText.isEmpty {
            return formatGitXMLMention(
                token: token,
                body: AtMentionPassportTokens.gitCleanWorkingTreeNotice,
                mode: .gitDiff,
                isTruncated: false
            )
        }
        if diffText.utf8.count <= AtMentionTokens.maxFullGitDiffBytes {
            return formatGitXMLMention(token: token, body: diffText, mode: .gitDiff, isTruncated: false)
        }

        let statOutput = runner.runGit(
            subcommandArguments: AtMentionPassportTokens.gitDiffStatHeadArgs,
            in: rootURL
        ).stdoutUTF8
        let prefixSlice = String(diffText.prefix(AtMentionTokens.maxGitPassportHunkBytes))
        let body = """
        [Git Diff Passport — Diff exceeds inline injection limit (\(diffText.utf8.count) bytes). Showing diff --stat and key hunks.]
        \(statOutput)

        \(prefixSlice)
        """
        return formatGitXMLMention(token: token, body: body, mode: .gitPassport, isTruncated: true)
    }

    private static func formatGitXMLMention(
        token: String,
        body: String,
        mode: AtMentionInjectionMode,
        isTruncated: Bool
    ) -> (xml: String, mode: AtMentionInjectionMode, isTruncated: Bool) {
        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindGit)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionTokens.attributeInjection)="\(mode.rawValue)">
        \(body)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: mode, isTruncated: isTruncated)
    }

    /// Строит блок сессионного артефакта (метаданные для изображений или встроенный/усечённый текст).
    package static func buildArtifactMention(
        token: String,
        fileName: String,
        kind: AgentArtifactKind,
        filePath: String?
    ) -> (xml: String, mode: AtMentionInjectionMode)? {
        guard let filePath, FileManager.default.fileExists(atPath: filePath) else {
            return nil
        }

        let fileURL = URL(fileURLWithPath: filePath)
        if kind == .image {
            let byteCount = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let body = "[Image Artifact: \(fileName), size: \(byteCount) bytes. Visual preview available in Inspector -> Artifacts.]"
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindArtifact)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionPassportTokens.attributeName)="\(fileName)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactMetadata.rawValue)">
            \(body)
            \(AtMentionTokens.mentionCloseTag)
            """
            return (xml: xml, mode: .artifactMetadata)
        }

        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return nil
        }

        let renderedBody: String
        if content.utf8.count <= AtMentionTokens.maxArtifactInlineBytes {
            renderedBody = content
        } else {
            let truncated = String(content.prefix(AtMentionTokens.maxArtifactInlineBytes))
            renderedBody = "[Artifact content preview (\(content.utf8.count) bytes total)]:\n" + truncated
        }

        let xml = """
        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionPassportTokens.kindArtifact)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(token)" \(AtMentionPassportTokens.attributeName)="\(fileName)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactContent.rawValue)">
        \(renderedBody)
        \(AtMentionTokens.mentionCloseTag)
        """
        return (xml: xml, mode: .artifactContent)
    }

    /// Строит XML-директиву делегирования упомянутым сабагентам `<subagent_delegation_directive ...>`.
    package static func buildSubagentDirective(
        delegatedSubagents: [AtMentionTarget],
        isReadOnlyTurn: Bool
    ) -> String {
        var roleNames: [String] = []
        var hasMutatingRole = false

        for target in delegatedSubagents {
            if case let .subagent(actorTag, roleSlug, _, allowsWrite) = target {
                roleNames.append("\(AtMentionTokens.leadingAt)\(roleSlug) (\(actorTag.code))")
                if allowsWrite {
                    hasMutatingRole = true
                }
            }
        }

        guard !roleNames.isEmpty else {
            return ""
        }

        let readOnlyAttr = isReadOnlyTurn ? AtMentionTokens.readOnlyTrue : AtMentionTokens.readOnlyFalse
        var lines: [String] = [
            "<\(AtMentionTokens.subagentDirectiveTagName) \(AtMentionTokens.attributeReadOnly)=\"\(readOnlyAttr)\">",
            "The user explicitly mentioned subagent role(s): \(roleNames.joined(separator: AtMentionPassportTokens.commaRoleSeparator)).",
            "You MUST delegate the corresponding subtasks to these subagents via `delegate_subagent` (dispatching independent read-only tasks in parallel within the same step when appropriate)."
        ]

        if isReadOnlyTurn {
            lines.append(
                "CRITICAL: The current turn is running under Sticky Read-Only mode. Read-only research subagents (e.g. @explorer, @reviewer) are permitted, but mutating subagents (e.g. @implementer write actions) are gated. Direct file mutations will be blocked."
            )
        } else if hasMutatingRole {
            lines
                .append(
                    "Subagents with write permissions may perform modifications within their designated boundaries."
                )
        }

        lines.append(AtMentionTokens.subagentDirectiveCloseTag)
        return lines.joined(separator: AtMentionPassportTokens.newline)
    }
}
