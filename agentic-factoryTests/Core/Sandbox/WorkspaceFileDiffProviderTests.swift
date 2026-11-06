//
//  WorkspaceFileDiffProviderTests.swift
//  agentic-factoryTests
//  Core/Sandbox
//  Модульные тесты построения унифицированных ханков диффа (AgentFileDiffDocument), провайдера диффа (WorkspaceFileDiffProvider)
//  и сервиса отката изменений (WorkspaceChangesRevertService) (AC-1, AC-3, AC-5)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceFileDiffProvider & RevertService Tests")
struct WorkspaceFileDiffProviderTests {

    @Test("AC-3: AgentFileDiffDocument.build groups changes with ±3 context lines and creates collapsed ranges for larger gaps")
    func buildDiffDocumentWithCollapsedGapsAndExpandContext() {
        let oldLines = (1...20).map { "line \($0)" }
        var newLines = oldLines
        newLines[1] = "line 2 modified"
        newLines[18] = "line 19 modified"

        let item = AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: "Sample.swift",
            kind: .modified,
            addedLines: 2,
            deletedLines: 2
        )

        let doc = AgentFileDiffDocument.build(
            for: item,
            oldLines: oldLines,
            newLines: newLines,
            contextLines: 3
        )

        #expect(!doc.isBinary)
        #expect(doc.segments.count == 3)
        #expect(doc.segments[0].isHunk)
        #expect(!doc.segments[1].isHunk)
        #expect(doc.segments[2].isHunk)

        guard case let .collapsed(collapsedRange) = doc.segments[1] else {
            Issue.record("Expected middle segment to be a collapsed range")
            return
        }
        #expect(collapsedRange.hiddenLineCount == 10)

