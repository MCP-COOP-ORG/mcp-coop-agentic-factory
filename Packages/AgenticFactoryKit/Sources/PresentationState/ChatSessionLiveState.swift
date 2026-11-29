// ABOUTME: PresentationState/ChatSessionLiveState.swift
// ROLE: Гранулярная @Observable модель живого состояния хода диалога, стриминга, очереди промптов и фазы Thinking на одну сессию.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; каждая сессия изолирована в собственном SessionLiveStateModel.
// CONTEXT: Изолирует AttributeGraph от фоновых сессий и высокочастотных дельт стриминга внутри ChatSessionStore.

package import Domain
package import Foundation
import Observation

/// Хронологический элемент активного хода в конвейерной ленте (`текст` или `шаги`).
package enum ChatLiveTimelineEntry: Identifiable, Sendable, Equatable {
    case text(id: UUID, actorTag: AgentActorTag, actorRoleTitle: String?, text: String)
    case steps(id: UUID, actorTag: AgentActorTag, items: [ConversationAgentStepItem])

    package var id: UUID {
        switch self {
        case let .text(id, _, _, _), let .steps(id, _, _):
            id
        }
    }

    package var actorTag: AgentActorTag {
        switch self {
        case let .text(_, actorTag, _, _), let .steps(_, actorTag, _):
            actorTag
        }
    }
}

