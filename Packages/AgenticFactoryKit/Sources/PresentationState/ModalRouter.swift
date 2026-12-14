// ABOUTME: PresentationState/ModalRouter.swift
// ROLE: Диспетчер активных модальных окон (ModalRouter), эскалаций человека (WorkbenchEscalation) и всплывающих баннеров (WorkbenchAlertBanner).
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit и Engine*; содержит только реактивное состояние очередей без представления.
// CONTEXT: Центральный координатор модальных окон верстака, обрабатывающий запросы эскалаций, системные алерты и листы настроек.

package import Domain
package import Foundation
package import Observation

/// Псевдоним конфигурации MCP-сервера для модального редактора коннекторов.
package typealias HarnessMCPServerDescriptor = MCPServerConfigurationDraft

private enum ModalRouterTokens {
    static let settingsID = "modal.settings"
    static let feedbackID = "modal.feedback"
    static let diffPrefix = "modal.diff."
    static let browserTakeoverPrefix = "modal.browser-takeover."
    static let shadowDryRunPrefix = "modal.shadow-dry-run."
    static let separator = ":"
}

/// Целевой раздел единого окна настроек для навигации и deep-link переходов.
package enum SettingsSection: Hashable, Sendable {
    case general
    case appearance
    case shortcuts
    case models(editingModelID: UUID? = nil)
    case connectors(editingServerKey: String? = nil)
    case evalCases
    case project(id: UUID, editingServerKey: String? = nil)
    case conversations
}

/// Декларативный маршрут модального листа верхнего уровня рабочей среды.
package enum WorkbenchModalDestination: Identifiable, Equatable {
    case settings(SettingsSection = .general)
    case feedback
    case diffViewer(sessionID: UUID, initialFilePath: String?)
    case browserTakeover(sessionID: UUID)
    case shadowDryRunReview(sessionID: UUID)

    package var id: String {
        switch self {
        case .settings:
            return ModalRouterTokens.settingsID
        case .feedback:
            return ModalRouterTokens.feedbackID
        case let .diffViewer(sessionID, initialFilePath):
            let suffix = initialFilePath ?? ""
            return ModalRouterTokens.diffPrefix + sessionID.uuidString + ModalRouterTokens.separator + suffix
        case let .browserTakeover(sessionID):
            return ModalRouterTokens.browserTakeoverPrefix + sessionID.uuidString
        case let .shadowDryRunReview(sessionID):
            return ModalRouterTokens.shadowDryRunPrefix + sessionID.uuidString
        }
    }
}

/// Доменная причина запроса интерактивного подтверждения от пользователя.
package enum WorkbenchEscalationKind: Equatable {
    case commandPermission(sessionID: UUID, commandLine: String, verdict: CommandSafetyClassifierVerdict)
    case untrustedHook(sessionID: UUID, hook: AgentHookDescriptor, actualSHA256: String)
    case mcp(MCPUserEscalationRequest)
    case projectTrust(projectName: String, rootDirectoryPath: String)
}

/// Запрос эскалации безопасности, помещаемый в FIFO-очередь без перезаписи активного диалога.
package struct WorkbenchEscalationRequest: Identifiable, Equatable {
    package let id: UUID
    package let kind: WorkbenchEscalationKind

    package var sessionID: UUID? {
        switch kind {
        case let .commandPermission(sessionID, _, _),
             let .untrustedHook(sessionID, _, _):
            sessionID
        case let .mcp(request):
            request.sessionID
        case .projectTrust:
            nil
        }
    }

    package init(
        id: UUID = UUID(),
        kind: WorkbenchEscalationKind
    ) {
        self.id = id
        self.kind = kind
    }

    package static func commandPermission(
        id: UUID = UUID(),
        sessionID: UUID,
        commandLine: String,
        verdict: CommandSafetyClassifierVerdict
    ) -> Self {
        Self(
            id: id,
            kind: .commandPermission(sessionID: sessionID, commandLine: commandLine, verdict: verdict)
        )
    }

    package static func untrustedHook(
        id: UUID = UUID(),
        sessionID: UUID,
        hook: AgentHookDescriptor,
        actualSHA256: String
    ) -> Self {
        Self(
            id: id,
            kind: .untrustedHook(sessionID: sessionID, hook: hook, actualSHA256: actualSHA256)
        )
    }

    package static func mcp(_ request: MCPUserEscalationRequest) -> Self {
        Self(
            id: request.id,
            kind: .mcp(request)
        )
    }

    package static func projectTrust(project: ProjectResourceConfig) -> Self {
        Self(
            id: project.id,
            kind: .projectTrust(
                projectName: project.name,
                rootDirectoryPath: project.rootDirectoryPath
            )
        )
    }
}

/// Семантическая серьёзность неблокирующего системного баннера.
package enum WorkbenchAlertSeverity: String, CaseIterable, Equatable {
    case info
    case warning
    case error
}

