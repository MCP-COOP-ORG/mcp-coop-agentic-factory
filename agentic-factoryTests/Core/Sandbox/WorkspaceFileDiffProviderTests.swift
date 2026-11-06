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
        let reverted = await revertService.revertFile(item, authority: authority)
        #expect(reverted)
        #expect(!fm.fileExists(atPath: fileURL.path))
    }
}
