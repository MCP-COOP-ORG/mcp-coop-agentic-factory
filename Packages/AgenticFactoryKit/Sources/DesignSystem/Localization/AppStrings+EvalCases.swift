// ABOUTME: DesignSystem/Localization/AppStrings+EvalCases.swift
// ROLE: Типизированная EN/RU локализация раздела Eval Cases в настройках и кнопки пометки логов в диагностике.
// BOUNDARIES: Чистые обёртки над AppStrings.tr / trFormat поверх Bundle.module; без логики рантайма.
// CONTEXT: Локализует EvalCasesSectionView, фильтры EvalCaseOrigin, экспорт JSONL и кнопку регрессии в DiagnosticsLogsWidget.

package import Domain
import Foundation

package extension AppStrings.Settings {
    private enum EvalCaseKeys {
        static let tabTitle = "settings.evalCases.title"
        static let subtitle = "settings.evalCases.subtitle"
        static let autoCaptureTitle = "settings.evalCases.autoCapture.title"
        static let autoCaptureSubtitle = "settings.evalCases.autoCapture.subtitle"
        static let filterAll = "settings.evalCases.filter.all"
        static let originUndo = "settings.evalCases.origin.undo"
        static let originLoop = "settings.evalCases.origin.foremanLoop"
        static let originToolError = "settings.evalCases.origin.toolSchemaError"
        static let originManual = "settings.evalCases.origin.manual"
        static let emptyTitle = "settings.evalCases.empty.title"
        static let emptySubtitle = "settings.evalCases.empty.subtitle"
        static let filteredEmptyTitle = "settings.evalCases.filteredEmpty.title"
        static let labelPrompt = "settings.evalCases.label.prompt"
        static let labelDiagnostic = "settings.evalCases.label.diagnostic"
        static let labelToolTrace = "settings.evalCases.label.toolTrace"
        static let labelNote = "settings.evalCases.label.note"
        static let exportButton = "settings.evalCases.button.export"
        static let clearButton = "settings.evalCases.button.clear"
        static let deleteButton = "settings.evalCases.button.delete"
        static let detailsToggle = "settings.evalCases.detailsToggle"
        static let flagForRegression = "diagnostics.evalCases.flagForRegression"
        static let savedToRegression = "diagnostics.evalCases.savedToRegression"
        static let exportSuccessTitle = "settings.evalCases.export.successTitle"
        static let exportSuccessMessageFormat = "settings.evalCases.export.successMessageFormat"
    }

    static func evalCasesTabTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.tabTitle, manager: manager)
    }

    static func evalCasesSubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.subtitle, manager: manager)
    }

    static func evalCasesAutoCaptureTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.autoCaptureTitle, manager: manager)
    }

    static func evalCasesAutoCaptureSubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.autoCaptureSubtitle, manager: manager)
    }

    static func evalCasesFilterAll(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.filterAll, manager: manager)
    }

    static func evalCasesOriginTitle(_ origin: EvalCaseOrigin, manager: LanguageManager? = nil) -> String {
        switch origin {
        case .undo: AppStrings.tr(EvalCaseKeys.originUndo, manager: manager)
        case .foremanLoop: AppStrings.tr(EvalCaseKeys.originLoop, manager: manager)
        case .toolSchemaError: AppStrings.tr(EvalCaseKeys.originToolError, manager: manager)
        case .manual: AppStrings.tr(EvalCaseKeys.originManual, manager: manager)
        }
    }

    static func evalCasesEmptyTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.emptyTitle, manager: manager)
    }

    static func evalCasesEmptySubtitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.emptySubtitle, manager: manager)
    }

    static func evalCasesFilteredEmptyTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.filteredEmptyTitle, manager: manager)
    }

    static func evalCasesLabelPrompt(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.labelPrompt, manager: manager)
    }

    static func evalCasesLabelDiagnostic(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.labelDiagnostic, manager: manager)
    }

    static func evalCasesLabelToolTrace(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.labelToolTrace, manager: manager)
    }

    static func evalCasesLabelNote(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.labelNote, manager: manager)
    }

    static func evalCasesExportButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.exportButton, manager: manager)
    }

    static func evalCasesClearButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.clearButton, manager: manager)
    }

    static func evalCasesDeleteButton(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.deleteButton, manager: manager)
    }

    static func evalCasesDetailsToggle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.detailsToggle, manager: manager)
    }

    static func evalCasesFlagForRegressionTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.flagForRegression, manager: manager)
    }

    static func evalCasesSavedToRegressionTooltip(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.savedToRegression, manager: manager)
    }

    static func evalCasesExportSuccessTitle(manager: LanguageManager? = nil) -> String {
        AppStrings.tr(EvalCaseKeys.exportSuccessTitle, manager: manager)
    }

    static func evalCasesExportSuccessMessage(_ path: String, manager: LanguageManager? = nil) -> String {
        AppStrings.trFormat(EvalCaseKeys.exportSuccessMessageFormat, manager: manager, path)
    }
}
