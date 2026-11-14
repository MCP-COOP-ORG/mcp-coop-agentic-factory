// ABOUTME: DomainTests/DiffAndChangeTreeTests.swift
// ROLE: Модульные тесты алгоритма Майерса, сборки документа диффа и префиксного дерева папок Trie.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и файловые I/O операции.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation
import Testing
import Domain

@Suite("AnchoredMyersDiff Algorithm Verification")
struct AnchoredMyersDiffTests {
    @Test("Возвращает пустые множества для идентичных списков строк")
    func identicalLinesYieldZeroDiff() {
        let lines = ["import Foundation", "let a = 1", "let b = 2"]
        let (removed, inserted) = AnchoredMyersDiff.computeModifiedLineNumberSets(
            oldLines: lines,
            newLines: lines
        )
        #expect(removed.isEmpty)
        #expect(inserted.isEmpty)
    }

    @Test("Корректно определяет добавления строк в пустой или существующий файл")
    func pureInsertions() {
        let oldLines: [String] = []
        let newLines = ["line 1", "line 2", "line 3"]
        let (removed, inserted) = AnchoredMyersDiff.computeModifiedLineNumberSets(
            oldLines: oldLines,
            newLines: newLines
        )
        #expect(removed.isEmpty)
        #expect(inserted == Set([1, 2, 3]))
    }

    @Test("Корректно определяет удаления всех строк")
    func pureDeletions() {
        let oldLines = ["line 1", "line 2"]
        let newLines: [String] = []
        let (removed, inserted) = AnchoredMyersDiff.computeModifiedLineNumberSets(
            oldLines: oldLines,
            newLines: newLines
        )
        #expect(removed == Set([1, 2]))
        #expect(inserted.isEmpty)
    }

    @Test("Точно находит модифицированные, вставленные и удалённые строки в смешанных изменениях")
    func mixedEditsWithAnchors() {
        let oldLines = [
            "header",
            "function alpha() {",
            "    let x = 1",
            "}",
            "footer"
        ]
        let newLines = [
            "header",
            "function alpha() {",
            "    let x = 2",
            "    let y = 3",
            "}",
            "footer"
        ]

        let (removed, inserted) = AnchoredMyersDiff.computeModifiedLineNumberSets(
            oldLines: oldLines,
            newLines: newLines
        )

        #expect(removed.contains(3))
        #expect(!removed.contains(1))
        #expect(!removed.contains(5))

        #expect(inserted.contains(3))
        #expect(inserted.contains(4))
        #expect(!inserted.contains(1))
    }
}

@Suite("AgentFileDiffDocument Construction & Range Expansion")
struct AgentFileDiffDocumentTests {
    private func makeFileItem(
        fileName: String = "Test.swift",
        kind: AgentChangeKind = .modified
    ) -> AgentChangedFileItem {
        AgentChangedFileItem(
            directoryPath: "Sources",
            fileName: fileName,
            kind: kind,
            addedLines: 1,
            deletedLines: 1
        )
    }

    @Test("Вычисляет точное число добавленных и удалённых строк через computeLineDiffCounts")
    func diffCountsCalculation() {
        let oldLines = ["A", "B", "C"]
        let newLines = ["A", "B_mod", "C", "D"]
        let counts = AgentFileDiffDocument.computeLineDiffCounts(oldLines: oldLines, newLines: newLines)
        #expect(counts.added == 2)
        #expect(counts.deleted == 1)
    }

    @Test("Создаёт документ для добавленного файла с ханком добавленных строк")
    func buildAddedFileDocument() {
        let item = makeFileItem(kind: .added)
        let newLines = ["line 1", "line 2", "line 3"]
        let doc = AgentFileDiffDocument.build(
            for: item,
            oldLines: [],
            newLines: newLines
        )

        #expect(!doc.isBinary)
        #expect(doc.segments.count == 1)
        if case let .hunk(_, lines) = doc.segments.first {
            #expect(lines.count == 3)
            #expect(lines.allSatisfy { $0.kind == .added })
        } else {
            Issue.record("Ожидался сегмент .hunk для добавленного файла")
        }
    }

    @Test("Создаёт пустой документ с флагом isBinary для бинарных файлов")
    func buildBinaryFileDocument() {
        let item = makeFileItem(fileName: "icon.png")
        let doc = AgentFileDiffDocument.build(
            for: item,
            oldLines: ["raw"],
            newLines: ["raw2"],
            isBinary: true
        )
        #expect(doc.isBinary)
        #expect(doc.segments.isEmpty)
    }

