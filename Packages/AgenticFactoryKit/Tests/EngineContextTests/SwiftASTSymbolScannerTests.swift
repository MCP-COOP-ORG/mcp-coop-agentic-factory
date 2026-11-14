// ABOUTME: EngineContextTests/SwiftASTSymbolScannerTests.swift
// ROLE: Модульные тесты лексического сканера SwiftASTSymbolScanner (символы, конформансы, #L-якоря, импорты и фильтрация шума).
// BOUNDARIES: Запрещены внешние зависимости и модификация эталонных директорий проекта.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

import Domain
import EngineContext
import Foundation
import Testing

@Suite("SwiftASTSymbolScanner Lexical Extraction Tests")
struct SwiftASTSymbolScannerTests {
    private enum TestTokens {
        static let sampleFilePath = "Sources/AppCore/SampleModule.swift"
        static let realDeclarationsSource = """
        import Foundation
        @testable import SwiftUI
        import struct Observation.Observable

        public struct SampleModel<T>: Sendable, Equatable where T: Hashable {
            public let id: String
        }

        final class SampleService: Identifiable {
            func executeSample() {
                print("struct IgnoredInsideBodyString {}")
            }
        }

        @MainActor
        public actor SampleWorker: Sendable {}

        enum SampleState: Equatable {}

        protocol SampleProtocol: Sendable {}

        extension SampleModel: Identifiable {}
        """

        static let commentsAndStringsSource = """
        // import FakeCommentModule
        // actor FakeInLineComment {}
        /* protocol FakeInBlockComment {}
           struct AnotherFakeInBlock {} */
        let escaped = "quote \\" struct FakeInEscapedString {} \\" end"
        let multi = \"\"\"
        import FakeMultilineModule
        class FakeInMultiline {}
        \"\"\"
        public struct LegitimateStruct: Sendable {}
        """
    }

    @Test("Извлекает объявления верхнего уровня, функции, конформансы, импорты и точные номера строк #L")
    func declarationsAndImportsExtraction() throws {
        let scanner = SwiftASTSymbolScanner()
        let result = scanner.scanSymbolsAndImports(
            in: TestTokens.realDeclarationsSource,
            relativeFilePath: TestTokens.sampleFilePath
        )

        #expect(result.importedModules == ["Foundation", "Observation", "SwiftUI"])
        #expect(result.symbols.count == 7)

        let structSymbol = try #require(result.symbols.first { $0.kind == .structDecl && $0.name == "SampleModel" })
        #expect(structSymbol.inheritanceTypes == ["Sendable", "Equatable"])
        #expect(structSymbol.lineNumber == 5)
        #expect(structSymbol.formattedSignature == "struct SampleModel: Sendable, Equatable (#L5)")

        let classSymbol = try #require(result.symbols.first { $0.kind == .classDecl && $0.name == "SampleService" })
        #expect(classSymbol.inheritanceTypes == ["Identifiable"])
        #expect(classSymbol.lineNumber == 9)

        let funcSymbol = try #require(result.symbols.first { $0.kind == .functionDecl && $0.name == "executeSample" })
        #expect(funcSymbol.lineNumber == 10)

        let actorSymbol = try #require(result.symbols.first { $0.kind == .actorDecl && $0.name == "SampleWorker" })
        #expect(actorSymbol.inheritanceTypes == ["Sendable"])
        #expect(actorSymbol.lineNumber == 16)

        #expect(result.symbols.contains { $0.kind == .enumDecl && $0.name == "SampleState" })
        #expect(result.symbols.contains { $0.kind == .protocolDecl && $0.name == "SampleProtocol" })
        #expect(result.symbols.contains {
            $0.kind == .extensionDecl && $0.name == "SampleModel" && $0.inheritanceTypes == ["Identifiable"]
        })
    }

    @Test("Игнорирует объявления и импорты внутри комментариев, экранированных и многострочных литералов")
    func ignoresCommentsAndStringsAndHandlesMissingFile() throws {
        let scanner = SwiftASTSymbolScanner()
        let result = scanner.scanSymbolsAndImports(
            in: TestTokens.commentsAndStringsSource,
            relativeFilePath: TestTokens.sampleFilePath
        )

        #expect(result.importedModules.isEmpty)
        #expect(result.symbols.count == 1)
        #expect(result.symbols.first?.name == "LegitimateStruct")

        let missingFileURL = URL(fileURLWithPath: "/nonexistent-dir-\(UUID().uuidString)/Missing.swift")
        let missingScan = scanner.scanFileWithImports(at: missingFileURL, relativeFilePath: "Missing.swift")
        #expect(missingScan.symbols.isEmpty)
        #expect(missingScan.importedModules.isEmpty)
    }
}
