// ABOUTME: DomainTests/UnifiedAgentAndHandoffModelsTests.swift
// ROLE: Юнит-тесты единой рекурсивной модели AgentInstanceID, AgentInstanceDescriptor, пресета и доски #H-N.
// BOUNDARIES: Чистые Swift Testing тесты без UI, файлового I/O и сетевых вызовов.
// CONTEXT: Проверяет дерево отчётности глубиной 0..2, single-value Codable, хэндофф-конверты и think/decide/execute.

import Domain
import Foundation
import Testing

@Suite("Unified Agent, Recursive Tree & Handoff Blackboard Models")
struct UnifiedAgentAndHandoffModelsTests {
    @Test
    func `AgentInstanceID formats labels, event file names, and rejects legacy abbreviations`() throws {
        let root = AgentInstanceID.defaultRoot
        #expect(root.rawValue == "coordinator-1")
        #expect(root.roleSlug == "coordinator")
        #expect(root.ordinal == 1)
        #expect(root.displayLabel == "Coordinator")
        #expect(root.eventFileName == "events-coordinator-1.jsonl")
        #expect(root.isDefaultRoot == true)

        let analyst = AgentInstanceID(roleSlug: "business_analyst", ordinal: 2)
        #expect(analyst.rawValue == "business_analyst-2")
        #expect(analyst.displayLabel == "Business Analyst #2")
        #expect(analyst.eventFileName == "events-business_analyst-2.jsonl")

        let encoded = try JSONEncoder().encode(analyst)
        let encodedString = String(data: encoded, encoding: .utf8)
        #expect(encodedString == "\"business_analyst-2\"")
        let decoded = try JSONDecoder().decode(AgentInstanceID.self, from: encoded)
        #expect(decoded == analyst)

        #expect(AgentInstanceID(rawValue: "MA") == nil)
        #expect(AgentInstanceID(rawValue: "SA-1") == nil)
        #expect(AgentInstanceID(rawValue: "coordinator-0") == nil)
        #expect(AgentInstanceID(rawValue: "coordinator-01") == nil)
    }

    @Test
    func `AgentInstanceDescriptor models recursive reporting tree across depths 0, 1, and 2`() throws {
        let rootID = AgentInstanceID.defaultRoot
        let architectID = AgentInstanceID(roleSlug: "architect", ordinal: 1)
        let securityID = AgentInstanceID(roleSlug: "security", ordinal: 1)

        let root = AgentInstanceDescriptor(
            id: rootID,
            roleSlug: "coordinator",
            displayName: "Coordinator",
            department: .coordination,
            parentAgentID: nil,
            depth: 0,
            lifecycleState: .working
        )
        let architect = AgentInstanceDescriptor(
            id: architectID,
            roleSlug: "architect",
            displayName: "Architect",
            department: .researchAndDiscovery,
            parentAgentID: rootID,
            depth: 1,
            skillParameters: ["focus": "concurrency"],
            lifecycleState: .working
        )
        let security = AgentInstanceDescriptor(
            id: securityID,
            roleSlug: "security",
            displayName: "Security",
            department: .qaAndAudit,
            parentAgentID: architectID,
            depth: 2,
            isolationMode: .isolatedCoW,
            allowedRelativePaths: ["Packages/AgenticFactoryKit/Sources/EngineSandbox"],
            inboundHandoffIDs: [HandoffID(sequenceNumber: 1)],
            lifecycleState: .standby
        )

        #expect(root.isRoot == true)
        #expect(architect.isRoot == false)
        #expect(architect.parentAgentID == rootID)
        #expect(security.parentAgentID == architectID)
        #expect(security.depth == 2)

        let data = try JSONEncoder().encode([root, architect, security])
        let decoded = try JSONDecoder().decode([AgentInstanceDescriptor].self, from: data)
        #expect(decoded == [root, architect, security])
    }

    @Test
    func `HandoffID, HandoffEnvelope, and HandoffChipProjection round-trip cleanly`() throws {
        let handoffID = try #require(HandoffID(rawValue: "#H-4"))
        #expect(handoffID.rawValue == "H-4")
        #expect(handoffID.displayTag == "#H-4")
        #expect(handoffID.sequenceNumber == 4)
        #expect(HandoffID(rawValue: "H-0") == nil)

        let authorID = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        let verifierID = AgentInstanceID(roleSlug: "reviewer", ordinal: 1)
        let envelope = HandoffEnvelope(
            id: handoffID,
            sessionID: UUID(),
            authorAgentID: authorID,
            authorRoleSlug: "implementer",
            recipientAgentID: verifierID,
            status: .completed,
            headline: "Implemented unified AgentInstanceID and HandoffEnvelope",
            summary: "Replaced legacy tags and added #H-N models.",
            exactAnchors: [
                HandoffExactAnchor(
                    relativePath: "Sources/Domain/ValueObjects/AgentActorTag.swift",
                    startLine: 9,
                    endLine: 45,
                    symbolName: "AgentInstanceID"
                )
            ],
            openRisks: ["Downstream targets require call-site adaptation"],
            modifiedRelativePaths: ["Sources/Domain/ValueObjects/AgentActorTag.swift"]
        )

        let chip = envelope.makeChipProjection()
        #expect(chip.id == handoffID)
        #expect(chip.authorAgentID == authorID)
        #expect(chip.recipientAgentID == verifierID)
        #expect(chip.anchorCount == 1)
        #expect(chip.openRiskCount == 1)

        let encodedEnvelope = try JSONEncoder().encode(envelope)
        let decodedEnvelope = try JSONDecoder().decode(HandoffEnvelope.self, from: encodedEnvelope)
        #expect(decodedEnvelope == envelope)
    }

    @Test
    func `AgentModelModuleKind uses clean think, decide, execute raw values and labels`() {
        #expect(AgentModelModuleKind.thinking.rawValue == "think")
        #expect(AgentModelModuleKind.decision.rawValue == "decide")
        #expect(AgentModelModuleKind.execution.rawValue == "execute")
        #expect(AgentModelModuleKind.thinking.displayLabel == "Think")
        #expect(AgentModelModuleKind.decision.displayLabel == "Decide")
        #expect(AgentModelModuleKind.execution.displayLabel == "Execute")
        #expect(AgentArtifactKind.allCases.contains(.handoff))
    }

    @Test
    func `SystemHarnessSessionPreset defaults to coordinator root role and depth 1`() throws {
        let preset = SystemHarnessSessionPreset.defaultPreset
        #expect(preset.rootRoleSlug == "coordinator")
        #expect(preset.maxDelegationDepth == 1)

        let data = try JSONEncoder().encode(preset)
        let decoded = try JSONDecoder().decode(SystemHarnessSessionPreset.self, from: data)
        #expect(decoded == preset)
    }
}
