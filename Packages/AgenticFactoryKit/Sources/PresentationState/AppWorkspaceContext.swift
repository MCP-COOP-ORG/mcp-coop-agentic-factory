// ABOUTME: PresentationState/AppWorkspaceContext.swift
// ROLE: Единый источник истины (SSOT) для контекста активного рабочего пространства: проекта, сессии, актора и образа MicroVM.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; содержит только реактивное состояние выбора без бизнес-логики.
// CONTEXT: Служит корневым контекстом верстака, связывая активные идентификаторы и передавая события через WorkbenchEventDispatcher.

package import Domain
package import Foundation
import Observation

/// Единый источник истины (SSOT) для выбранного проекта, сессии, активного актора и готовности MicroVM-образа.
@Observable
package final class AppWorkspaceContext {
    package private(set) var selectedProjectID: UUID?
    package private(set) var selectedSessionID: UUID?
    package private(set) var activeActorTag: AgentActorTag?
    package private(set) var isMicroVMImageReady: Bool = false
    /// Множество идентификаторов чат-сессий, в которых прямо сейчас выполняется ход агента (SSOT для UI).
    package private(set) var runningSessionIDs: Set<UUID> = []
    /// Per-session политики контекстного скоупа миссии (SSOT между FeatureOrchestration и FeatureChat).
    package private(set) var steeringScopeBySessionID: [UUID: ContextSteeringScope] = [:]

    package init(
        selectedProjectID: UUID? = nil,
        selectedSessionID: UUID? = nil,
        activeActorTag: AgentActorTag? = nil,
        isMicroVMImageReady: Bool = false,
        runningSessionIDs: Set<UUID> = [],
        steeringScopeBySessionID: [UUID: ContextSteeringScope] = [:]
    ) {
        self.selectedProjectID = selectedProjectID
        self.selectedSessionID = selectedSessionID
        self.activeActorTag = activeActorTag
        self.isMicroVMImageReady = isMicroVMImageReady
        self.runningSessionIDs = runningSessionIDs
        self.steeringScopeBySessionID = steeringScopeBySessionID
    }

    /// Обновляет выбранную сессию и связанный проект.
    package func selectSession(_ sessionID: UUID?, projectID: UUID?) {
        if selectedSessionID != sessionID {
            selectedSessionID = sessionID
        }
        if selectedProjectID != projectID {
            selectedProjectID = projectID
        }
    }

    /// Устанавливает активного актора рабочего пространства.
    package func selectActor(_ tag: AgentActorTag?) {
        guard activeActorTag != tag else { return }
        activeActorTag = tag
    }

    /// Обновляет флаг готовности образа MicroVM.
    package func setMicroVMImageReady(_ isReady: Bool) {
        guard isMicroVMImageReady != isReady else { return }
        isMicroVMImageReady = isReady
    }

    /// Обновляет множество выполняющихся чат-сессий рабочего пространства.
    package func setRunningSessionIDs(_ sessionIDs: Set<UUID>) {
        guard runningSessionIDs != sessionIDs else { return }
        runningSessionIDs = sessionIDs
    }

    /// Возвращает контекстный скоуп миссии для указанной сессии (или `.empty`, если политики не заданы).
    package func steeringScope(for sessionID: UUID?) -> ContextSteeringScope {
        guard let sessionID else { return .empty }
        return steeringScopeBySessionID[sessionID] ?? .empty
    }

    /// Устанавливает или снимает политику доступа к узлу графа `.context/` для конкретной сессии.
    package func setContextSteeringPolicy(
        _ mode: ContextNodeAccessMode?,
        for nodeID: String,
        sessionID: UUID
    ) {
        let current = steeringScopeBySessionID[sessionID] ?? .empty
        let updated = current.withPolicy(mode, for: nodeID)
        guard current != updated else { return }
        if updated.isEmpty {
            steeringScopeBySessionID.removeValue(forKey: sessionID)
        } else {
            steeringScopeBySessionID[sessionID] = updated
        }
    }

    /// Очищает все политики контекстного скоупа миссии для указанной сессии.
    package func clearContextSteeringScope(sessionID: UUID) {
        steeringScopeBySessionID.removeValue(forKey: sessionID)
    }

    /// Сбрасывает состояние контекста рабочего пространства к значениям по умолчанию.
    package func reset() {
        selectSession(nil, projectID: nil)
        selectActor(nil)
        setMicroVMImageReady(false)
        setRunningSessionIDs([])
        steeringScopeBySessionID.removeAll()
    }
}
