// ABOUTME: FeaturesTests/EvalCasesSettingsAndDiagnosticsUITests.swift
// ROLE: Тесты EN/RU локализации, accessibility-идентификаторов и рендеринга EvalCasesSectionView и DiagnosticsLogsWidget.
// BOUNDARIES: Pure Swift Testing поверх DesignSystem, PresentationState, FeatureSettings и FeatureDiagnostics.
// CONTEXT: Верифицирует UI Golden Dataset в Settings и кнопку пометки в Diagnostics без реального дискового I/O.

import DesignSystem
import Domain
import FeatureDiagnostics
@testable import FeatureSettings
import Foundation
import PresentationState
import Testing

@Suite("EvalCases Settings & Diagnostics UI Tests")
@MainActor
struct EvalCasesSettingsAndDiagnosticsUITests {
    private enum TestTokens {
        static let cyrillicPattern = "[\\u0400-\\u04FF]"
        static let sampleExportPath = "/tmp/golden-cases.jsonl"
    }

    @Test
    func `EvalCases localization strings provide distinct non-empty EN and Cyrillic RU translations`() {
        let en = LanguageManager(defaultLanguage: .english)
        let ru = LanguageManager(defaultLanguage: .russian)

        var pairs: [(String, String)] = [
            (AppStrings.Settings.evalCasesTabTitle(manager: en), AppStrings.Settings.evalCasesTabTitle(manager: ru)),
            (AppStrings.Settings.evalCasesSubtitle(manager: en), AppStrings.Settings.evalCasesSubtitle(manager: ru)),
            (
                AppStrings.Settings.evalCasesAutoCaptureTitle(manager: en),
                AppStrings.Settings.evalCasesAutoCaptureTitle(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesAutoCaptureSubtitle(manager: en),
                AppStrings.Settings.evalCasesAutoCaptureSubtitle(manager: ru)
            ),
            (AppStrings.Settings.evalCasesFilterAll(manager: en), AppStrings.Settings.evalCasesFilterAll(manager: ru)),
            (
                AppStrings.Settings.evalCasesEmptyTitle(manager: en),
                AppStrings.Settings.evalCasesEmptyTitle(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesExportButton(manager: en),
                AppStrings.Settings.evalCasesExportButton(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesClearButton(manager: en),
                AppStrings.Settings.evalCasesClearButton(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesDeleteButton(manager: en),
                AppStrings.Settings.evalCasesDeleteButton(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesFlagForRegressionTooltip(manager: en),
                AppStrings.Settings.evalCasesFlagForRegressionTooltip(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesSavedToRegressionTooltip(manager: en),
                AppStrings.Settings.evalCasesSavedToRegressionTooltip(manager: ru)
            ),
            (
                AppStrings.Settings.evalCasesExportSuccessMessage(TestTokens.sampleExportPath, manager: en),
                AppStrings.Settings.evalCasesExportSuccessMessage(TestTokens.sampleExportPath, manager: ru)
            )
        ]

        for origin in EvalCaseOrigin.allCases {
            pairs.append((
                AppStrings.Settings.evalCasesOriginTitle(origin, manager: en),
                AppStrings.Settings.evalCasesOriginTitle(origin, manager: ru)
            ))
        }

        for (enText, ruText) in pairs {
            #expect(!enText.isEmpty)
            #expect(!ruText.isEmpty)
            #expect(enText != ruText)
            #expect(ruText.range(of: TestTokens.cyrillicPattern, options: .regularExpression) != nil)
        }
    }

    @Test
    func `EvalCases and Diagnostics flag accessibility IDs are deterministic af.* identifiers`() {
        let sampleID = UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee") ?? UUID()
        let ids = [
            AppAccessibilityIDs.Settings.evalCasesTab,
            AppAccessibilityIDs.Settings.evalCasesSection,
            AppAccessibilityIDs.Settings.evalCasesAutoCaptureToggle,
            AppAccessibilityIDs.Settings.evalCasesExportButton,
            AppAccessibilityIDs.Settings.evalCasesClearButton,
            AppAccessibilityIDs.Settings.evalCasesExportBanner,
            AppAccessibilityIDs.Settings.evalCasesFilterChip("all"),
            AppAccessibilityIDs.Settings.evalCaseRow(sampleID),
            AppAccessibilityIDs.Settings.evalCaseDeleteButton(sampleID),
            AppAccessibilityIDs.Settings.diagnosticsFlagEvalButton(sampleID)
        ]

        for identifier in ids {
            #expect(identifier.hasPrefix("af."))
        }
        #expect(Set(ids).count == ids.count)
    }

    @Test
    func `EvalCasesSectionView, SettingsModalWidget evalCases, and DiagnosticsLogsWidget render in Light and Dark themes`(
    ) async {
        let state = WorkbenchStateContainer.previewMock()
        renderFeatureViewInHost(EvalCasesSectionView(), state: state, palette: .light)
        renderFeatureViewInHost(SettingsModalWidget(initialSection: .evalCases), state: state, palette: .warmGraphite)

        let populatedCase = EvalGoldenCase(
            origin: .toolSchemaError,
            metadata: EvalGoldenCaseMetadata(modelIdentifier: "anthropic/claude-sonnet-4", role: .execution),
            promptSummary: "Call write_file with valid JSON arguments",
            toolTrace: [
                EvalToolTraceStep(
                    toolName: "write_file",
                    argumentsSummary: "{invalid}",
                    succeeded: false,
                    errorCode: "E_ARGS"
                )
            ],
            diagnosticSummary: "Invalid tool arguments JSON",
            userNote: "Caught in live session"
        )
        let exportURL = URL(filePath: TestTokens.sampleExportPath)
        var settingsPort = SettingsActionPort.noop
        settingsPort.loadSettings = {
            SettingsSnapshot(autoCaptureEvalCases: true, evalGoldenCases: [populatedCase])
        }
        settingsPort.exportEvalGoldenCasesJSONL = { exportURL }
        let populatedSettingsStore = SettingsStore(port: settingsPort)
        await populatedSettingsStore.load()
        await populatedSettingsStore.exportEvalGoldenCasesJSONL()

        renderFeatureViewInHost(
            EvalCasesSectionView().environment(populatedSettingsStore),
            state: state,
            palette: .warmGraphite
        )

        let log = AgentRuntimeLogRecord(level: .error, actorTag: .defaultRoot, message: "Sample failure log")
        state.diagnostics.appendLog(log)
        _ = await state.diagnostics.flagLogAsEvalCase(log)
        renderFeatureViewInHost(DiagnosticsLogsWidget(), state: state, palette: .light)
        renderFeatureViewInHost(DiagnosticsLogsWidget(), state: state, palette: .warmGraphite)
    }
}
