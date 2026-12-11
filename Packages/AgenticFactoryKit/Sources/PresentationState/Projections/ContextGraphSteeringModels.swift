// ABOUTME: PresentationState/Projections/ContextGraphSteeringModels.swift
// ROLE: Presentation-модель оверлея контекстного руления, активных агентов и счётчиков хэндоффов для узла карты контекста.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit, Engine* и дисковый I/O; только Sendable value types поверх Domain.
// CONTEXT: Расширяет проекцию ContextGraphProjectedScene живыми метаданными руления миссии без изменения Domain-моделей.

package import Domain
import Foundation

/// Наложенное живое состояние руления, активных агентов и хэндоффов для узла графа контекста.
package struct ContextGraphNodeSteeringOverlay: Sendable, Equatable {
    package let steeringMode: ContextNodeAccessMode?
    package let activeAgentActors: [AgentActorTag]
    package let handoffTouchCount: Int

    package init(
        steeringMode: ContextNodeAccessMode? = nil,
        activeAgentActors: [AgentActorTag] = [],
        handoffTouchCount: Int = 0
    ) {
        self.steeringMode = steeringMode
        self.activeAgentActors = activeAgentActors
        self.handoffTouchCount = max(0, handoffTouchCount)
    }
}
