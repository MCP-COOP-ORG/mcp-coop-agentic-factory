//
//  InspectorSampleCatalogs.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные каталоги демонстрационных записей вкладок инспектора (Logs / Changes / Artifacts) без зависимостей от UI и ViewModel (SRP / DRY / Zero Magic)
//

import Foundation

// MARK: - Каталог демонстрационных записей вкладки Logs (14 перемешанных логов)

public enum AgentLogSampleCatalog {
    public struct SampleLogBlueprint: Sendable, Equatable {
        public let id: UUID
        public let level: AgentLogLevel
        public let actorTag: AgentActorTag

        nonisolated public init(
            id: UUID,
            level: AgentLogLevel,
            actorTag: AgentActorTag
        ) {
            self.id = id
            self.level = level
            self.actorTag = actorTag
        }
    }

    nonisolated public static let firstSuccessID = UUID(uuidString: "10000000-0000-0000-0000-000000000001") ?? UUID()
    nonisolated public static let firstInfoID = UUID(uuidString: "10000000-0000-0000-0000-000000000002") ?? UUID()
    nonisolated public static let firstWarningID = UUID(uuidString: "10000000-0000-0000-0000-000000000003") ?? UUID()
    nonisolated public static let firstErrorID = UUID(uuidString: "10000000-0000-0000-0000-000000000004") ?? UUID()
    nonisolated public static let extra05ID = UUID(uuidString: "10000000-0000-0000-0000-000000000005") ?? UUID()
    nonisolated public static let extra06ID = UUID(uuidString: "10000000-0000-0000-0000-000000000006") ?? UUID()
    nonisolated public static let extra07ID = UUID(uuidString: "10000000-0000-0000-0000-000000000007") ?? UUID()
    nonisolated public static let extra08ID = UUID(uuidString: "10000000-0000-0000-0000-000000000008") ?? UUID()
    nonisolated public static let extra09ID = UUID(uuidString: "10000000-0000-0000-0000-000000000009") ?? UUID()
    nonisolated public static let extra10ID = UUID(uuidString: "10000000-0000-0000-0000-000000000010") ?? UUID()
    nonisolated public static let extra11ID = UUID(uuidString: "10000000-0000-0000-0000-000000000011") ?? UUID()
    nonisolated public static let extra12ID = UUID(uuidString: "10000000-0000-0000-0000-000000000012") ?? UUID()
    nonisolated public static let extra13ID = UUID(uuidString: "10000000-0000-0000-0000-000000000013") ?? UUID()
    nonisolated public static let extra14ID = UUID(uuidString: "10000000-0000-0000-0000-000000000014") ?? UUID()

    nonisolated public static let primarySampleIDs: Set<UUID> = [
        firstSuccessID,
        firstInfoID,
        firstWarningID,
        firstErrorID
    ]

    /// Перемешанный поток из 14 демонстрационных записей (4 базовых + 10 дополнительных) с разными ролями `[MA]` и `[SA-1..4]`.
    nonisolated public static let blueprints: [SampleLogBlueprint] = [
        SampleLogBlueprint(id: firstInfoID, level: .info, actorTag: .mainAgent),
        SampleLogBlueprint(id: firstSuccessID, level: .success, actorTag: .subAgent(index: 1)),
        SampleLogBlueprint(id: firstWarningID, level: .warning, actorTag: .subAgent(index: 2)),
        SampleLogBlueprint(id: extra05ID, level: .info, actorTag: .subAgent(index: 1)),
        SampleLogBlueprint(id: firstErrorID, level: .error, actorTag: .subAgent(index: 3)),
        SampleLogBlueprint(id: extra06ID, level: .success, actorTag: .mainAgent),
        SampleLogBlueprint(id: extra07ID, level: .warning, actorTag: .subAgent(index: 1)),
        SampleLogBlueprint(id: extra08ID, level: .info, actorTag: .subAgent(index: 4)),
        SampleLogBlueprint(id: extra09ID, level: .success, actorTag: .subAgent(index: 2)),
        SampleLogBlueprint(id: extra10ID, level: .error, actorTag: .mainAgent),
        SampleLogBlueprint(id: extra11ID, level: .info, actorTag: .subAgent(index: 3)),
        SampleLogBlueprint(id: extra12ID, level: .warning, actorTag: .mainAgent),
        SampleLogBlueprint(id: extra13ID, level: .success, actorTag: .subAgent(index: 4)),
        SampleLogBlueprint(id: extra14ID, level: .error, actorTag: .subAgent(index: 2))
    ]
}

// MARK: - Каталог демонстрационных файлов вкладки Changes (10 файлов в 4 папках рабочей области)

