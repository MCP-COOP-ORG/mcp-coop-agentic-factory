// ABOUTME: EngineRuntimeTests/SessionHandoffAttributionResolverTests.swift
// ROLE: Модульные тесты резолвера атрибуции файлов диффа к конвертам хэндоффов (#H-N).
// BOUNDARIES: Чистые детерминированные тесты без диска, сети и акторов.
// CONTEXT: Проверяет хронологический порядок #H-N, нормализацию путей, exactAnchors и пустые входы.

import Domain
import EngineRuntime
import Foundation
import Testing

@Suite("SessionHandoffAttributionResolver")
struct SessionHandoffAttributionResolverTests {
    private enum TestTokens {
        static let sessionID = UUID(uuidString: "30000000-0000-4000-8000-000000000001") ?? UUID()
        static let fileA = "Sources/EngineRuntime/Kernel.swift"
        static let fileANonCanonical = "./Sources/EngineRuntime/Sub/../Kernel.swift"
        static let fileAWindowsSlash = "Sources\\EngineRuntime\\Kernel.swift"
        static let fileB = "Sources/Domain/Models.swift"
        static let untrackedFile = "Sources/Unattributed/File.swift"
        static let roleImplementer = "implementer"
        static let roleReviewer = "reviewer"
        static let headlineOne = "Initial kernel pass"
        static let headlineThree = "Fixed concurrency guard"
        static let headlineTwo = "Anchor-only review"
        static let handoffOneSeq = 1
        static let handoffTwoSeq = 2
        static let handoffThreeSeq = 3
        static let anchorStartLine = 42
    }

    private static func makeEnvelope(
        sequence: Int,
        roleSlug: String,
        status: HandoffOutcomeStatus,
        headline: String,
        modifiedPaths: [String] = [],
        anchors: [HandoffExactAnchor] = []
    ) -> HandoffEnvelope {
        HandoffEnvelope(
            id: HandoffID(sequenceNumber: sequence),
            sessionID: TestTokens.sessionID,
            authorAgentID: AgentInstanceID(roleSlug: roleSlug),
            authorRoleSlug: roleSlug,
            status: status,
            headline: headline,
            summary: headline,
            exactAnchors: anchors,
            modifiedRelativePaths: modifiedPaths
        )
    }

    @Test
    func `Связывает несколько #H-N на один файл в хронологическом порядке и нормализует пути`() {
        let resolver = SessionHandoffAttributionResolver()
        let h3 = Self.makeEnvelope(
            sequence: TestTokens.handoffThreeSeq,
            roleSlug: TestTokens.roleReviewer,
            status: .architecturalBlocker,
            headline: TestTokens.headlineThree,
            modifiedPaths: [TestTokens.fileAWindowsSlash]
        )
        let h1 = Self.makeEnvelope(
            sequence: TestTokens.handoffOneSeq,
            roleSlug: TestTokens.roleImplementer,
            status: .completed,
            headline: TestTokens.headlineOne,
            modifiedPaths: [TestTokens.fileA]
        )
        let h2 = Self.makeEnvelope(
            sequence: TestTokens.handoffTwoSeq,
            roleSlug: TestTokens.roleImplementer,
            status: .partial,
            headline: TestTokens.headlineTwo,
            anchors: [HandoffExactAnchor(relativePath: TestTokens.fileB, startLine: TestTokens.anchorStartLine)]
        )

        // Передаём конверты в обратном порядке, чтобы проверить сортировку по #H-N.
        let result = resolver.resolve(
            relativePaths: [TestTokens.fileANonCanonical, TestTokens.fileB, TestTokens.untrackedFile],
            envelopes: [h3, h2, h1]
        )

        let attrA = result[TestTokens.fileA]
        #expect(attrA?.handoffIDs == [
            HandoffID(sequenceNumber: TestTokens.handoffOneSeq),
            HandoffID(sequenceNumber: TestTokens.handoffThreeSeq)
        ])
        #expect(attrA?.authorRoleSlugs == [TestTokens.roleImplementer, TestTokens.roleReviewer])
        #expect(attrA?.latestStatus == .architecturalBlocker)
        #expect(attrA?.latestHeadline == TestTokens.headlineThree)

        let attrB = result[TestTokens.fileB]
        #expect(attrB?.handoffIDs == [HandoffID(sequenceNumber: TestTokens.handoffTwoSeq)])
        #expect(attrB?.authorRoleSlugs == [TestTokens.roleImplementer])
        #expect(attrB?.latestStatus == .partial)
        #expect(result[TestTokens.untrackedFile] == nil)
    }

    @Test
    func `Возвращает пустой словарь при пустых путях или отсутствии хэндоффов`() {
        let resolver = SessionHandoffAttributionResolver()
        let h1 = Self.makeEnvelope(
            sequence: TestTokens.handoffOneSeq,
            roleSlug: TestTokens.roleImplementer,
            status: .completed,
            headline: TestTokens.headlineOne,
            modifiedPaths: [TestTokens.fileA]
        )

        #expect(resolver.resolve(relativePaths: [], envelopes: [h1]).isEmpty)
        #expect(resolver.resolve(relativePaths: [TestTokens.fileA], envelopes: []).isEmpty)
    }
}
