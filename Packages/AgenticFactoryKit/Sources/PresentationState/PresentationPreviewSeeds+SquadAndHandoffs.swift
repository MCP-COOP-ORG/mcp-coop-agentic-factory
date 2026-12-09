// ABOUTME: PresentationState/PresentationPreviewSeeds+SquadAndHandoffs.swift
// ROLE: Детерминированные демо-данные пресета сессии, живых нанятых агентов, чипов #H-N и плана отряда.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*, файловый ввод-вывод и случайные идентификаторы.
// CONTEXT: Дополняет PresentationPreviewSeeds без превышения потолка строк в файле OrchestrationAndInspector.

package import Domain
import Foundation

package extension PresentationPreviewSeeds {
    private enum SquadPreviewTokens {
        static let coordinatorDisplayName = "Coordinator"
        static let architectDisplayName = "Architect #1"
        static let implementerDisplayName = "Implementer #1"
        static let architectRelativePath = "Packages/AgenticFactoryKit/Sources/PresentationState"
        static let implementerRelativePath = "Packages/AgenticFactoryKit/Sources/PresentationState/OrchestrationStore+Pipeline.swift"
        static let handoffHeadline = "Defined PresentationState squad tree and handoff ports"
        static let rosterID = UUID(uuidString: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa") ?? UUID()
        static let rosterTitle = "PresentationState Squad Tree & Handoffs"
        static let architectObjective = "Design port contracts and tree projection."
        static let implementerObjective = "Implement store extensions and tests."
        static let twoMinutesAgoOffset: TimeInterval = -120
        static let ninetySecondsAgoOffset: TimeInterval = -90
        static let thirtySecondsAgoOffset: TimeInterval = -30
        static let handoffSequenceNumber = 1
        static let sampleAnchorCount = 2
    }

    // MARK: - Нанятые агенты, хэндоффы и план отряда

    static let sampleSessionPreset: SystemHarnessSessionPreset = .defaultPreset

    static let sampleHiredAgents: [AgentInstanceDescriptor] = [
        AgentInstanceDescriptor(
            id: .defaultRoot,
            roleSlug: AgentInstanceID.defaultRootRoleSlug,
            displayName: SquadPreviewTokens.coordinatorDisplayName,
            department: .coordination,
            parentAgentID: nil,
            depth: 0,
            outboundHandoffIDs: [],
            lifecycleState: .working,
            createdAt: referenceTimestamp.addingTimeInterval(SquadPreviewTokens.twoMinutesAgoOffset)
        ),
        AgentInstanceDescriptor(
            id: AgentInstanceID(roleSlug: "architect"),
            roleSlug: "architect",
            displayName: SquadPreviewTokens.architectDisplayName,
            department: .engineering,
            parentAgentID: .defaultRoot,
            depth: 1,
            allowedRelativePaths: [SquadPreviewTokens.architectRelativePath],
            outboundHandoffIDs: [HandoffID(sequenceNumber: SquadPreviewTokens.handoffSequenceNumber)],
            lifecycleState: .standby,
            createdAt: referenceTimestamp.addingTimeInterval(SquadPreviewTokens.ninetySecondsAgoOffset)
        ),
        AgentInstanceDescriptor(
            id: AgentInstanceID(roleSlug: "implementer"),
            roleSlug: "implementer",
            displayName: SquadPreviewTokens.implementerDisplayName,
            department: .engineering,
            parentAgentID: .defaultRoot,
            depth: 1,
            allowedRelativePaths: [SquadPreviewTokens.implementerRelativePath],
            inboundHandoffIDs: [HandoffID(sequenceNumber: SquadPreviewTokens.handoffSequenceNumber)],
            lifecycleState: .working,
            createdAt: referenceTimestamp.addingTimeInterval(SquadPreviewTokens.thirtySecondsAgoOffset)
        )
    ]

    static let sampleHandoffChips: [HandoffChipProjection] = [
        HandoffChipProjection(
            id: HandoffID(sequenceNumber: SquadPreviewTokens.handoffSequenceNumber),
            authorAgentID: AgentInstanceID(roleSlug: "architect"),
            authorRoleSlug: "architect",
            recipientAgentID: AgentInstanceID(roleSlug: "implementer"),
            status: .completed,
            headline: SquadPreviewTokens.handoffHeadline,
            anchorCount: SquadPreviewTokens.sampleAnchorCount,
            openRiskCount: 0,
            createdAt: referenceTimestamp.addingTimeInterval(SquadPreviewTokens.thirtySecondsAgoOffset)
        )
    ]

    static let sampleSquadPlanRoster = SquadPlanRoster(
        id: SquadPreviewTokens.rosterID,
        title: SquadPreviewTokens.rosterTitle,
        members: [
            SquadPlanMemberSpec(
                id: AgentInstanceID(roleSlug: "architect"),
                roleSlug: "architect",
                displayName: SquadPreviewTokens.architectDisplayName,
                department: .engineering,
                parentAgentID: .defaultRoot,
                objectiveSummary: SquadPreviewTokens.architectObjective
            ),
            SquadPlanMemberSpec(
                id: AgentInstanceID(roleSlug: "implementer"),
                roleSlug: "implementer",
                displayName: SquadPreviewTokens.implementerDisplayName,
                department: .engineering,
                parentAgentID: .defaultRoot,
                objectiveSummary: SquadPreviewTokens.implementerObjective,
                allowedRelativePaths: [SquadPreviewTokens.implementerRelativePath]
            )
        ],
        isApprovedByUser: true,
        updatedAt: referenceTimestamp
    )
}
