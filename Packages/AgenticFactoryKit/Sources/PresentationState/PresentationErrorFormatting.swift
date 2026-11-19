// ABOUTME: PresentationState/PresentationErrorFormatting.swift
// ROLE: Контракт инъекции нормализатора пользовательских ошибок в реактивные сторы PresentationState.
// BOUNDARIES: Запрещены импорты DesignSystem, SwiftUI, AppKit и Engine*; чистый @MainActor замыкающий контракт.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit для централизованного маппинга ошибок из AppComposition.

package import Foundation

/// Функция преобразования произвольной ошибки сервиса в локализованный текст для UI-баннера.
package typealias PresentationErrorFormatter = @MainActor (any Error) -> String

/// Стандартный фолбэк форматирования ошибок для автономных юнит-тестов и превью без DesignSystem.
package enum PresentationErrorFormatting {
    package static let defaultFormatter: PresentationErrorFormatter = { error in
        error.localizedDescription
    }
}
