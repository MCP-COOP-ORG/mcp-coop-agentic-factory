// ABOUTME: PresentationState/Projections/ModelReadinessProjection.swift
// ROLE: Чистые правила необходимости save-gated проверки готовности модели и валидации сохранённого паспорта.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и любые сетевые или дисковые побочные эффекты.
// CONTEXT: Определяет триггеры запуска ModelReadinessProbe при редактировании моделей и фильтрацию устаревших паспортов в каталоге.

package import Domain
import Foundation

/// Чистые проекционные правила готовности LLM-модели к назначенной когнитивной роли.
package nonisolated enum ModelReadinessProjection {
    /// Возвращает `true`, если при сохранении модели требуется запустить проверку готовности.
    package static func requiresReadinessProbe(
        existing: LLMModelDescriptor?,
        draftProvider: String,
        draftModelID: String,
        draftRole: AgentModelModuleKind,
        hasNewAPIKey: Bool
    ) -> Bool {
        guard let existing else { return true }
        if hasNewAPIKey {
            return true
        }

        let trimmedDraftProvider = draftProvider.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedExistingProvider = existing.provider.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDraftProvider != trimmedExistingProvider {
            return true
        }

        let trimmedDraftModelID = draftModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedExistingModelID = existing.modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDraftModelID != trimmedExistingModelID {
            return true
        }

        return existing.recommendedTag != draftRole
    }

    /// Возвращает сохранённый паспорт готовности, только если он действителен для текущей роли модели.
    package static func validPassport(for model: LLMModelDescriptor) -> ModelReadinessPassport? {
        guard let passport = model.readinessPassport,
              passport.isValid(for: model.recommendedTag) else {
            return nil
        }
        return passport
    }
}