public enum AgentChangeSampleCatalog {
    nonisolated public static let firstAddedID = UUID(uuidString: "20000000-0000-0000-0000-000000000001") ?? UUID()
    nonisolated public static let firstModifiedID = UUID(uuidString: "20000000-0000-0000-0000-000000000002") ?? UUID()
    nonisolated public static let firstDeletedID = UUID(uuidString: "20000000-0000-0000-0000-000000000003") ?? UUID()
    nonisolated public static let extra04ID = UUID(uuidString: "20000000-0000-0000-0000-000000000004") ?? UUID()
    nonisolated public static let extra05ID = UUID(uuidString: "20000000-0000-0000-0000-000000000005") ?? UUID()
    nonisolated public static let extra06ID = UUID(uuidString: "20000000-0000-0000-0000-000000000006") ?? UUID()
    nonisolated public static let extra07ID = UUID(uuidString: "20000000-0000-0000-0000-000000000007") ?? UUID()
    nonisolated public static let extra08ID = UUID(uuidString: "20000000-0000-0000-0000-000000000008") ?? UUID()
    nonisolated public static let extra09ID = UUID(uuidString: "20000000-0000-0000-0000-000000000009") ?? UUID()
    nonisolated public static let extra10ID = UUID(uuidString: "20000000-0000-0000-0000-000000000010") ?? UUID()

    nonisolated public static let primarySampleIDs: Set<UUID> = [
        firstAddedID,
        firstModifiedID,
        firstDeletedID
    ]

    nonisolated public static let changesViewsDirectory = "Features/AgentChanges/Views"
    nonisolated public static let inspectorViewsDirectory = "Features/Inspector/Views"
    nonisolated public static let themeModelsDirectory = "Core/Theme/Models"
    nonisolated public static let changesTestsDirectory = "agentic-factoryTests/Features/AgentChanges/ViewModels"

    nonisolated public static let agentChangesViewFileName = "AgentChangesView.swift"
    nonisolated public static let directoryCardViewFileName = "AgentChangeDirectoryCardView.swift"
    nonisolated public static let changedFileRowViewFileName = "AgentChangedFileRowView.swift"
    nonisolated public static let inspectorViewFileName = "InspectorView.swift"
    nonisolated public static let deletedChangesInspectorFileName = "ChangesInspectorView.swift"
    nonisolated public static let inspectorTabScaffoldFileName = "InspectorTabScaffoldView.swift"
    nonisolated public static let designTokensFileName = "AppDesignTokens.swift"
    nonisolated public static let accessibilityIDsFileName = "AppAccessibilityIDs.swift"
    nonisolated public static let changesViewModelTestsFileName = "AgentChangesViewModelTests.swift"
    nonisolated public static let deletedPlaceholderTestsFileName = "LegacyChangesPlaceholderTests.swift"

    nonisolated public static let agentChangesViewAddedLines = 64
    nonisolated public static let directoryCardViewAddedLines = 112
    nonisolated public static let changedFileRowViewAddedLines = 96
    nonisolated public static let inspectorViewAddedLines = 18
    nonisolated public static let inspectorViewDeletedLines = 7
    nonisolated public static let deletedChangesInspectorLines = 29
    nonisolated public static let inspectorTabScaffoldAddedLines = 14
    nonisolated public static let inspectorTabScaffoldDeletedLines = 4
    nonisolated public static let designTokensAddedLines = 32
    nonisolated public static let designTokensDeletedLines = 3
    nonisolated public static let accessibilityIDsAddedLines = 21
    nonisolated public static let accessibilityIDsDeletedLines = 2
    nonisolated public static let changesViewModelTestsAddedLines = 148
    nonisolated public static let deletedPlaceholderTestsLines = 41

