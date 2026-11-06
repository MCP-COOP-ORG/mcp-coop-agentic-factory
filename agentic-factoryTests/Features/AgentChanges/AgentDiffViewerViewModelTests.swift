//
//  AgentDiffViewerViewModelTests.swift
//  agentic-factoryTests
//  Features/AgentChanges
//  Модульные тесты стейт-машины модального мульти-файлового просмотрщика изменений (AgentDiffViewerViewModel)
//  и адаптера темы STTextView (AgentDiffTextViewThemeAdapter) (AC-1..AC-5)
//

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AgentDiffViewerViewModel Tests")
@MainActor
struct AgentDiffViewerViewModelTests {

    private func makeSampleDocuments() -> [AgentFileDiffDocument] {
        let fileB = AgentChangedFileItem(
            directoryPath: "Sources/UI",
            fileName: "ZetaView.swift",
            kind: .modified,
            addedLines: 3,
            deletedLines: 1
        )
        let fileA = AgentChangedFileItem(
            directoryPath: "Sources/Core",
            fileName: "AlphaService.swift",
            kind: .added,
            addedLines: 4,
            deletedLines: 0
        )
        let docB = AgentFileDiffDocument.build(
            for: fileB,
            oldLines: ["line 1", "line 2"],
            newLines: ["line 1", "line 2 updated", "line 3"]
        )
        let docA = AgentFileDiffDocument.build(
            for: fileA,
            oldLines: [],
            newLines: ["import Foundation", "struct Alpha {}"]
        )
        return [docB, docA]
    }

