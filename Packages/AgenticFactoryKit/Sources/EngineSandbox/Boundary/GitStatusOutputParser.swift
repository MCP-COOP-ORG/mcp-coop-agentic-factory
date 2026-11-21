// ABOUTME: EngineSandbox/Boundary/GitStatusOutputParser.swift
// ROLE: Чистый детерминированный парсер вывода git status --porcelain=v1 -z, git diff --numstat -z и лога незапушенных коммитов.
// BOUNDARIES: Запрещены файловый I/O, запуск подпроцессов /usr/bin/git и зависимости от UI-фреймворков.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation

/// Синтаксические константы разбора машинного вывода команд Git.
enum GitStatusParserTokens: Sendable {
    static let dsStoreFileName = ".DS_Store"
    static let tabSeparatorCharacter: Character = "\t"
    static let newlineCharacter: Character = "\n"
    static let renameNewPathOffset = 2
    static let renameTokenStride = 3
    static let commitSubjectFieldIndex = 3
}

/// Разобранная запись одного файла из вывода `git status --porcelain=v1 -z`.
package struct GitPorcelainStatusEntry: Sendable, Equatable {
    // periphery:ignore
    package let statusCode: String
    package let relativePath: String
    package let kind: AgentChangeKind

    package init(statusCode: String, relativePath: String, kind: AgentChangeKind) {
        self.statusCode = statusCode
        self.relativePath = relativePath
        self.kind = kind
    }
}

