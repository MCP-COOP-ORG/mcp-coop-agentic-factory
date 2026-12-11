// ABOUTME: PresentationState/SettingsStore+EvalCases.swift
// ROLE: Расширение SettingsStore для управления Golden Dataset кейсов оценки, авто-захвата и экспорта JSONL.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; весь дисковый I/O делегируется через SettingsActionPort.
// CONTEXT: Обеспечивает реактивное управление регрессионным датасетом для раздела EvalCases в FeatureSettings.

package import Foundation
import Domain

package extension SettingsStore {
    /// Перезагружает сохранённые регрессионные кейсы из локального хранилища через порт.
    func reloadEvalGoldenCases() async {
        evalGoldenCases = await port.loadEvalGoldenCases()
    }

    /// Удаляет отдельный регрессионный кейс по идентификатору с откатом при ошибке записи.
    func deleteEvalGoldenCase(id: UUID) async {
        let previous = evalGoldenCases
        evalGoldenCases.removeAll { $0.id == id }
        await persistOrRollback(restore: { self.evalGoldenCases = previous }) {
            try await self.port.deleteEvalGoldenCase(id)
        }
    }

    /// Полностью очищает локальный Golden Dataset с откатом при ошибке записи.
    func clearEvalGoldenCases() async {
        let previous = evalGoldenCases
        let previousExportURL = lastExportedEvalCasesURL
        evalGoldenCases.removeAll()
        lastExportedEvalCasesURL = nil
        await persistOrRollback(restore: {
            self.evalGoldenCases = previous
            self.lastExportedEvalCasesURL = previousExportURL
        }) {
            try await self.port.clearEvalGoldenCases()
        }
    }

    /// Экспортирует локальный Golden Dataset в JSONL и сохраняет путь последнего экспорта.
    @discardableResult
    func exportEvalGoldenCasesJSONL() async -> URL? {
        lastErrorMessage = nil
        do {
            let exportedURL = try await port.exportEvalGoldenCasesJSONL()
            lastExportedEvalCasesURL = exportedURL
            return exportedURL
        } catch {
            lastErrorMessage = formatError(error)
            return nil
        }
    }

    /// Переключает автоматический захват регрессионных кейсов при ошибках и откатах.
    func setAutoCaptureEvalCases(_ isEnabled: Bool) async {
        guard autoCaptureEvalCases != isEnabled else { return }
        let previous = autoCaptureEvalCases
        autoCaptureEvalCases = isEnabled
        await persistOrRollback(restore: { self.autoCaptureEvalCases = previous }) {
            try await self.port.saveAutoCaptureEvalCases(isEnabled)
        }
    }

    /// Запускает быструю оффлайн A/B-проверку регрессий харнесса через порт и сохраняет результат.
    func runQuickABRegressionCheck() async {
        guard !isRunningABGuard else { return }
        isRunningABGuard = true
        lastErrorMessage = nil
        defer { isRunningABGuard = false }

        do {
            let result = try await port.runQuickABRegressionCheck()
            latestABGuardResult = result
            baselinePromotedAt = nil
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Фиксирует отчёт последней A/B-проверки как эталонный baseline для активного проекта.
    func promoteCurrentEvalToBaseline() async {
        guard !isRunningABGuard, let report = latestABGuardResult?.report else { return }
        isRunningABGuard = true
        lastErrorMessage = nil
        defer { isRunningABGuard = false }

        do {
            try await port.promoteCurrentEvalToBaseline(report)
            baselinePromotedAt = Date()
        } catch {
            lastErrorMessage = formatError(error)
        }
    }
}
