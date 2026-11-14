// ABOUTME: EngineContextTests/TechStackScannerAndCatalogTests.swift
// ROLE: Модульные тесты загрузки tech-stack-signatures.json из Bundle.module, парсера манифестов и WorkspaceTechStackScanner.
// BOUNDARIES: Запрещены обращения к Bundle.main и сетевые вызовы.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

import Domain
@testable import EngineContext
import Foundation
import Testing

@Suite("TechStack Bundle.module Catalog & Workspace Scanner Tests")
struct TechStackScannerAndCatalogTests {
    private enum TestTokens {
        static let tempPrefix = "afkit-techstack-tests-"
        static let exactCatalogRuleCount = 577
        static let swiftID = "swift"
        static let swiftUIID = "swiftui"
        static let swiftTermID = "swiftterm"
        static let dockerfileID = "dockerfile-lang"
        static let pythonID = "python"

        static let packageResolvedV2 = """
        {
          "pins" : [
            {
              "identity" : "swiftterm",
              "location" : "https://github.com/migueldeicaza/SwiftTerm.git",
              "state" : { "version" : "1.11.2" }
            },
            {
              "identity" : "swift-sdk",
              "location" : "https://github.com/modelcontextprotocol/swift-sdk",
              "state" : { "branch" : "main" }
            }
          ],
          "version" : 2
        }
        """

        static let packageJSONContent = """
        {
          "dependencies": {
            "react": "^19.0.0"
          },
          "devDependencies": {
            "vitest": "2.1.0"
          }
        }
        """

        static let packageSwiftContent = """
        // swift-tools-version: 6.2
        import PackageDescription
        let package = Package(
            name: "Sample",
            dependencies: [
                .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.2.0")
            ]
        )
        """
    }

    @Test("Загружает все 577 сигнатур из Bundle.module и выбрасывает типизированные TechStackCatalogLoaderError при сбоях")
    func bundledCatalogAndTypedErrors() throws {
        let loaded = try BundledTechStackCatalogLoader.loadDefaultSignatures()
        #expect(loaded.count == TestTokens.exactCatalogRuleCount)
        #expect(BundledTechStackCatalogLoader.defaultSignatures.count == TestTokens.exactCatalogRuleCount)
        #expect(loaded.contains { $0.id == TestTokens.swiftID && $0.category == .language })
        #expect(loaded.contains { $0.id == TestTokens.swiftUIID && $0.category == .uiFramework })
        #expect(loaded.contains { $0.id == TestTokens.swiftTermID && $0.category == .dependency })

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        #expect(throws: TechStackCatalogLoaderError.self) {
            _ = try BundledTechStackCatalogLoader.loadDefaultSignatures(from: Bundle(for: NSObject.self))
        }

        let missingURL = tempDir.appendingPathComponent("missing.json")
        #expect(throws: TechStackCatalogLoaderError.self) {
            _ = try BundledTechStackCatalogLoader.loadSignatures(from: missingURL)
        }

        let malformedURL = tempDir.appendingPathComponent("malformed.json")
        try "{ broken json".write(to: malformedURL, atomically: true, encoding: .utf8)
        #expect(throws: TechStackCatalogLoaderError.self) {
            _ = try BundledTechStackCatalogLoader.loadSignatures(from: malformedURL)
        }

        let emptyCatalogURL = tempDir.appendingPathComponent("empty.json")
        try "{\"version\":\"1.0\",\"signatures\":[]}".write(to: emptyCatalogURL, atomically: true, encoding: .utf8)
        #expect(throws: TechStackCatalogLoaderError.emptyCatalog(path: emptyCatalogURL.path)) {
            _ = try BundledTechStackCatalogLoader.loadSignatures(from: emptyCatalogURL)
        }
    }

    @Test("TechStackManifestDependencyExtractor извлекает зависимости и версии из Package.resolved и package.json")
    func manifestDependencyExtraction() throws {
        let packages = TechStackManifestDependencyExtractor.extractPackages(
            from: [
                "App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved": TestTokens.packageResolvedV2,
                "web/package.json": TestTokens.packageJSONContent
            ]
        )

        #expect(packages.count == 4)
        let swiftTerm = try #require(packages.first { $0.id == "swiftterm" })
        #expect(swiftTerm.displayName == "SwiftTerm")
        #expect(swiftTerm.version == "1.11.2")
        #expect(swiftTerm.formattedEvidence == "Package.resolved v1.11.2")

        let mcpSDK = try #require(packages.first { $0.id == "swift-sdk" })
        #expect(mcpSDK.version == "main")

        #expect(packages.contains { $0.id == "react" && $0.version == "^19.0.0" })
        #expect(packages.contains { $0.id == "vitest" && $0.version == "2.1.0" })
    }

    @Test("WorkspaceTechStackScanner детектирует основной стек и отсекает единичные скрипты < 2% и низкоуровневый шум")
    func workspaceTechStackFiltering() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(TestTokens.tempPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        let sourcesDir = tempDir.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        for index in 0..<60 {
            try "import Foundation\nstruct File\(index) {}".write(
                to: sourcesDir.appendingPathComponent("File\(index).swift"),
                atomically: true,
                encoding: .utf8
            )
        }
        // Единичный Python-скрипт (1 из 61 файлов < 2%) должен быть отфильтрован порогом minLanguageShareReciprocal.
        try "print('helper')".write(
            to: tempDir.appendingPathComponent("helper.py"),
            atomically: true,
            encoding: .utf8
        )
        try TestTokens.packageSwiftContent.write(
            to: tempDir.appendingPathComponent("Package.swift"),
            atomically: true,
            encoding: .utf8
        )
        try "FROM swift:6.2".write(
            to: tempDir.appendingPathComponent("Dockerfile"),
            atomically: true,
            encoding: .utf8
        )

        let scanner = WorkspaceTechStackScanner()
        let detected = scanner.scanTechStack(
            projectRootURL: tempDir,
            importCountsByModule: [
                "Foundation": 60,
                "SwiftUI": 5,
                "CoreGraphics": 4
            ]
        )
        let detectedIDs = Set(detected.map(\.id))

        #expect(detectedIDs.contains(TestTokens.swiftID))
        #expect(detectedIDs.contains(TestTokens.swiftUIID))
        #expect(detectedIDs.contains(TestTokens.swiftTermID))
        #expect(!detectedIDs.contains(TestTokens.pythonID))
        #expect(!detectedIDs.contains("coregraphics"))
        #expect(detected.allSatisfy { $0.formattedChipLine == $0.name && !$0.formattedChipLine.contains("(") })
    }
}