/// Неблокирующий информационный или аварийный баннер верхнего уровня.
package struct WorkbenchAlertBanner: Identifiable, Equatable {
    package let id: UUID
    package let severity: WorkbenchAlertSeverity
    package let code: String?
    package let title: String
    package let message: String

    package init(
        id: UUID = UUID(),
        severity: WorkbenchAlertSeverity,
        code: String? = nil,
        title: String,
        message: String
    ) {
        self.id = id
        self.severity = severity
        self.code = code
        self.title = title
        self.message = message
    }
}

/// Реактивный маршрутизатор модальных листов, FIFO-эскалаций безопасности и баннеров ошибок.
@Observable
package final class ModalRouter {
    private struct QueuedEscalation {
        let request: WorkbenchEscalationRequest
        var handlers: [(AgentEscalationResolution) -> Void]
    }

    package private(set) var activeSheet: WorkbenchModalDestination?
    package private(set) var pendingEscalation: WorkbenchEscalationRequest?
    package private(set) var escalationQueueCount: Int = 0
    package private(set) var activeBanner: WorkbenchAlertBanner?

    @ObservationIgnored private var escalationQueue: [QueuedEscalation] = []

    package init(
        activeSheet: WorkbenchModalDestination? = nil,
        activeBanner: WorkbenchAlertBanner? = nil
    ) {
        self.activeSheet = activeSheet
        self.activeBanner = activeBanner
    }

    // MARK: - Модальные листы

    package func present(_ destination: WorkbenchModalDestination) {
        activeSheet = destination
    }

    package func dismissSheet() {
        activeSheet = nil
    }

    // MARK: - FIFO-очередь эскалаций безопасности

    /// Проверяет, находится ли запрос эскалации с указанным идентификатором в активной очереди.
    package func hasPendingEscalation(id: UUID) -> Bool {
        escalationQueue.contains(where: { $0.request.id == id })
    }

    /// Добавляет запрос эскалации в конец FIFO-очереди; если диалог свободен, немедленно публикует его.
    package func enqueueEscalation(
        _ request: WorkbenchEscalationRequest,
        onResolve: @escaping (AgentEscalationResolution) -> Void = { _ in }
    ) {
        if let existingIndex = escalationQueue.firstIndex(where: { $0.request.id == request.id }) {
            escalationQueue[existingIndex].handlers.append(onResolve)
            return
        }
        escalationQueue.append(QueuedEscalation(request: request, handlers: [onResolve]))
        syncEscalationHead()
    }

    /// Разрешает текущий головной запрос эскалации и продвигает следующий элемент FIFO-очереди.
    package func resolveActiveEscalation(_ resolution: AgentEscalationResolution) {
        guard !escalationQueue.isEmpty else { return }
        let completed = escalationQueue.removeFirst()
        syncEscalationHead()
        for handler in completed.handlers {
            handler(resolution)
        }
    }

    /// Отменяет конкретную ожидающую эскалацию по идентификатору и уведомляет все её обработчики.
    package func cancelEscalation(
        id: UUID,
        defaultResolution: AgentEscalationResolution = .deny
    ) {
        guard let index = escalationQueue.firstIndex(where: { $0.request.id == id }) else { return }
        let removed = escalationQueue.remove(at: index)
        syncEscalationHead()
        for handler in removed.handlers {
            handler(defaultResolution)
        }
    }

    /// Отменяет все ожидающие эскалации конкретной сессии с переданным вердиктом по умолчанию.
    package func cancelEscalations(
        for sessionID: UUID,
        defaultResolution: AgentEscalationResolution = .deny
    ) {
        guard !escalationQueue.isEmpty else { return }
        var removed: [QueuedEscalation] = []
        var kept: [QueuedEscalation] = []
        for entry in escalationQueue {
            if entry.request.sessionID == sessionID {
                removed.append(entry)
            } else {
                kept.append(entry)
            }
        }
        guard !removed.isEmpty else { return }
        escalationQueue = kept
        syncEscalationHead()
        for entry in removed {
            for handler in entry.handlers {
                handler(defaultResolution)
            }
        }
    }

    /// Отменяет все ожидающие эскалации с переданным вердиктом по умолчанию (например, при закрытии сессии).
    package func cancelAllEscalations(defaultResolution: AgentEscalationResolution = .deny) {
        guard !escalationQueue.isEmpty else { return }
        let drained = escalationQueue
        escalationQueue.removeAll()
        syncEscalationHead()
        for entry in drained {
            for handler in entry.handlers {
                handler(defaultResolution)
            }
        }
    }

    private func syncEscalationHead() {
        pendingEscalation = escalationQueue.first?.request
        escalationQueueCount = escalationQueue.count
    }

    // MARK: - Баннеры уведомлений

    package func showBanner(_ banner: WorkbenchAlertBanner) {
        activeBanner = banner
    }

    package func dismissBanner() {
        activeBanner = nil
    }

    package static func previewMock() -> ModalRouter {
        ModalRouter()
    }
}
