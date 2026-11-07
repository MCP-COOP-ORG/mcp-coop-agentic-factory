//
//  WorkspaceTechStackScannerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты гибридного сканера технологического стека (575+ сигнатур @specfy/linguist/Apple SDK + Open-World Package.resolved/import) (SRP / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceTechStackScanner Hybrid Catalog & Open-World Discovery Tests")
struct WorkspaceTechStackScannerTests {
    private enum TestTokens {
        static let tempPrefix = "mcpcoop-techstack-tests-"
        static let sampleSwiftSource = """
        // import FakeCommentModule
        import Foundation
        @testable import SwiftUI
        import struct Observation.Observable
        import CustomUnlistedFramework
        let fake = "import FakeStringModule"
        public struct SampleView {}
        """
        static let sampleFilePath = "Sources/SampleView.swift"
        static let packageResolvedName = "Package.resolved"
        static let packageResolvedContent = """
        {
          "pins" : [
            {
              "identity" : "swiftterm",
              "location" : "https://github.com/migueldeicaza/SwiftTerm",
              "state" : { "version" : "1.99.2" }
            },
            {
              "identity" : "unlistedcustompkg",
              "location" : "https://github.com/example/UnlistedCustomPkg.git",
              "state" : { "version" : "3.1.0" }
            }
          ],
          "version" : 3
        }
        """
        static let dockerfileName = "Dockerfile"
        static let dockerfileContent = "FROM swift:6.0"

        static let expectedFoundation = "Foundation"
        static let expectedSwiftUI = "SwiftUI"
        static let expectedObservation = "Observation"
        static let customFramework = "CustomUnlistedFramework"
        static let fakeCommentModule = "FakeCommentModule"
        static let fakeStringModule = "FakeStringModule"

        static let swiftID = "swift"
        static let foundationID = "foundation"
        static let darwinID = "darwin"
        static let swiftUIID = "swiftui"
        static let appKitID = "appkit"
        static let observationID = "observation"
        static let swiftTermID = "swiftterm"
        static let stTextViewID = "sttextview"
        static let coreTextSwiftID = "pkg:coretextswift"
        static let stTextKitPlusID = "pkg:sttextkitplus"
        static let unlistedPkgID = "pkg:unlistedcustompkg"
        static let unlistedImportID = "import:customunlistedframework"
        static let spmID = "spm"
        static let dockerID = "docker"
        static let swiftTestingID = "swift-testing"
        static let xctestID = "xctest"
        static let obsidianID = "obsidian-graph"
        static let minCatalogRuleCount = 500
    }

    @Test("Загрузка полного бандлированного каталога сигнатур (500+ правил Linguist + Specfy + Apple SDK)")
    func loadsBundledSignaturesCatalog() {
        let signatures = BundledTechStackCatalogLoader.defaultSignatures
        #expect(signatures.count >= TestTokens.minCatalogRuleCount)
        #expect(signatures.contains(where: { $0.id == TestTokens.swiftID && $0.category == .language }))
        #expect(signatures.contains(where: { $0.id == TestTokens.swiftUIID && $0.category == .uiFramework }))
        #expect(signatures.contains(where: { $0.id == TestTokens.swiftTermID && $0.category == .dependency }))
    }

    @Test("Единый проход SwiftASTSymbolScanner извлекает import-модули, игнорируя комментарии и строки")
    func extractsImportsAlongsideSymbols() {
        let scanner = SwiftASTSymbolScanner()
        let scanResult = scanner.scanSymbolsAndImports(in: TestTokens.sampleSwiftSource, relativeFilePath: TestTokens.sampleFilePath)

        #expect(scanResult.symbols.count == 1)
        #expect(scanResult.importedModules.contains(TestTokens.expectedFoundation))
        #expect(scanResult.importedModules.contains(TestTokens.expectedSwiftUI))
        #expect(scanResult.importedModules.contains(TestTokens.expectedObservation))
        #expect(scanResult.importedModules.contains(TestTokens.customFramework))
        #expect(!scanResult.importedModules.contains(TestTokens.fakeCommentModule))
        #expect(!scanResult.importedModules.contains(TestTokens.fakeStringModule))
    }

    @Test("Гибридный детект: 575+ сигнатур + Open-World авто-дискавери пакетов из Package.resolved и неизвестных import")
    func detectsHybridCatalogAndOpenWorldItems() throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sourcesDir = tempDir.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        try TestTokens.sampleSwiftSource.write(to: tempDir.appendingPathComponent(TestTokens.sampleFilePath), atomically: true, encoding: .utf8)
        try TestTokens.packageResolvedContent.write(to: tempDir.appendingPathComponent(TestTokens.packageResolvedName), atomically: true, encoding: .utf8)
        try TestTokens.dockerfileContent.write(to: tempDir.appendingPathComponent(TestTokens.dockerfileName), atomically: true, encoding: .utf8)

        let scanner = WorkspaceTechStackScanner()
        let detected = scanner.scanTechStack(
            projectRootURL: tempDir,
            importCountsByModule: [
                TestTokens.expectedSwiftUI: 3,
                TestTokens.expectedObservation: 2,
                TestTokens.customFramework: 1
            ]
        )
        let detectedIDs = Set(detected.map(\.id))

        #expect(detectedIDs.contains(TestTokens.swiftID))
        #expect(detectedIDs.contains(TestTokens.swiftUIID))
        #expect(detectedIDs.contains(TestTokens.observationID))
        #expect(detectedIDs.contains(TestTokens.swiftTermID))
        #expect(detectedIDs.contains(TestTokens.unlistedPkgID))
        #expect(detectedIDs.contains(TestTokens.unlistedImportID))
        #expect(detectedIDs.contains(TestTokens.spmID))
        #expect(detectedIDs.contains(TestTokens.dockerID))
    }

    @Test("Реальный репозиторий детектирует весь стек, включая транзитивные пакеты из Package.resolved и системные фреймворки")
    func detectsLiveRepositoryTechStack() {
        let repoRootURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let snapshot = WorkspaceContextGraphScanner().scanContextGraph(projectRootURL: repoRootURL)
        let stackIDs = Set(snapshot.techStack.map(\.id))

        #expect(stackIDs.contains(TestTokens.swiftID))
        #expect(stackIDs.contains(TestTokens.foundationID))
        #expect(stackIDs.contains(TestTokens.darwinID))
        #expect(stackIDs.contains(TestTokens.swiftUIID))
        #expect(stackIDs.contains(TestTokens.appKitID))
        #expect(stackIDs.contains(TestTokens.observationID))
        #expect(stackIDs.contains(TestTokens.swiftTermID))
        #expect(stackIDs.contains(TestTokens.stTextViewID))
        #expect(stackIDs.contains(TestTokens.coreTextSwiftID))
        #expect(stackIDs.contains(TestTokens.stTextKitPlusID))
        #expect(stackIDs.contains(TestTokens.swiftTestingID))
        #expect(stackIDs.contains(TestTokens.xctestID))
        #expect(stackIDs.contains(TestTokens.obsidianID))
    }
}
