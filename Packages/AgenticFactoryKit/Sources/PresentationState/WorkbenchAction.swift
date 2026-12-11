// ABOUTME: PresentationState/WorkbenchAction.swift
// ROLE: Типизированные высокоуровневые пользовательские намерения (intents) для кросс-сторовых действий рабочего пространства.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; не содержит обработчиков или побочных эффектов.
// CONTEXT: Определяет единый реестр UDF-намерений, диспетчеризуемых через WorkbenchEventDispatcher между сторами.

package import Domain
package import Foundation

/// Высокоуровневые кросс-сторовые пользовательские намерения рабочего пространства.
package enum WorkbenchAction: Sendable, Equatable {
    case selectSession(UUID?)
    case beginNewChatDraft(projectID: UUID?)
    case deleteSession(UUID)
    case updateMicroVMImageReady(Bool)
    case updateRunningSessions(Set<UUID>)
    case selectActor(AgentActorTag?)
    case submitCurrentPrompt(sessionID: UUID?)
    case clearSessionScopedState(sessionID: UUID)
    case requestProjectTrust(ProjectResourceConfig)
    case setContextSteeringPolicy(sessionID: UUID, nodeID: String, mode: ContextNodeAccessMode?)
    case clearContextSteeringScope(sessionID: UUID)
    case submitDiffHunkFeedback(sessionID: UUID, feedback: DiffHunkRejectionFeedback)
    case proposeProjectLesson(sessionID: UUID?, candidate: ProjectLessonRecord)
    case deleteProjectLesson(sessionID: UUID?, lessonID: UUID)
}