        // Раскрываем скрытый диапазон контекста (AC-3)
        let expandedDoc = doc.expandingCollapsedRange(id: collapsedRange.id, maxExpandLines: 20)
        #expect(expandedDoc.segments.count == 1)
        #expect(expandedDoc.segments[0].isHunk)
    }

    @Test("AC-3: Anchored Myers Diff handles far-apart additions in 1700-line file (like AppStrings.swift) with 0 false deletions")
    func anchoredMyersHandlesFarApartAdditionsWithoutFalseDeletions() {
        let oldLines = (1...1572).map { "public static let token\($0) = \"val\($0)\"" }
        var newLines = Array(oldLines[0..<563])
        let firstInsertedBlock = (1...142).map { "public static let diffViewerToken\($0) = \"dv\($0)\"" }
        newLines.append(contentsOf: firstInsertedBlock)
        newLines.append(contentsOf: oldLines[563..<1534])
        let secondInsertedBlock = (1...18).map { "public static let runtimeRevertToken\($0) = \"rv\($0)\"" }
        newLines.append(contentsOf: secondInsertedBlock)
        newLines.append(contentsOf: oldLines[1534..<1572])

        let counts = AgentFileDiffDocument.computeLineDiffCounts(oldLines: oldLines, newLines: newLines)
        #expect(counts.added == 160)
        #expect(counts.deleted == 0)

        let item = AgentChangedFileItem(
            directoryPath: "agentic-factory/Core/Localization/Models",
            fileName: "AppStrings.swift",
            kind: .modified,
            addedLines: 160,
            deletedLines: 0
        )
        let doc = AgentFileDiffDocument.build(for: item, oldLines: oldLines, newLines: newLines)
        let allHunkLines = doc.segments.flatMap(\.lines)
        let addedLines = allHunkLines.filter { $0.kind == .added }
        let deletedLines = allHunkLines.filter { $0.kind == .deleted }

        #expect(addedLines.count == 160)
        #expect(deletedLines.isEmpty)
    }

    @Test("AC-3: SandboxTokens.parseGitUnifiedZeroLineNumbers parses multi-hunk unified=0 headers accurately")
    func parseGitUnifiedZeroLineNumbersExtractsExactLineSets() {
        let sampleDiff = """
        diff --git a/AppStrings.swift b/AppStrings.swift
        --- a/AppStrings.swift
        +++ b/AppStrings.swift
        @@ -563,0 +564,3 @@
        +line A
        +line B
        +line C
        @@ -700 +703 @@
        -old single
        +new single
        @@ -900,2 +902,0 @@
        -deleted 1
        -deleted 2
        """
        let parsed = SandboxTokens.parseGitUnifiedZeroLineNumbers(from: sampleDiff)
        #expect(parsed.insertedNew == Set([564, 565, 566, 703]))
        #expect(parsed.removedOld == Set([700, 900, 901]))
    }

    @Test("AC-3 & AC-5: WorkspaceFileDiffProvider extracts diff and WorkspaceChangesRevertService reverts added file in Scratch workspace")
    func scratchFileDiffAndRevert() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("diff-provider-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: tempRoot
        )

        let fileURL = tempRoot.appendingPathComponent("Hello.swift")
        try "let a = 1\nlet b = 2\n".write(to: fileURL, atomically: true, encoding: .utf8)

        let item = AgentChangedFileItem(
            directoryPath: "",
            fileName: "Hello.swift",
            kind: .added,
            addedLines: 2,
            deletedLines: 0,
            workspaceRootPath: tempRoot.path
        )

        let provider = WorkspaceFileDiffProvider()
        let doc = provider.buildDiffDocument(for: item, authority: authority)
        #expect(doc.segments.count == 1)
        #expect(doc.segments[0].lines.count == 2)
        #expect(doc.segments[0].lines.allSatisfy { $0.kind == .added })

        let revertService = WorkspaceChangesRevertService()
        let reverted = revertService.revertFile(item, authority: authority)
        #expect(reverted)
        #expect(!fm.fileExists(atPath: fileURL.path))
    }

    @Test("AC-3 & AC-5: Git repository diff matches git diff --unified=0 and RevertService restores modified file to HEAD")
    func gitRepositoryDiffAndRevertModifiedFile() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("git-diff-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let gitRunner = SafeGitCommandRunner()
        _ = gitRunner.runGit(subcommandArguments: ["init"], in: tempRoot)

        let fileURL = tempRoot.appendingPathComponent("Service.swift")
        let initialText = (1...30).map { "line \($0)" }.joined(separator: "\n") + "\n"
        try initialText.write(to: fileURL, atomically: true, encoding: .utf8)

        _ = gitRunner.runGit(subcommandArguments: ["add", "Service.swift"], in: tempRoot)
        _ = gitRunner.runGit(subcommandArguments: ["commit", "-m", "initial"], in: tempRoot)

        var updatedLines = (1...30).map { "line \($0)" }
        updatedLines.insert("inserted at 5", at: 4)
        updatedLines.append("inserted at end")
        let updatedText = updatedLines.joined(separator: "\n") + "\n"
        try updatedText.write(to: fileURL, atomically: true, encoding: .utf8)

        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: tempRoot.path),
            rootDirectoryURL: tempRoot
        )
        let item = AgentChangedFileItem(
            directoryPath: "",
            fileName: "Service.swift",
            kind: .modified,
            addedLines: 2,
            deletedLines: 0,
            workspaceRootPath: tempRoot.path
        )

        let provider = WorkspaceFileDiffProvider(gitRunner: gitRunner)
        let doc = provider.buildDiffDocument(for: item, authority: authority)
        let allLines = doc.segments.flatMap(\.lines)
        #expect(allLines.filter { $0.kind == .added }.count == 2)
        #expect(allLines.filter { $0.kind == .deleted }.isEmpty)

        let revertService = WorkspaceChangesRevertService(gitRunner: gitRunner)
        let didRevert = revertService.revertFile(item, authority: authority)
        #expect(didRevert)

        let restoredText = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(restoredText == initialText)
    }
}
