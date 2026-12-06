// ABOUTME: PresentationState/SettingsStore+ModelReadiness.swift
// ROLE: Расширение SettingsStore для запуска role-specific проверки готовности LLM-модели через SettingsActionPort.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; потоковый прогресс и сетевой I/O делегируются через port.
// CONTEXT: Связывает инлайн-редактор FeatureSettings с ModelReadinessProbeService без прямых зависимостей от движка.

package import Domain
import Foundation

package extension SettingsStore {
    /// Запускает проверку готовности модели для выбранной когнитивной роли с потоковым обновлением прогресса.
    func runModelReadinessProbe(
        request: ModelReadinessProbeRequest,
        onProgress: @escaping @MainActor @Sendable (ModelReadinessProbeProgress) -> Void
    ) async -> ModelReadinessPassport {
        await port.runModelReadinessProbe(request, onProgress)
    }
}
