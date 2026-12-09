// ABOUTME: DesignSystemTests/SquadHandoffsDesignSystemTests.swift
// ROLE: Юнит-тесты EN/RU локализации, символов и accessibility-идентификаторов для отряда агентов и доски хэндоффов.
// BOUNDARIES: Изолированные тесты поверх DesignSystem и Domain без запуска AppKit и файлового I/O.
// CONTEXT: Тестовый сьют DesignSystemTests, проверяющий 100% EN/RU паритет AppStrings.SquadHandoffs и токенов.

@testable import DesignSystem
@testable import Domain
import Foundation
import Testing

@Suite("Squad Handoffs DesignSystem Localization & Tokens")
struct SquadHandoffsDesignSystemTests {
    private static let cyrillicRegex = "\\p{Cyrillic}"

    private func assertBilingualDistinct(
        _ render: (LanguageManager) -> String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let englishManager = LanguageManager(defaultLanguage: .english)
        let russianManager = LanguageManager(defaultLanguage: .russian)
        let englishValue = render(englishManager)
        let russianValue = render(russianManager)

        #expect(!englishValue.isEmpty, sourceLocation: sourceLocation)
        #expect(!russianValue.isEmpty, sourceLocation: sourceLocation)
        #expect(
            englishValue != russianValue,
            "Expected distinct EN and RU strings, got: \(englishValue)",
            sourceLocation: sourceLocation
        )
        #expect(
            russianValue.range(of: Self.cyrillicRegex, options: .regularExpression) != nil,
            "Expected Cyrillic characters in RU string: \(russianValue)",
            sourceLocation: sourceLocation
        )
    }

    @Test
    func `Локализация перечислений HandoffOutcomeStatus, AgentDepartmentKind, AgentLifecycleState и AgentWorkspaceIsolationMode`() {
        for status in HandoffOutcomeStatus.allCases {
            assertBilingualDistinct { AppStrings.SquadHandoffs.handoffOutcomeStatus(status, manager: $0) }
        }
        for department in AgentDepartmentKind.allCases {
            assertBilingualDistinct { AppStrings.SquadHandoffs.departmentTitle(department, manager: $0) }
        }
        for state in AgentLifecycleState.allCases {
            assertBilingualDistinct { AppStrings.SquadHandoffs.lifecycleStateTitle(state, manager: $0) }
        }
        for mode in AgentWorkspaceIsolationMode.allCases {
            assertBilingualDistinct { AppStrings.SquadHandoffs.workspaceIsolationModeTitle(mode, manager: $0) }
        }
    }

    @Test
    func `Локализация чипа и поповера хэндоффа #H-N`() {
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipAuthorLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipRecipientLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipBroadcastRecipient(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipAnchorsCount(3, manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipOpenRisksCount(2, manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipModifiedFilesHeader(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipModifiedFilesCount(4, manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipBodyLoading(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipBodyUnavailable(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipCopyAction(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chipOpenAction(manager: $0) }
    }

    @Test
    func `Локализация Pipeline, Harness, Chat и Diagnostics для отряда и хэндоффов`() {
        assertBilingualDistinct { AppStrings.SquadHandoffs.pipelineEmptySquadTitle(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.pipelineEmptySquadSubtitle(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.pipelineDismissAction(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.pipelineDismissTooltip(manager: $0) }

        assertBilingualDistinct { AppStrings.SquadHandoffs.harnessSessionPresetLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.harnessRootRoleLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.harnessMaxDepthLabel(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.harnessRoleBlueprintsHeader(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.harnessRoleBlueprintsCount(15, manager: $0) }

        assertBilingualDistinct { AppStrings.SquadHandoffs.chatSquadPlanTitle(manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chatSquadPlanStatus(isApproved: true, manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chatSquadPlanStatus(isApproved: false, manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chatSquadPlanMemberCount(5, manager: $0) }
        assertBilingualDistinct { AppStrings.SquadHandoffs.chatWatchdogStallTitle(manager: $0) }
        assertBilingualDistinct {
            AppStrings.SquadHandoffs.chatWatchdogStallMessage(agentName: "swift-engineer", manager: $0)
        }

        assertBilingualDistinct { AppStrings.SquadHandoffs.diagnosticsHandoffsFilter(manager: $0) }
    }

    @Test
    func `Новые символы AppSymbols и идентификаторы AppAccessibilityIDs непусты и уникальны`() {
        let symbols = [
            AppSymbols.handoffEnvelope,
            AppSymbols.dismissAgent,
            AppSymbols.departmentTree,
            AppSymbols.sessionPreset
        ]
        #expect(symbols.allSatisfy { !$0.isEmpty })
        #expect(Set(symbols).count == symbols.count)

        let accessibilityIDs = [
            AppAccessibilityIDs.Orchestration.pipelineAgentTreeNode("coordinator"),
            AppAccessibilityIDs.Orchestration.pipelineAgentDismissButton("swift-engineer"),
            AppAccessibilityIDs.Chat.chatHandoffChip("H-1"),
            AppAccessibilityIDs.Chat.chatHandoffPopover,
            AppAccessibilityIDs.Chat.chatSquadPlanBar,
            AppAccessibilityIDs.Diagnostics.diagnosticsArtifactsHandoffsFilter,
            AppAccessibilityIDs.HarnessDeck.harnessSessionPresetPicker
        ]
        #expect(accessibilityIDs.allSatisfy { !$0.isEmpty })
        #expect(Set(accessibilityIDs).count == accessibilityIDs.count)
    }
}