    /// Возвращает демонстрационный набор из 10 изменённых файлов в 4 реальных папках проекта.
    @MainActor public static func makeDefaultFiles() -> [AgentChangedFileItem] {
        [
            AgentChangedFileItem(
                id: firstAddedID,
                directoryPath: changesViewsDirectory,
                fileName: agentChangesViewFileName,
                kind: .added,
                addedLines: agentChangesViewAddedLines
            ),
            AgentChangedFileItem(
                id: extra04ID,
                directoryPath: changesViewsDirectory,
                fileName: directoryCardViewFileName,
                kind: .added,
                addedLines: directoryCardViewAddedLines
            ),
            AgentChangedFileItem(
                id: extra05ID,
                directoryPath: changesViewsDirectory,
                fileName: changedFileRowViewFileName,
                kind: .added,
                addedLines: changedFileRowViewAddedLines
            ),
            AgentChangedFileItem(
                id: firstModifiedID,
                directoryPath: inspectorViewsDirectory,
                fileName: inspectorViewFileName,
                kind: .modified,
                addedLines: inspectorViewAddedLines,
                deletedLines: inspectorViewDeletedLines
            ),
            AgentChangedFileItem(
                id: firstDeletedID,
                directoryPath: inspectorViewsDirectory,
                fileName: deletedChangesInspectorFileName,
                kind: .deleted,
                deletedLines: deletedChangesInspectorLines
            ),
            AgentChangedFileItem(
                id: extra06ID,
                directoryPath: inspectorViewsDirectory,
                fileName: inspectorTabScaffoldFileName,
                kind: .modified,
                addedLines: inspectorTabScaffoldAddedLines,
                deletedLines: inspectorTabScaffoldDeletedLines
            ),
            AgentChangedFileItem(
                id: extra07ID,
                directoryPath: themeModelsDirectory,
                fileName: designTokensFileName,
                kind: .modified,
                addedLines: designTokensAddedLines,
                deletedLines: designTokensDeletedLines
            ),
            AgentChangedFileItem(
                id: extra08ID,
                directoryPath: themeModelsDirectory,
                fileName: accessibilityIDsFileName,
                kind: .modified,
                addedLines: accessibilityIDsAddedLines,
                deletedLines: accessibilityIDsDeletedLines
            ),
            AgentChangedFileItem(
                id: extra09ID,
                directoryPath: changesTestsDirectory,
                fileName: changesViewModelTestsFileName,
                kind: .added,
                addedLines: changesViewModelTestsAddedLines
            ),
            AgentChangedFileItem(
                id: extra10ID,
                directoryPath: changesTestsDirectory,
                fileName: deletedPlaceholderTestsFileName,
                kind: .deleted,
                deletedLines: deletedPlaceholderTestsLines
            )
        ]
    }
}

// MARK: - Каталог демонстрационных артефактов вкладки Artifacts (8 файлов по всем 4 категориям)

public enum AgentArtifactSampleCatalog {
    nonisolated public static let planPrimaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000001") ?? UUID()
    nonisolated public static let planSecondaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000002") ?? UUID()
    nonisolated public static let walkthroughPrimaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000003") ?? UUID()
    nonisolated public static let walkthroughSecondaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000004") ?? UUID()
    nonisolated public static let imagePrimaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000005") ?? UUID()
    nonisolated public static let imageSecondaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000006") ?? UUID()
    nonisolated public static let attachmentPrimaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000007") ?? UUID()
    nonisolated public static let attachmentSecondaryID = UUID(uuidString: "00000000-0000-0000-0003-000000000008") ?? UUID()

    nonisolated public static let primarySampleIDs: Set<UUID> = [
        planPrimaryID,
        walkthroughPrimaryID,
        imagePrimaryID,
        attachmentPrimaryID
    ]

    nonisolated public static let planPrimaryFileName = "implementation_plan.md"
    nonisolated public static let planSecondaryFileName = "inspector_architecture_spec.md"
    nonisolated public static let walkthroughPrimaryFileName = "walkthrough.md"
    nonisolated public static let walkthroughSecondaryFileName = "verification_report.md"
    nonisolated public static let imagePrimaryFileName = "inspector_artifacts_mockup.png"
    nonisolated public static let imageSecondaryFileName = "warm_graphite_palette_preview.webp"
    nonisolated public static let attachmentPrimaryFileName = "mcp_server_schema.json"
    nonisolated public static let attachmentSecondaryFileName = "session_context_snapshot.patch"

    /// Возвращает демонстрационный набор из 8 файлов-артефактов (по 2 в каждой из 4 категорий).
    @MainActor public static func makeDefaultItems() -> [AgentArtifactItem] {
        [
            AgentArtifactItem(
                id: planPrimaryID,
                fileName: planPrimaryFileName,
                kind: .plan
            ),
            AgentArtifactItem(
                id: planSecondaryID,
                fileName: planSecondaryFileName,
                kind: .plan
            ),
            AgentArtifactItem(
                id: walkthroughPrimaryID,
                fileName: walkthroughPrimaryFileName,
                kind: .walkthrough
            ),
            AgentArtifactItem(
                id: walkthroughSecondaryID,
                fileName: walkthroughSecondaryFileName,
                kind: .walkthrough
            ),
            AgentArtifactItem(
                id: imagePrimaryID,
                fileName: imagePrimaryFileName,
                kind: .image
            ),
            AgentArtifactItem(
                id: imageSecondaryID,
                fileName: imageSecondaryFileName,
                kind: .image
            ),
            AgentArtifactItem(
                id: attachmentPrimaryID,
                fileName: attachmentPrimaryFileName,
                kind: .attachment
            ),
            AgentArtifactItem(
                id: attachmentSecondaryID,
                fileName: attachmentSecondaryFileName,
                kind: .attachment
            )
        ]
    }
}