/// Гранулярно наблюдаемая модель живого состояния выполнения хода, стриминга, очереди промптов, оверлеев и бейджей
/// безопасности для конкретной чат-сессии.
@Observable
package final class SessionLiveStateModel {
    package var isTurnInFlight: Bool = false
    package var turnStartedAt: Date?
    package var streamingReasoningText: String = ""
    package var activeModuleSlot: AgentModelModuleKind?
    package var liveStreamingSteps: [ConversationAgentStepItem] = []
    package var liveActorActivities: [ChatLiveActorActivity] = []
    package var pendingUndoConfirmation: ConversationUndoConfirmationState?
    package var pendingLearnProposal: HarnessLearnProposal?
    package var activeSandboxContourBadge: ActiveSandboxContourBadge = .initial
    package var blockedSecurityEventsCount: Int = 0
    package var queuedPrompts: [QueuedPromptItem] = []
    package var isQueuePaused: Bool = false
    package var activeUserMessageID: UUID?
    package var pendingOptimisticUserMessageID: UUID?
    package var thinkingActorsByCode: [String: ChatActorThinkingState] = [:]

    @ObservationIgnored private var _liveTimelineEntries: [ChatLiveTimelineEntry] = []

    /// Хронологические записи текущего живого хода (`text` и `steps`), обновляемые in-place без `O(N^2)` CoW.
    package var liveTimelineEntries: [ChatLiveTimelineEntry] {
        get {
            access(keyPath: \.liveTimelineEntries)
            return _liveTimelineEntries
        }
        set {
            withMutation(keyPath: \.liveTimelineEntries) {
                _liveTimelineEntries = newValue
            }
        }
    }

    package init() {}

    /// Единая проекция непустых потоковых ответов по акторам из `liveTimelineEntries` (SSOT).
    package var streamingResponses: [ChatActorStreamingState] {
        let entries = liveTimelineEntries
        var orderedCodes: [String] = []
        var byCode: [String: ChatActorStreamingState] = [:]
        for entry in entries {
            guard case let .text(_, actorTag, actorRoleTitle, text) = entry,
                  text.trimmedNonEmpty != nil else { continue }
            if var existing = byCode[actorTag.code] {
                existing.text += "\n\n" + text
                byCode[actorTag.code] = existing
            } else {
                orderedCodes.append(actorTag.code)
                byCode[actorTag.code] = ChatActorStreamingState(
                    actorTag: actorTag,
                    actorRoleTitle: actorRoleTitle ?? actorTag.defaultRoleTitle,
                    text: text,
                    startedAt: .distantPast
                )
            }
        }
        return orderedCodes.compactMap { byCode[$0] }
    }

    /// Единая точка истины (SSOT) для текущего актора, отдающего непустой потоковый ответ.
    package var streamingActorTag: AgentActorTag? {
        streamingResponses.last?.actorTag
    }

    /// Единая точка истины (SSOT) для текста активного потокового ответа.
    package var streamingAssistantText: String {
        streamingResponses.last?.text ?? ""
    }

    /// Выполняет in-place добавление потокового фрагмента текста без `O(N^2)` копирования буфера.
    @discardableResult
    package func appendChronologicalTextChunk(_ chunk: String, for actorTag: AgentActorTag) -> Bool {
        if case let .text(id, lastActor, roleTitle, existingText) = _liveTimelineEntries.last, lastActor == actorTag {
            // Сбрасываем ссылку внутри буфера до `append`, чтобы у `text` остался refcount == 1.
            var text = existingText
            _liveTimelineEntries[_liveTimelineEntries.count - 1] = .text(
                id: id,
                actorTag: lastActor,
                actorRoleTitle: roleTitle,
                text: ""
            )
            let wasEmpty = text.trimmedNonEmpty == nil
            text.append(chunk)
            if wasEmpty, text.trimmedNonEmpty != nil {
                text = String(text.drop(while: \.isWhitespace))
            }
            withMutation(keyPath: \.liveTimelineEntries) {
                _liveTimelineEntries[_liveTimelineEntries.count - 1] = .text(
                    id: id,
                    actorTag: lastActor,
                    actorRoleTitle: roleTitle,
                    text: text
                )
            }
            return text.trimmedNonEmpty != nil
        }

        let cleaned = String(chunk.drop(while: \.isWhitespace))
        guard cleaned.trimmedNonEmpty != nil else { return false }
        withMutation(keyPath: \.liveTimelineEntries) {
            _liveTimelineEntries.append(.text(
                id: UUID(),
                actorTag: actorTag,
                actorRoleTitle: actorTag.defaultRoleTitle,
                text: cleaned
            ))
        }
        return true
    }

    /// Добавляет или обновляет шаг в хронологической ленте живого хода.
    package func upsertChronologicalStep(_ step: ConversationAgentStepItem) {
        withMutation(keyPath: \.liveTimelineEntries) {
            for index in _liveTimelineEntries.indices {
                guard case let .steps(id, actorTag, items) = _liveTimelineEntries[index],
                      let stepIndex = items.firstIndex(where: { $0.id == step.id }) else { continue }
                var updatedItems = items
                updatedItems[stepIndex] = step
                _liveTimelineEntries[index] = .steps(id: id, actorTag: actorTag, items: updatedItems)
                return
            }
            if case let .steps(id, lastActor, items) = _liveTimelineEntries.last, lastActor == step.actorTag {
                _liveTimelineEntries[_liveTimelineEntries.count - 1] = .steps(
                    id: id,
                    actorTag: lastActor,
                    items: items + [step]
                )
            } else {
                _liveTimelineEntries.append(.steps(id: UUID(), actorTag: step.actorTag, items: [step]))
            }
        }
    }

    /// Сбрасывает незавершённый текстовый хвост указанного актора при ретрае/фолбэке модели.
    package func removeTrailingTextEntry(for actorTag: AgentActorTag) {
        guard let lastIndex = _liveTimelineEntries.lastIndex(where: { $0.actorTag == actorTag }),
              case .text = _liveTimelineEntries[lastIndex] else {
            return
        }
        withMutation(keyPath: \.liveTimelineEntries) {
            _ = _liveTimelineEntries.remove(at: lastIndex)
        }
    }

    /// Удаляет завершённые шаги и текстовые фрагменты указанного субагента после фиксации его ответа.
    package func pruneCompletedEntries(for actorTag: AgentActorTag) {
        guard _liveTimelineEntries.contains(where: { $0.actorTag == actorTag }) else { return }
        withMutation(keyPath: \.liveTimelineEntries) {
            _liveTimelineEntries = _liveTimelineEntries.compactMap { entry in
                guard entry.actorTag == actorTag else { return entry }
                switch entry {
                case .text:
                    return nil
                case let .steps(id, actor, items):
                    let running = items.filter { $0.status == .running }
                    return running.isEmpty ? nil : .steps(id: id, actorTag: actor, items: running)
                }
            }
        }
    }

    /// Сбрасывает эфемерные поля стриминга текущего хода, сохраняя очередь, паузу, бейдж песочницы и отложенные
    /// предложения.
    package func resetStreaming() {
        if isTurnInFlight {
            isTurnInFlight = false
        }
        if turnStartedAt != nil {
            turnStartedAt = nil
        }
        if !streamingReasoningText.isEmpty {
            streamingReasoningText = ""
        }
        if activeModuleSlot != nil {
            activeModuleSlot = nil
        }
        if !liveStreamingSteps.isEmpty {
            liveStreamingSteps = []
        }
        if !_liveTimelineEntries.isEmpty {
            liveTimelineEntries = []
        }
        if !liveActorActivities.isEmpty {
            liveActorActivities = []
        }
        if activeUserMessageID != nil {
            activeUserMessageID = nil
        }
        if pendingOptimisticUserMessageID != nil {
            pendingOptimisticUserMessageID = nil
        }
        if !thinkingActorsByCode.isEmpty {
            thinkingActorsByCode = [:]
        }
    }
}
