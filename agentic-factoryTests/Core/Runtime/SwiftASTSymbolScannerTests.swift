//
//  SwiftASTSymbolScannerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты лексического сканера SwiftASTSymbolScanner: типы, функции, конформансы и фильтрация комментариев (AC-2 / SRP / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SwiftASTSymbolScanner Lexical Extraction Tests (AC-2)")
struct SwiftASTSymbolScannerTests {
    private enum TestTokens {
        static let sampleFilePath = "Sources/AppCore/SampleModule.swift"
        static let sampleStructName = "SampleModel"
        static let sampleClassName = "SampleService"
        static let sampleActorName = "SampleWorker"
        static let sampleEnumName = "SampleState"
        static let sampleProtocolName = "SampleProtocol"
        static let sampleExtensionName = "SampleModel"
        static let sampleFunctionName = "executeSample"

        static let conformanceSendable = "Sendable"
        static let conformanceEquatable = "Equatable"
        static let conformanceIdentifiable = "Identifiable"

        static let realDeclarationsSource = """
        import Foundation

        public struct SampleModel<T>: Sendable, Equatable {
            public let id: String
        }

        final class SampleService: Identifiable {
            func executeSample() {
                print("test")
            }
        }

        @MainActor
        public actor SampleWorker: Sendable {}

        enum SampleState: Equatable {}

        protocol SampleProtocol: Sendable {}

        extension SampleModel: Identifiable {}
        """

        static let commentsAndStringsSource = """
        // actor FakeInLineComment {}
        /* protocol FakeInBlockComment {} */
        let str = "struct FakeInString {}"
        let multi = \"\"\"
        class FakeInMultiline {}
        \"\"\"
        public struct LegitimateStruct: Sendable {}
        """
        static let legitimateStructName = "LegitimateStruct"
        static let fakeStruct = "FakeInString"
        static let fakeClass = "FakeInMultiline"
        static let fakeActor = "FakeInLineComment"
        static let fakeProtocol = "FakeInBlockComment"
        static let singleExpectedCount = 1
        static let totalRealCount = 7
    }

    @Test("Извлечение типов, функций, generic-параметров, конформансов и line numbers")
    func testDeclarationsExtraction() {
        let scanner = SwiftASTSymbolScanner()
        let symbols = scanner.scanSymbols(in: TestTokens.realDeclarationsSource, relativeFilePath: TestTokens.sampleFilePath)

        #expect(symbols.count == TestTokens.totalRealCount)

        let structSymbol = symbols.first { $0.kind == .structDecl && $0.name == TestTokens.sampleStructName }
        #expect(structSymbol != nil)
        #expect(structSymbol?.inheritanceTypes == [TestTokens.conformanceSendable, TestTokens.conformanceEquatable])
        #expect(structSymbol?.lineNumber == 3)
        #expect(structSymbol?.formattedSignature == "struct SampleModel: Sendable, Equatable (#L3)")

        let classSymbol = symbols.first { $0.kind == .classDecl && $0.name == TestTokens.sampleClassName }
        #expect(classSymbol != nil)
        #expect(classSymbol?.inheritanceTypes == [TestTokens.conformanceIdentifiable])
        #expect(classSymbol?.lineNumber == 7)

        let funcSymbol = symbols.first { $0.kind == .functionDecl && $0.name == TestTokens.sampleFunctionName }
        #expect(funcSymbol != nil)
        #expect(funcSymbol?.lineNumber == 8)

        let actorSymbol = symbols.first { $0.kind == .actorDecl && $0.name == TestTokens.sampleActorName }
        #expect(actorSymbol != nil)
        #expect(actorSymbol?.inheritanceTypes == [TestTokens.conformanceSendable])
        #expect(actorSymbol?.lineNumber == 14)

        let enumSymbol = symbols.first { $0.kind == .enumDecl && $0.name == TestTokens.sampleEnumName }
        #expect(enumSymbol != nil)

        let protoSymbol = symbols.first { $0.kind == .protocolDecl && $0.name == TestTokens.sampleProtocolName }
        #expect(protoSymbol != nil)

        let extSymbol = symbols.first { $0.kind == .extensionDecl && $0.name == TestTokens.sampleExtensionName }
        #expect(extSymbol != nil)
        #expect(extSymbol?.inheritanceTypes == [TestTokens.conformanceIdentifiable])
    }

    @Test("Игнорирование фальшивых объявлений внутри комментариев и строковых литералов")
    func testIgnoringCommentsAndStrings() {
        let scanner = SwiftASTSymbolScanner()
        let symbols = scanner.scanSymbols(in: TestTokens.commentsAndStringsSource, relativeFilePath: TestTokens.sampleFilePath)

        #expect(symbols.count == TestTokens.singleExpectedCount)
        #expect(symbols.first?.name == TestTokens.legitimateStructName)
        #expect(!symbols.contains(where: { $0.name == TestTokens.fakeStruct }))
        #expect(!symbols.contains(where: { $0.name == TestTokens.fakeClass }))
        #expect(!symbols.contains(where: { $0.name == TestTokens.fakeActor }))
        #expect(!symbols.contains(where: { $0.name == TestTokens.fakeProtocol }))
    }
}
