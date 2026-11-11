//
//  WorkspaceTechStackScannerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты высокосигнального сканера технологического стека (577 сигнатур в JSON + фильтрация шума и чистый вывод имён) (SRP / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceTechStackScanner & Clean Display Logic Tests")
struct WorkspaceTechStackScannerTests {
    private enum TestTokens {
        static let tempPrefix = "mcpcoop-techstack-tests-"
        static let sampleSwiftSource = """
        // import FakeCommentModule
        import Foundation
        @testable import SwiftUI
        import struct Observation.Observable
        let fake = "import FakeStringModule"
        public struct SampleView {}
        """
        static let sampleFilePath = "Sources/SampleView.swift"
        static let packageSwiftName = "Package.swift"
        static let packageSwiftContent = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Sample",
            dependencies: [
                .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.99.2")
            ]
        )
        """
        static let dockerfileName = "Dockerfile"
        static let dockerfileContent = "FROM swift:6.0"

        static let expectedFoundation = "Foundation"
        static let expectedSwiftUI = "SwiftUI"
        static let expectedObservation = "Observation"
        static let fakeCommentModule = "FakeCommentModule"
        static let fakeStringModule = "FakeStringModule"

        static let swiftID = "swift"
        static let swiftUIID = "swiftui"
        static let swiftTermID = "swiftterm"
        static let dockerfileID = "dockerfile-lang"
        static let exactCatalogRuleCount = 577

        static let expectedLiveRepoStackNames: [String] = [
            "Swift",
            "AppKit",
            "SwiftUI",
            "WebKit",
            "STTextView",
            "SwiftLog",
            "SwiftTerm",
            "Swift Testing",
            "XCTest / XCUITest"
        ]
    }

    @Test("Полный бандлированный каталог tech-stack-signatures.json содержит все 577 сигнатур без урезания")
    func loadsFullBundledSignaturesCatalog() {
        let signatures = BundledTechStackCatalogLoader.defaultSignatures
        #expect(signatures.count == TestTokens.exactCatalogRuleCount)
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
        #expect(!scanResult.importedModules.contains(TestTokens.fakeCommentModule))
        #expect(!scanResult.importedModules.contains(TestTokens.fakeStringModule))
    }

    @Test("Логика показа formattedChipLine выводит только чистое имя технологии без скобок и категорий")
    func outputsCleanNamesAndFiltersSystemNoise() throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sourcesDir = tempDir.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        try TestTokens.sampleSwiftSource.write(to: tempDir.appendingPathComponent(TestTokens.sampleFilePath), atomically: true, encoding: .utf8)
        try TestTokens.packageSwiftContent.write(to: tempDir.appendingPathComponent(TestTokens.packageSwiftName), atomically: true, encoding: .utf8)
        try TestTokens.dockerfileContent.write(to: tempDir.appendingPathComponent(TestTokens.dockerfileName), atomically: true, encoding: .utf8)

        let scanner = WorkspaceTechStackScanner()
        let detected = scanner.scanTechStack(
            projectRootURL: tempDir,
            importCountsByModule: [
                TestTokens.expectedFoundation: 10,
                TestTokens.expectedSwiftUI: 3,
                TestTokens.expectedObservation: 2
            ]
        )
        let detectedIDs = Set(detected.map(\.id))

        #expect(detectedIDs.contains(TestTokens.swiftID))
        #expect(detectedIDs.contains(TestTokens.swiftUIID))
        #expect(detectedIDs.contains(TestTokens.swiftTermID))
        #expect(detectedIDs.contains(TestTokens.dockerfileID))
        #expect(detected.allSatisfy { $0.formattedChipLine == $0.name && !$0.formattedChipLine.contains("(") })
    }

    @Test("Реальный репозиторий выводит ровно 7 чистых основных технологий без транзитивного и системного мусора")
    func detectsCleanLiveRepositoryTechStack() {
        let repoRootURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        let snapshot = WorkspaceContextGraphScanner().scanContextGraph(projectRootURL: repoRootURL)
        let chipLines = snapshot.techStack.map(\.formattedChipLine)

        #expect(chipLines == TestTokens.expectedLiveRepoStackNames)
    }
}
