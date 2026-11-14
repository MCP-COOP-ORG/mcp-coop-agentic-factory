// ABOUTME: Domain/Entities/InspectorSampleCatalogs.swift
// ROLE: Демонстрационные каталоги записей инспектора (Logs, Changes, Artifacts) без UI-зависимостей.
// BOUNDARIES: Запрещены атрибуты @MainActor, зависимости от SwiftUI/AppKit и моки для тестов.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

// MARK: - Хелпер детерминированных UUID для демо-каталогов

private enum InspectorSampleUUIDGenerator {
    static func makeUUID(prefix: String, decimalIndex: Int) -> UUID {
        let suffix = String(format: "%012d", decimalIndex)
        return UUID(uuidString: "\(prefix)-\(suffix)") ?? UUID()
    }
}

// MARK: - Каталог демонстрационных записей вкладки Logs

package enum AgentLogSampleCatalog {
    package struct SampleLogBlueprint: Sendable, Equatable {
        package let id: UUID
        package let level: AgentLogLevel
        package let actorTag: AgentActorTag

        package init(
            id: UUID,
            level: AgentLogLevel,
            actorTag: AgentActorTag
        ) {
            self.id = id
            self.level = level
            self.actorTag = actorTag
        }
    }

    private static let logPrefix = "10000000-0000-0000-0000"

    private static func logUUID(_ index: Int) -> UUID {
        InspectorSampleUUIDGenerator.makeUUID(prefix: logPrefix, decimalIndex: index)
    }

    package static let firstSuccessID = logUUID(1)
    package static let firstInfoID = logUUID(2)
    package static let firstWarningID = logUUID(3)
    package static let firstErrorID = logUUID(4)
    package static let extra05ID = logUUID(5)
    package static let extra06ID = logUUID(6)
    package static let extra07ID = logUUID(7)
    package static let extra08ID = logUUID(8)
    package static let extra09ID = logUUID(9)
    package static let extra10ID = logUUID(10)
    package static let extra11ID = logUUID(11)
    package static let extra12ID = logUUID(12)
    package static let extra13ID = logUUID(13)
    package static let extra14ID = logUUID(14)

    package static let primarySampleIDs: Set<UUID> = [
        firstSuccessID,
        firstInfoID,
        firstWarningID,
        firstErrorID
    ]

    /// Перемешанный поток из 14 демонстрационных записей с разными ролями агентов.
    package static let blueprints: [SampleLogBlueprint] = [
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

// MARK: - Каталог демонстрационных файлов вкладки Changes

package enum AgentChangeSampleCatalog {
    private static let changePrefix = "20000000-0000-0000-0000"

    private static func changeUUID(_ index: Int) -> UUID {
        InspectorSampleUUIDGenerator.makeUUID(prefix: changePrefix, decimalIndex: index)
    }

    package static let firstAddedID = changeUUID(1)
    package static let firstModifiedID = changeUUID(2)
    package static let firstDeletedID = changeUUID(3)
    package static let extra04ID = changeUUID(4)
    package static let extra05ID = changeUUID(5)
    package static let extra06ID = changeUUID(6)
    package static let extra07ID = changeUUID(7)
    package static let extra08ID = changeUUID(8)
    package static let extra09ID = changeUUID(9)
    package static let extra10ID = changeUUID(10)

    package static let primarySampleIDs: Set<UUID> = [
        firstAddedID,
        firstModifiedID,
        firstDeletedID
    ]

    package static let changesViewsDirectory = "Features/AgentChanges/Views"
    package static let inspectorViewsDirectory = "Features/Inspector/Views"
    package static let themeModelsDirectory = "Core/Theme/Models"
    package static let changesTestsDirectory = "agentic-factoryTests/Features/AgentChanges/ViewModels"

    package static let agentChangesViewFileName = "AgentChangesView.swift"
    package static let directoryCardViewFileName = "AgentChangeDirectoryCardView.swift"
    package static let changedFileRowViewFileName = "AgentChangedFileRowView.swift"
    package static let inspectorViewFileName = "InspectorView.swift"
    package static let deletedChangesInspectorFileName = "ChangesInspectorView.swift"
    package static let inspectorTabScaffoldFileName = "InspectorTabScaffoldView.swift"
    package static let designTokensFileName = "AppDesignTokens.swift"
    package static let accessibilityIDsFileName = "AppAccessibilityIDs.swift"
    package static let changesViewModelTestsFileName = "AgentChangesViewModelTests.swift"
    package static let deletedPlaceholderTestsFileName = "LegacyChangesPlaceholderTests.swift"

    package static let agentChangesViewAddedLines = 64
    package static let directoryCardViewAddedLines = 112
    package static let changedFileRowViewAddedLines = 96
    package static let inspectorViewAddedLines = 18
    package static let inspectorViewDeletedLines = 7
    package static let deletedChangesInspectorLines = 29
    package static let inspectorTabScaffoldAddedLines = 14
    package static let inspectorTabScaffoldDeletedLines = 4
    package static let designTokensAddedLines = 32
    package static let designTokensDeletedLines = 3
    package static let accessibilityIDsAddedLines = 21
    package static let accessibilityIDsDeletedLines = 2
    package static let changesViewModelTestsAddedLines = 148
    package static let deletedPlaceholderTestsLines = 41

    /// Демонстрационный набор из 10 изменённых файлов в директориях проекта.
    package static func makeDefaultFiles() -> [AgentChangedFileItem] {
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

// MARK: - Каталог демонстрационных артефактов вкладки Artifacts

package enum AgentArtifactSampleCatalog {
    private static let artifactPrefix = "00000000-0000-0000-0003"

    private static func artifactUUID(_ index: Int) -> UUID {
        InspectorSampleUUIDGenerator.makeUUID(prefix: artifactPrefix, decimalIndex: index)
    }

    package static let planPrimaryID = artifactUUID(1)
    package static let planSecondaryID = artifactUUID(2)
    package static let walkthroughPrimaryID = artifactUUID(3)
    package static let walkthroughSecondaryID = artifactUUID(4)
    package static let imagePrimaryID = artifactUUID(5)
    package static let imageSecondaryID = artifactUUID(6)
    package static let attachmentPrimaryID = artifactUUID(7)
    package static let attachmentSecondaryID = artifactUUID(8)

    package static let primarySampleIDs: Set<UUID> = [
        planPrimaryID,
        walkthroughPrimaryID,
        imagePrimaryID,
        attachmentPrimaryID
    ]

    package static let planPrimaryFileName = "implementation_plan.md"
    package static let planSecondaryFileName = "inspector_architecture_spec.md"
    package static let walkthroughPrimaryFileName = "walkthrough.md"
    package static let walkthroughSecondaryFileName = "verification_report.md"
    package static let imagePrimaryFileName = "inspector_artifacts_mockup.png"
    package static let imageSecondaryFileName = "warm_graphite_palette_preview.webp"
    package static let attachmentPrimaryFileName = "mcp_server_schema.json"
    package static let attachmentSecondaryFileName = "session_context_snapshot.patch"

    /// Демонстрационный набор из 8 файлов-артефактов (по 2 в каждой категории).
    package static func makeDefaultItems() -> [AgentArtifactItem] {
        [
            AgentArtifactItem(id: planPrimaryID, fileName: planPrimaryFileName, kind: .plan),
            AgentArtifactItem(id: planSecondaryID, fileName: planSecondaryFileName, kind: .plan),
            AgentArtifactItem(id: walkthroughPrimaryID, fileName: walkthroughPrimaryFileName, kind: .walkthrough),
            AgentArtifactItem(id: walkthroughSecondaryID, fileName: walkthroughSecondaryFileName, kind: .walkthrough),
            AgentArtifactItem(id: imagePrimaryID, fileName: imagePrimaryFileName, kind: .image),
            AgentArtifactItem(id: imageSecondaryID, fileName: imageSecondaryFileName, kind: .image),
            AgentArtifactItem(id: attachmentPrimaryID, fileName: attachmentPrimaryFileName, kind: .attachment),
            AgentArtifactItem(id: attachmentSecondaryID, fileName: attachmentSecondaryFileName, kind: .attachment)
        ]
    }
}