    @Test("AC-1 & AC-2: Sorts documents deterministically A -> Z by relativePath, keeps initialFocusedFileID, and toggles card expansion")
    func sortsDocumentsAndTogglesExpansion() {
        let rawDocs = makeSampleDocuments()
        let focusedID = rawDocs[0].id
        let vm = AgentDiffViewerViewModel(
            documents: rawDocs,
            initialFocusedFileID: focusedID
        )

        #expect(vm.documents.map(\.fileItem.relativePath) == [
            "Sources/Core/AlphaService.swift",
            "Sources/UI/ZetaView.swift"
        ])
        #expect(vm.initialFocusedFileID == focusedID)
        #expect(vm.isFileExpanded("Sources/Core/AlphaService.swift"))

        vm.toggleFileExpansion("Sources/Core/AlphaService.swift")
        #expect(!vm.isFileExpanded("Sources/Core/AlphaService.swift"))
        vm.toggleFileExpansion("Sources/Core/AlphaService.swift")
        #expect(vm.isFileExpanded("Sources/Core/AlphaService.swift"))
    }

    @Test("AC-5: Reverting single file removes its card and auto-dismisses modal when last file is reverted")
    func revertSingleFileAutoDismissesWhenEmpty() async {
        let rawDocs = makeSampleDocuments()
        var revertedPaths: [String] = []
        var didDismiss = false

        let vm = AgentDiffViewerViewModel(
            documents: rawDocs,
            initialFocusedFileID: rawDocs[0].id,
            onRevertFile: { item in
                revertedPaths.append(item.relativePath)
                return true
            },
            onDismiss: {
                didDismiss = true
            }
        )

        let firstFile = vm.documents[0].fileItem
        await vm.revertFile(firstFile)
        #expect(vm.documents.count == 1)
        #expect(!didDismiss)

        let secondFile = vm.documents[0].fileItem
        await vm.revertFile(secondFile)
        #expect(vm.documents.isEmpty)
        #expect(didDismiss)
        #expect(revertedPaths.count == 2)
    }

    @Test("AC-4 & AC-5: Revert All Changes clears all documents and dismisses modal immediately")
    func revertAllChangesDismissesImmediately() async {
        let rawDocs = makeSampleDocuments()
        var didRevertAll = false
        var didDismiss = false

        let vm = AgentDiffViewerViewModel(
            documents: rawDocs,
            initialFocusedFileID: rawDocs[0].id,
            onRevertAllFiles: {
                didRevertAll = true
                return true
            },
            onDismiss: {
                didDismiss = true
            }
        )

        await vm.revertAllChanges()
        #expect(didRevertAll)
        #expect(didDismiss)
        #expect(vm.documents.isEmpty)
    }

    @Test("AC-4: Footer IDE button routes to Settings -> Appearance when externalIDE is nil and opens project when IDE is configured")
    func footerIDEActionRouting() {
        let rawDocs = makeSampleDocuments()
        var didDismiss = false
        var didRequestAddIDE = false
        var openedIDE: ExternalIDESelection?

        let vm = AgentDiffViewerViewModel(
            documents: rawDocs,
            initialFocusedFileID: rawDocs[0].id,
            externalIDE: nil,
            onOpenProjectInIDE: { ide in
                openedIDE = ide
            },
            onRequestAddIDE: {
                didRequestAddIDE = true
            },
            onDismiss: {
                didDismiss = true
            }
        )

        vm.performFooterIDEAction()
        #expect(didDismiss)
        #expect(didRequestAddIDE)
        #expect(openedIDE == nil)

        let cursorIDE = ExternalIDESelection(knownIDE: .cursor)
        vm.externalIDE = cursorIDE
        vm.performFooterIDEAction()
        #expect(openedIDE == cursorIDE)
    }

    @Test("AC-3: AgentDiffTextViewThemeAdapter formats left line numbers and prefixes in NSAttributedString")
    func themeAdapterFormatsAttributedString() {
        let theme = WarmGraphiteTheme()
        let lines = [
            AgentDiffLine(kind: .context, oldLineNumber: 1, newLineNumber: 1, text: "import SwiftUI"),
            AgentDiffLine(kind: .deleted, oldLineNumber: 2, newLineNumber: nil, text: "let old = 1"),
            AgentDiffLine(kind: .added, oldLineNumber: nil, newLineNumber: 2, text: "let new = 2")
        ]

        let attributed = AgentDiffTextViewThemeAdapter.makeAttributedString(for: lines, in: theme)
        #expect(attributed.string.contains("+  let new = 2"))
        #expect(attributed.string.contains("-  let old = 1"))
    }

    @Test("AC-1 & AC-3: AgentDiffViewerModalView lays out inside NSHostingView without layout loops even on 3000-line files")
    func modalViewHostingLayoutWithoutHang() {
        let oldLines = (1...3000).map { "line \($0)" }
        var newLines = oldLines
        newLines[2950] = "line 2951 updated"
        let largeFile = AgentChangedFileItem(
            directoryPath: "agentic-factory",
            fileName: "Localizable.xcstrings",
            kind: .modified,
            addedLines: 1,
            deletedLines: 1
        )
        let largeDoc = AgentFileDiffDocument.build(
            for: largeFile,
            oldLines: oldLines,
            newLines: newLines
        )
        let vm = AgentDiffViewerViewModel(
            documents: [largeDoc] + makeSampleDocuments(),
            initialFocusedFileID: largeDoc.id
        )
        let modalView = AgentDiffViewerModalView(
            viewModel: vm,
            parentSize: CGSize(width: 1200, height: 800)
        )
        .appTheme(WarmGraphiteTheme())

        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 1050, height: 700),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let hostingView = NSHostingView(rootView: modalView)
        hostingView.frame = CGRect(x: 0, y: 0, width: 1050, height: 700)
        window.contentView = hostingView
        hostingView.layoutSubtreeIfNeeded()

        func findSTTextViews(in view: NSView) -> [AgentDiffSTTextView] {
            var result: [AgentDiffSTTextView] = []
            if let tv = view as? AgentDiffSTTextView {
                result.append(tv)
            }
            for sub in view.subviews {
                result.append(contentsOf: findSTTextViews(in: sub))
            }
            return result
        }

        let textViews = findSTTextViews(in: hostingView)
        #expect(!textViews.isEmpty)
        if let firstTV = textViews.first {
            firstTV.layoutSubtreeIfNeeded()
            #expect(!firstTV.renderedLineStrings.isEmpty)
        }
        #expect(hostingView.frame.width == 1050)
    }
}
