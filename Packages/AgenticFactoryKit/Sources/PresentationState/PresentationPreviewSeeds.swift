// ABOUTME: PresentationState/PresentationPreviewSeeds.swift
// ROLE: Демонстрационные статические данные и фабрики для превью SwiftUI и Smoke-тестов сторов PresentationState.
// BOUNDARIES: Запрещены зависимости от Engine* и боевых сетевых соединений; содержит только чистые in-memory DTO.
// CONTEXT: Обеспечивает готовые образцы состояния для изолированных SwiftUI #Preview и модульных тестов без бэкенда.

package import Domain
package import Foundation

/// Единый источник детерминированных идентификаторов и демо-сущностей для `.previewMock` сторов.
package enum PresentationPreviewSeeds {
    private enum Metrics {
        static let referenceEpochSeconds: TimeInterval = 1_763_200_000
        static let oneMinuteAgoOffset: TimeInterval = -60
        static let twoMinutesAgoOffset: TimeInterval = -120
        static let fiveMinutesAgoOffset: TimeInterval = -300
        static let fifteenMinutesAgoOffset: TimeInterval = -900
        static let thirtyMinutesAgoOffset: TimeInterval = -1800
        static let oneHourAgoOffset: TimeInterval = -3600
        static let twelveHoursAgoOffset: TimeInterval = -43200
        static let twentyFourHoursAgoOffset: TimeInterval = -86400
        static let sampleTurnDurationMilliseconds = 1420
    }

    package static let referenceTimestamp = Date(timeIntervalSince1970: Metrics.referenceEpochSeconds)

    // MARK: - Детерминированные идентификаторы

    package static let primaryProjectID = UUID(uuidString: "11111111-1111-4111-8111-111111111101") ?? UUID()
    package static let secondaryProjectID = UUID(uuidString: "11111111-1111-4111-8111-111111111102") ?? UUID()

    package static let projectSessionID = UUID(uuidString: "22222222-2222-4222-8222-222222222201") ?? UUID()
    package static let scratchSessionID = UUID(uuidString: "22222222-2222-4222-8222-222222222202") ?? UUID()
    package static let archivedSessionID = UUID(uuidString: "22222222-2222-4222-8222-222222222203") ?? UUID()

    package static let thinkingModelID = UUID(uuidString: "33333333-3333-4333-8333-333333333301") ?? UUID()
    package static let decisionModelID = UUID(uuidString: "33333333-3333-4333-8333-333333333302") ?? UUID()
    package static let executionModelID = UUID(uuidString: "33333333-3333-4333-8333-333333333303") ?? UUID()

    package static let sampleUserMessageID = UUID(uuidString: "44444444-4444-4444-8444-444444444401") ?? UUID()
    package static let sampleAgentMessageID = UUID(uuidString: "44444444-4444-4444-8444-444444444402") ?? UUID()

    private enum PreviewPathTokens {
        static let primaryProjectPath = "/Users/preview/Projects/agentic-factory"
        static let secondaryProjectPath = "/Users/preview/Projects/mcp-sdk"
        static let scratchRootPrefix = "/Users/preview/.mcp-coop/scratch/"
        static let attachmentPath = "/Users/preview/Projects/agentic-factory/README.md"
        static let attachmentFileName = "README.md"
        static let primaryProjectName = "agentic-factory"
        static let secondaryProjectName = "mcp-sdk"
        static let projectSessionTitle = "Modular Phase 3A State Stores"
        static let scratchSessionTitle = "Quick Swift 6 Concurrency Check"
        static let archivedSessionTitle = "Legacy Sidebar Audit"
        static let thinkingModelTitle = "Claude Opus 4.5"
        static let thinkingModelIdentifier = "anthropic/claude-opus-4.5"
        static let decisionModelTitle = "Gemini Decision 1"
        static let decisionModelIdentifier = "gemini-decision-1"
        static let executionModelTitle = "Claude Sonnet 4.5"
        static let executionModelIdentifier = "anthropic/claude-sonnet-4.5"
        static let userPromptSample = "Design isolated @Observable stores for Phase 3A."
        static let agentReplySample = "Prepared decoupled stores with Struct Witness action ports and preview mocks."
        static let planSlashID = "sys:plan"
        static let planSlashTitle = "Architecture Plan"
        static let planSlashSymbol = "map"
        static let planSlashSummary = "Analyze workspace in read-only mode and produce a structured plan."
        static let grillSlashID = "sys:grill-me"
        static let grillSlashTitle = "Grill Requirements"
        static let grillSlashSymbol = "questionmark.bubble"
        static let grillSlashSummary = "Clarify ambiguous design trade-offs via interactive cards."
        static let compactSlashID = "sys:compact"
        static let compactSlashTitle = "Compact Context"
        static let compactSlashSymbol = "arrow.down.right.and.arrow.up.left"
        static let compactSlashSummary = "Summarize older conversation turns while preserving cache prefix."
        static let fileMentionID = "file:Package.swift"
        static let fileMentionPath = "Packages/AgenticFactoryKit/Package.swift"
        static let fileMentionTitle = "Package.swift"
        static let gitDiffMentionID = "git:working-diff"
        static let gitDiffMentionTitle = "Working Tree Diff"
    }

    // MARK: - Модели и IDE

    package static let sampleModels: [LLMModelDescriptor] = [
        LLMModelDescriptor(
            id: thinkingModelID,
            title: PreviewPathTokens.thinkingModelTitle,
            provider: LLMProviderPreset.openRouter.rawValue,
            modelIdentifier: PreviewPathTokens.thinkingModelIdentifier,
            recommendedTag: .thinking,
            isDefault: true,
            createdAt: referenceTimestamp,
            updatedAt: referenceTimestamp
        ),
        LLMModelDescriptor(
            id: decisionModelID,
            title: PreviewPathTokens.decisionModelTitle,
            provider: LLMProviderPreset.googleGemini.rawValue,
            modelIdentifier: PreviewPathTokens.decisionModelIdentifier,
            recommendedTag: .decision,
            isDefault: false,
            createdAt: referenceTimestamp,
            updatedAt: referenceTimestamp
        ),
        LLMModelDescriptor(
            id: executionModelID,
            title: PreviewPathTokens.executionModelTitle,
            provider: LLMProviderPreset.openRouter.rawValue,
            modelIdentifier: PreviewPathTokens.executionModelIdentifier,
            recommendedTag: .execution,
            isDefault: false,
            createdAt: referenceTimestamp,
            updatedAt: referenceTimestamp
        )
    ]

    package static let sampleModelCatalog = LLMModelCatalogConfiguration(
        models: sampleModels,
        moduleChainsByAgent: [
            AgentActorTag.defaultRoot.code: [
                AgentModelModuleKind.thinking.rawValue: [thinkingModelID],
                AgentModelModuleKind.decision.rawValue: [decisionModelID],
                AgentModelModuleKind.execution.rawValue: [executionModelID]
            ]
        ]
    )

    package static let sampleInstalledIDEs: [ExternalIDESelection] = [
        ExternalIDESelection(knownIDE: .xcode),
        ExternalIDESelection(knownIDE: .cursor)
    ]

    // MARK: - Проекты и сессии

    package static let sampleProjects: [ProjectResourceConfig] = [
        ProjectResourceConfig(
            id: primaryProjectID,
            name: PreviewPathTokens.primaryProjectName,
            rootDirectoryURL: URL(fileURLWithPath: PreviewPathTokens.primaryProjectPath, isDirectory: true),
            isTrusted: true,
            updatedAt: referenceTimestamp
        ),
        ProjectResourceConfig(
            id: secondaryProjectID,
            name: PreviewPathTokens.secondaryProjectName,
            rootDirectoryURL: URL(fileURLWithPath: PreviewPathTokens.secondaryProjectPath, isDirectory: true),
            isTrusted: false,
            updatedAt: referenceTimestamp.addingTimeInterval(Metrics.oneHourAgoOffset)
        )
    ]

    package static func makeScratchAuthority(sessionID: UUID) -> WorkspaceAuthority {
        WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: URL(
                fileURLWithPath: PreviewPathTokens.scratchRootPrefix + sessionID.uuidString,
                isDirectory: true
            )
        )
    }

    package static func makeProjectAuthority(sessionID: UUID, project: ProjectResourceConfig) -> WorkspaceAuthority {
        WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: project.rootDirectoryPath),
            rootDirectoryURL: URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true),
            isWorkspaceTrusted: project.isTrusted
        )
    }

    package static let sampleSessions: [AgentSessionManifest] = [
        AgentSessionManifest(
            sessionID: projectSessionID,
            title: PreviewPathTokens.projectSessionTitle,
            createdAt: referenceTimestamp.addingTimeInterval(Metrics.thirtyMinutesAgoOffset),
            updatedAt: referenceTimestamp,
            authority: makeProjectAuthority(sessionID: projectSessionID, project: sampleProjects[0]),
            projectID: primaryProjectID,
            isPinned: true
        ),
        AgentSessionManifest(
            sessionID: scratchSessionID,
            title: PreviewPathTokens.scratchSessionTitle,
            createdAt: referenceTimestamp.addingTimeInterval(Metrics.fifteenMinutesAgoOffset),
            updatedAt: referenceTimestamp.addingTimeInterval(Metrics.fiveMinutesAgoOffset),
            authority: makeScratchAuthority(sessionID: scratchSessionID)
        ),
        AgentSessionManifest(
            sessionID: archivedSessionID,
            title: PreviewPathTokens.archivedSessionTitle,
            createdAt: referenceTimestamp.addingTimeInterval(Metrics.twentyFourHoursAgoOffset),
            updatedAt: referenceTimestamp.addingTimeInterval(Metrics.twelveHoursAgoOffset),
            authority: makeScratchAuthority(sessionID: archivedSessionID),
            isArchived: true
        )
    ]

    // MARK: - Таймлайн диалога и автодополнение инпута

    package static let sampleMessages: [ConversationMessage] = [
        ConversationMessage(
            id: sampleUserMessageID,
            role: .user,
            text: PreviewPathTokens.userPromptSample,
            timestamp: referenceTimestamp.addingTimeInterval(Metrics.twoMinutesAgoOffset),
            deliveryStatus: .completed
        ),
        ConversationMessage(
            id: sampleAgentMessageID,
            role: .agent,
            text: PreviewPathTokens.agentReplySample,
            timestamp: referenceTimestamp.addingTimeInterval(Metrics.oneMinuteAgoOffset),
            totalWorkedDurationMilliseconds: Metrics.sampleTurnDurationMilliseconds
        )
    ]

    package static let sampleEvents: [AgentSessionEvent] = [
        AgentSessionEvent(
            id: sampleUserMessageID,
            sessionID: projectSessionID,
            actorTag: .defaultRoot,
            timestamp: referenceTimestamp.addingTimeInterval(Metrics.twoMinutesAgoOffset),
            payload: .userPromptSubmitted(promptPreview: PreviewPathTokens.userPromptSample, blobReference: nil)
        ),
        AgentSessionEvent(
            id: sampleAgentMessageID,
            sessionID: projectSessionID,
            actorTag: .defaultRoot,
            timestamp: referenceTimestamp.addingTimeInterval(Metrics.oneMinuteAgoOffset),
            payload: .agentResponseEmitted(
                responsePreview: PreviewPathTokens.agentReplySample,
                blobReference: nil,
                totalDurationMilliseconds: Metrics.sampleTurnDurationMilliseconds
            )
        )
    ]

    package static let sampleSlashCommands: [SlashCommandDescriptor] = [
        SlashCommandDescriptor(
            id: PreviewPathTokens.planSlashID,
            slug: BuiltInSlashCommandKind.plan.rawValue,
            title: PreviewPathTokens.planSlashTitle,
            source: .systemHarness(.plan),
            symbolName: PreviewPathTokens.planSlashSymbol,
            summary: PreviewPathTokens.planSlashSummary,
            executionStyle: .workflowDirective,
            lifecycleMode: .stickyReadOnly,
            blocksMutatingTools: true
        ),
        SlashCommandDescriptor(
            id: PreviewPathTokens.grillSlashID,
            slug: BuiltInSlashCommandKind.grillMe.rawValue,
            title: PreviewPathTokens.grillSlashTitle,
            source: .systemHarness(.grillMe),
            symbolName: PreviewPathTokens.grillSlashSymbol,
            summary: PreviewPathTokens.grillSlashSummary,
            executionStyle: .workflowDirective
        ),
        SlashCommandDescriptor(
            id: PreviewPathTokens.compactSlashID,
            slug: BuiltInSlashCommandKind.compact.rawValue,
            title: PreviewPathTokens.compactSlashTitle,
            source: .systemHarness(.compact),
            symbolName: PreviewPathTokens.compactSlashSymbol,
            summary: PreviewPathTokens.compactSlashSummary,
            executionStyle: .kernelAction
        )
    ]

    package static let sampleAtMentions: [AtMentionCandidateDescriptor] = [
        AtMentionCandidateDescriptor(
            id: PreviewPathTokens.fileMentionID,
            category: .filesAndFolders,
            badge: .file,
            insertionToken: PreviewPathTokens.fileMentionPath,
            title: PreviewPathTokens.fileMentionTitle,
            subtitle: PreviewPathTokens.fileMentionPath,
            target: .workspaceFile(relativePath: PreviewPathTokens.fileMentionPath),
            isPrioritySessionItem: true
        ),
        AtMentionCandidateDescriptor(
            id: PreviewPathTokens.gitDiffMentionID,
            category: .git,
            badge: .git,
            insertionToken: AtMentionTokens.gitDiffTokenBody,
            title: PreviewPathTokens.gitDiffMentionTitle,
            target: .gitWorkingDiff
        )
    ]

    package static let sampleAttachmentURL = URL(fileURLWithPath: PreviewPathTokens.attachmentPath)
    package static let sampleAttachmentFileName = PreviewPathTokens.attachmentFileName
}
