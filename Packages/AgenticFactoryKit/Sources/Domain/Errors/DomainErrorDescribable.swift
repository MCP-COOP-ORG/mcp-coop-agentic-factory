// ABOUTME: Domain/Errors/DomainErrorDescribable.swift
// ROLE: Доменный контракт классификации пользовательских ошибок без привязки к UI-локализации.
// BOUNDARIES: Запрещены импорты DesignSystem, AppKit, SwiftUI и платформенных сервисов.
// CONTEXT: Модуль Domain (Errors) пакета AgenticFactoryKit для унификации маппинга ошибок из инфраструктурных слоёв.

package import Foundation

/// Типизированная категория пользовательской ошибки для локализованного отображения в DesignSystem.
package enum UserFacingErrorCategory: Sendable, Equatable, Hashable {
    case keychainAccessFailed
    case keychainDataCorrupted
    case gitOperationFailed(detail: String?)
    case sessionNotFound
    case workspaceUnavailable
    case operationFailed(detail: String?)
}

/// Протокол инфраструктурных и прикладных ошибок, поставляющих структурированную категорию и технические детали для UI.
package protocol DomainErrorDescribable: Error, Sendable {
    /// Машиночитаемая категория для локализованного заголовка в `AppStrings.domainErrorMessage`.
    var userFacingCategory: UserFacingErrorCategory { get }

    /// Опциональные технические детали (код статуса, stderr, диагностика) для раскрываемой секции логов.
    var technicalErrorDetail: String? { get }
}

package extension DomainErrorDescribable {
    var technicalErrorDetail: String? {
        nil
    }
}
