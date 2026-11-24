// ABOUTME: PresentationState/SessionScopedStoreGuard.swift
// ROLE: Единый протокол и хелпер защиты от устаревших async-ответов (stale-await guard) в сторах PresentationState.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; работает только с activeSessionID на @MainActor.
// CONTEXT: Устраняет дублирование проверок activeSessionID == capturedSessionID после await в дочерних сторах.

package import Foundation

/// Общий контракт стора, привязанного к текущей активной сессии `activeSessionID`.
package protocol SessionScopedStore: AnyObject {
    var activeSessionID: UUID? { get }
}

package extension SessionScopedStore {
    /// Выполняет асинхронную операцию и применяет результат или ошибку только если активная сессия не сменилась.
    @discardableResult
    func performIfSessionActive<Result>(
        _ targetSessionID: UUID?,
        operation: () async throws -> Result,
        onSuccess: (Result) -> Void = { _ in },
        onError: ((any Error) -> Void)? = nil
    ) async -> Bool {
        do {
            let result = try await operation()
            guard activeSessionID == targetSessionID else { return false }
            onSuccess(result)
            return true
        } catch {
            guard activeSessionID == targetSessionID else { return false }
            onError?(error)
            return false
        }
    }
}