    @Test("Корректно схлопывает отдалённые контекстные строки и динамически раскрывает их")
    func contextCollapsingAndExpansion() {
        var oldLines: [String] = []
        var newLines: [String] = []
        for i in 1...60 {
            oldLines.append("line \(i)")
            newLines.append(i == 10 ? "modified 10" : (i == 50 ? "modified 50" : "line \(i)"))
        }

        let item = makeFileItem()
        let doc = AgentFileDiffDocument.build(
            for: item,
            oldLines: oldLines,
            newLines: newLines,
            contextLines: 2
        )

        let collapsedSegments = doc.segments.compactMap { segment -> AgentDiffCollapsedRange? in
            if case let .collapsed(range) = segment { return range }
            return nil
        }
        #expect(!collapsedSegments.isEmpty)

        if let firstCollapsed = collapsedSegments.first {
            let initialVisibleLines = doc.segments.reduce(0) { acc, seg in
                if case let .hunk(_, lines) = seg { return acc + lines.count }
                return acc
            }
            let expandedDoc = doc.expandingCollapsedRange(id: firstCollapsed.id, maxExpandLines: 10)
            let expandedVisibleLines = expandedDoc.segments.reduce(0) { acc, seg in
                if case let .hunk(_, lines) = seg { return acc + lines.count }
                return acc
            }
            #expect(expandedVisibleLines > initialVisibleLines)
        }
    }
}

@Suite("AgentChangeDirectoryTreeNode Trie Compaction")
struct AgentChangeDirectoryTreeTests {
    @Test("Возвращает пустой список узлов для пустого списка файлов")
    func emptyFilesListYieldsEmptyTree() {
        let nodes = AgentChangeDirectoryTreeNode.buildTree(from: [])
        #expect(nodes.isEmpty)
    }

    @Test("Схлопывает промежуточные одиночные директории в компактный путь")
    func singleChildTrieCompaction() {
        let file1 = AgentChangedFileItem(
            directoryPath: "Packages/AgenticFactoryKit/Sources/Domain",
            fileName: "CoreEngine.swift",
            kind: .modified,
            addedLines: 10,
            deletedLines: 2
        )
        let file2 = AgentChangedFileItem(
            directoryPath: "Packages/AgenticFactoryKit/Sources/Domain",
            fileName: "Models.swift",
            kind: .added,
            addedLines: 5,
            deletedLines: 0
        )

        let tree = AgentChangeDirectoryTreeNode.buildTree(from: [file1, file2])
        #expect(tree.count == 1)

        let rootNode = tree[0]
        #expect(rootNode.displayTitle == "Packages/AgenticFactoryKit/Sources/Domain")
        #expect(rootNode.files.count == 2)
        #expect(rootNode.totalAddedLines == 15)
        #expect(rootNode.totalDeletedLines == 2)
        #expect(rootNode.totalFileCount == 2)
    }

    @Test("Корректно разветвляет узлы при наличии нескольких подпапок")
    func branchingDirectories() {
        let fileA = AgentChangedFileItem(
            directoryPath: "Sources/Alpha",
            fileName: "A.swift",
            kind: .added,
            addedLines: 3,
            deletedLines: 0
        )
        let fileB = AgentChangedFileItem(
            directoryPath: "Sources/Beta",
            fileName: "B.swift",
            kind: .deleted,
            addedLines: 0,
            deletedLines: 4
        )

        let tree = AgentChangeDirectoryTreeNode.buildTree(from: [fileA, fileB])
        #expect(tree.count == 1)
        let sourcesNode = tree[0]
        #expect(sourcesNode.displayTitle == "Sources")
        #expect(sourcesNode.children.count == 2)
        #expect(sourcesNode.totalFileCount == 2)
    }
}

@Suite("AgentArtifactKind Classification & Identification")
struct AgentArtifactClassificationTests {
    @Test("Классифицирует расширения картинок как .image")
    func classifiesImages() {
        #expect(AgentArtifactKind.classifyFileName("diagram.png") == .image)
        #expect(AgentArtifactKind.classifyFileName("photo.jpeg") == .image)
        #expect(AgentArtifactKind.classifyFileName("screenshot.webp") == .image)
    }

    @Test("Классифицирует файлы планов и отчётов проверки по ключевым словам")
    func classifiesPlansAndWalkthroughs() {
        #expect(AgentArtifactKind.classifyFileName("implementation_plan.md") == .plan)
        #expect(AgentArtifactKind.classifyFileName("feature_spec.md") == .plan)
        #expect(AgentArtifactKind.classifyFileName("walkthrough.md") == .walkthrough)
        #expect(AgentArtifactKind.classifyFileName("verification_report.md") == .walkthrough)
        #expect(AgentArtifactKind.classifyFileName("notes.txt") == .attachment)
    }

    @Test("Принудительно помечает файлы пользователя как .attachment при forUserAttachment: true")
    func respectsUserAttachmentOverride() {
        #expect(AgentArtifactKind.classifyFileName("implementation_plan.md", forUserAttachment: true) == .attachment)
    }

    @Test("Формирует детерминированный нечувствительный к регистру runtimeIdentityKey")
    func runtimeIdentityKeyIsDeterministic() {
        let key1 = AgentArtifactItem.runtimeIdentityKey(kind: .plan, fileName: "Plan.md")
        let key2 = AgentArtifactItem.runtimeIdentityKey(kind: .plan, fileName: "plan.md")
        #expect(key1 == key2)
        #expect(key1 == "plan/plan.md")
    }
}