/// Чистый парсер машинно-читаемого вывода `git status`, `git diff --numstat` и `git log`.
package enum GitStatusOutputParser: Sendable {
    /// Разбивает NUL-терминированный UTF-8 поток (`-z`) на массив строковых токенов.
    package static func splitNullTerminatedUTF8(_ data: Data) -> [String] {
        guard !data.isEmpty else {
            return []
        }
        return data
            .split(separator: SandboxTokens.nulByte, omittingEmptySubsequences: false)
            .map { String(decoding: $0, as: UTF8.self) }
    }

    /// Парсит NUL-терминированный вывод `git status --porcelain=v1 -z -uall`, пропуская исходные пути при `R`/`C`, `!!`
    /// и служебные записи.
    package static func parsePorcelainV1Status(_ data: Data) -> [GitPorcelainStatusEntry] {
        let rawTokens = splitNullTerminatedUTF8(data)
        var entries: [GitPorcelainStatusEntry] = []
        var index = 0

        while index < rawTokens.count {
            let entry = rawTokens[index]
            guard entry.count >= SandboxTokens.gitPorcelainEntryMinLength else {
                index += 1
                continue
            }

            let statusIndexEnd = entry.index(entry.startIndex, offsetBy: SandboxTokens.gitPorcelainPathOffset - 1)
            let pathStartIndex = entry.index(entry.startIndex, offsetBy: SandboxTokens.gitPorcelainPathOffset)
            let xy = String(entry[..<statusIndexEnd])
            let rawRelativePath = String(entry[pathStartIndex...])

            if xy.first == SandboxTokens.gitStatusRenamedChar || xy.first == SandboxTokens.gitStatusCopiedChar {
                index += 2
            } else {
                index += 1
            }

            guard xy != SandboxTokens.gitStatusIgnoredCode,
                  !rawRelativePath.isEmpty,
                  !shouldSkipInternalEntry(relativePath: rawRelativePath) else {
                continue
            }

            entries.append(
                GitPorcelainStatusEntry(
                    statusCode: xy,
                    relativePath: rawRelativePath,
                    kind: resolveChangeKind(fromStatusCode: xy)
                )
            )
        }

        return entries
    }

    /// Парсит NUL-терминированный вывод `git diff --numstat -z` с поддержкой rename-троек и бинарных маркеров `-`.
    package static func parseNumstatNullTerminated(_ data: Data) -> [String: (added: Int, deleted: Int)] {
        let tokens = splitNullTerminatedUTF8(data)
        var result: [String: (added: Int, deleted: Int)] = [:]
        var index = 0

        while index < tokens.count {
            let token = tokens[index]
            guard !token.isEmpty else {
                index += 1
                continue
            }

            let columns = token.split(
                separator: GitStatusParserTokens.tabSeparatorCharacter,
                maxSplits: SandboxTokens.gitNumstatColumnsCount - 1,
                omittingEmptySubsequences: false
            )
            guard columns.count == SandboxTokens.gitNumstatColumnsCount else {
                index += 1
                continue
            }

            let inlinePath = String(columns[2])
            let counts = parseNumstatLineCounts(addedText: columns[0], deletedText: columns[1])

            let resolvedPath: String
            if inlinePath.isEmpty {
                guard index + GitStatusParserTokens.renameNewPathOffset < tokens.count else {
                    break
                }
                resolvedPath = tokens[index + GitStatusParserTokens.renameNewPathOffset]
                index += GitStatusParserTokens.renameTokenStride
            } else {
                resolvedPath = inlinePath
                index += 1
            }

            guard !resolvedPath.isEmpty else {
                continue
            }
            let existing = result[resolvedPath] ?? (added: 0, deleted: 0)
            result[resolvedPath] = (
                added: existing.added + counts.added,
                deleted: existing.deleted + counts.deleted
            )
        }

        return result
    }

    /// Суммирует статистику добавленных и удалённых строк из двух словарей `numstat` (например, unstaged + staged).
    package static func mergeNumstatMap(
        _ target: inout [String: (added: Int, deleted: Int)],
        with source: [String: (added: Int, deleted: Int)]
    ) {
        for (path, stats) in source {
            let existing = target[path] ?? (added: 0, deleted: 0)
            target[path] = (added: existing.added + stats.added, deleted: existing.deleted + stats.deleted)
        }
    }

    /// Парсит форматированный лог локальных незапушенных коммитов (`\x1e` между записями, `\x1f` между полями шапки +
    /// `--numstat`).
    package static func parseUnpushedCommitsLog(_ rawLog: String) -> [AgentUnpushedCommitItem] {
        let records = rawLog.split(
            separator: SandboxTokens.gitLogRecordSeparator,
            omittingEmptySubsequences: true
        )
        return records.compactMap(parseUnpushedCommitRecord)
    }

    private static func parseUnpushedCommitRecord(_ record: Substring) -> AgentUnpushedCommitItem? {
        let lines = record.split(
            separator: GitStatusParserTokens.newlineCharacter,
            omittingEmptySubsequences: true
        )
        guard let headerLine = lines.first else {
            return nil
        }

        let headerFields = headerLine.split(
            separator: SandboxTokens.gitLogFieldSeparator,
            maxSplits: SandboxTokens.gitLogHeaderFieldsCount - 1,
            omittingEmptySubsequences: false
        )
        guard headerFields.count == SandboxTokens.gitLogHeaderFieldsCount else {
            return nil
        }

        let commitHash = String(headerFields[0])
        let shortHash = String(headerFields[1])
        let unixSeconds = TimeInterval(headerFields[2]) ?? 0
        let subject = String(headerFields[GitStatusParserTokens.commitSubjectFieldIndex])
        guard !commitHash.isEmpty else {
            return nil
        }

        var totalAdded = 0
        var totalDeleted = 0

        for line in lines.dropFirst() {
            let columns = line.split(
                separator: GitStatusParserTokens.tabSeparatorCharacter,
                maxSplits: SandboxTokens.gitNumstatColumnsCount - 1,
                omittingEmptySubsequences: false
            )
            guard columns.count == SandboxTokens.gitNumstatColumnsCount else {
                continue
            }
            let counts = parseNumstatLineCounts(addedText: columns[0], deletedText: columns[1])
            totalAdded += counts.added
            totalDeleted += counts.deleted
        }

        return AgentUnpushedCommitItem(
            commitHash: commitHash,
            shortHash: shortHash,
            subject: subject,
            addedLines: totalAdded,
            deletedLines: totalDeleted,
            timestamp: Date(timeIntervalSince1970: unixSeconds)
        )
    }

    /// Классифицирует двухбуквенный код статуса `porcelain=v1` в доменный тип изменения.
    package static func resolveChangeKind(fromStatusCode xy: String) -> AgentChangeKind {
        if xy == SandboxTokens.gitStatusUntrackedCode || xy.contains(SandboxTokens.gitStatusAddedChar) {
            return .added
        }
        if xy.contains(SandboxTokens.gitStatusDeletedChar) {
            return .deleted
        }
        return .modified
    }

    /// Определяет, следует ли игнорировать служебную файловую запись (`.DS_Store`, `.sandbox-home`, `.git`).
    package static func shouldSkipInternalEntry(relativePath: String) -> Bool {
        let components = relativePath.split(separator: InspectorFileSyntaxTokens.pathSeparatorCharacter)
            .map(String.init)
        guard let first = components.first, let last = components.last else {
            return true
        }
        return last == GitStatusParserTokens.dsStoreFileName
            || first == SandboxTokens.sandboxHomeSubfolderName
            || first == SandboxTokens.gitDirectoryName
    }

    /// Безопасно считает число строк текстового файла (`<= 1 MB`, не бинарный), возвращая `0` для бинарных и крупных
    /// файлов.
    package static func countLinesInTextFileIfSafe(at fileURL: URL) -> Int {
        let inspected = SandboxTokens.inspectTextFile(at: fileURL)
        return inspected.isBinary ? 0 : inspected.lines.count
    }

    /// Безопасно вычисляет число добавленных и удалённых строк между двумя версиями текстового файла (`<= 1 MB`).
    package static func computeTextDiffStatsIfSafe(
        oldFileURL: URL,
        newFileURL: URL
    ) -> (added: Int, deleted: Int) {
        let oldInspected = SandboxTokens.inspectTextFile(at: oldFileURL)
        let newInspected = SandboxTokens.inspectTextFile(at: newFileURL)
        guard !oldInspected.isBinary, !newInspected.isBinary else {
            return (added: 0, deleted: 0)
        }
        return AgentFileDiffDocument.computeLineDiffCounts(
            oldLines: oldInspected.lines,
            newLines: newInspected.lines
        )
    }

    /// Собирает доменный элемент `AgentChangedFileItem` по относительному пути и метрикам диффа.
    package static func makeChangedFileItem(
        relativePath: String,
        kind: AgentChangeKind,
        addedLines: Int,
        deletedLines: Int,
        timestamp: Date,
        workspaceRootPath: String
    ) -> AgentChangedFileItem {
        let nsPath = relativePath as NSString
        return AgentChangedFileItem(
            directoryPath: nsPath.deletingLastPathComponent,
            fileName: nsPath.lastPathComponent,
            kind: kind,
            addedLines: addedLines,
            deletedLines: deletedLines,
            timestamp: timestamp,
            actorTag: .mainAgent,
            workspaceRootPath: workspaceRootPath
        )
    }

    private static func parseNumstatLineCounts(
        addedText: Substring,
        deletedText: Substring
    ) -> (added: Int, deleted: Int) {
        let added = addedText == SandboxTokens.gitBinaryNumstatMarker ? 0 : (Int(addedText) ?? 0)
        let deleted = deletedText == SandboxTokens.gitBinaryNumstatMarker ? 0 : (Int(deletedText) ?? 0)
        return (added, deleted)
    }
}
