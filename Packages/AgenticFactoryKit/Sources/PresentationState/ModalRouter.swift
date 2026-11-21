// ABOUTME: PresentationState/ModalRouter.swift
// ROLE: Маршрутизатор модальных окон, FIFO-очереди эскалаций безопасности и неблокирующих баннеров.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямое выполнение платформенных операций.
// CONTEXT: Модуль PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation
package import Observation

/// Псевдоним конфигурации MCP-сервера для модального редактора коннекторов.
package typealias HarnessMCPServerDescriptor = MCPServerConfigurationDraft

private enum ModalRouterTokens {
    static let settingsID = "modal.settings"
    static let diffPrefix = "modal.diff."
    static let mcpEditorNewID = "modal.mcp.new"
    static let mcpEditorPrefix = "modal.mcp."
    static let modelEditorNewID = "modal.model.new"
    static let modelEditorPrefix = "modal.model."
    static let browserTakeoverPrefix = "modal.browser-takeover."
    static let shadowDryRunPrefix = "modal.shadow-dry-run."
    static let projectSettingsPrefix = "modal.project-settings."
    static let separator = ":"
}

/// Декларативный маршрут модального листа верхнего уровня рабочей среды.
package enum WorkbenchModalDestination: Identifiable, Equatable {
    case settings
    case projectSettings(ProjectResourceConfig)
    case diffViewer(sessionID: UUID, initialFilePath: String?)
    case mcpConnectorEditor(HarnessMCPServerDescriptor?)
    case modelEditor(LLMModelDescriptor?)
    case browserTakeover(sessionID: UUID)
    case shadowDryRunReview(sessionID: UUID)

    package var id: String {
        switch self {
        case .settings:
            return ModalRouterTokens.settingsID
        case let .projectSettings(project):
            return ModalRouterTokens.projectSettingsPrefix + project.id.uuidString
        case let .diffViewer(sessionID, initialFilePath):
            let suffix = initialFilePath ?? ""
            return ModalRouterTokens.diffPrefix + sessionID.uuidString + ModalRouterTokens.separator + suffix
        case let .mcpConnectorEditor(descriptor):
            guard let descriptor else { return ModalRouterTokens.mcpEditorNewID }
            return ModalRouterTokens.mcpEditorPrefix + descriptor.scope.rawValue + ModalRouterTokens
                .separator + descriptor.serverKey
        case let .modelEditor(model):
            guard let model else { return ModalRouterTokens.modelEditorNewID }
            return ModalRouterTokens.modelEditorPrefix + model.id.uuidString
        case let .browserTakeover(sessionID):
            return ModalRouterTokens.browserTakeoverPrefix + sessionID.uuidString
        case let .shadowDryRunReview(sessionID):
            return ModalRouterTokens.shadowDryRunPrefix + sessionID.uuidString
        }
    }

    /// Создаёт маршрут редактирования MCP-коннектора из обнаруженной сущности `HarnessEntityDescriptor`.
    package static func mcpConnectorEditor(entity: HarnessEntityDescriptor) -> Self {
        guard case let .mcpServer(transport, envKeys) = entity.payload else {
            return .mcpConnectorEditor(nil)
        }
        return .mcpConnectorEditor(
            HarnessMCPServerDescriptor(
                serverKey: entity.title,
                scope: entity.scope,
                transport: transport,
                envKeyNames: envKeys
            )
        )
    }
}

/// Доменная причина запроса интерактивного подтверждения от пользователя.
package enum WorkbenchEscalationKind: Equatable {
    case commandPermission(sessionID: UUID, commandLine: String, verdict: CommandSafetyClassifierVerdict)
    case untrustedHook(sessionID: UUID, hook: AgentHookDescriptor, actualSHA256: String)
    case mcp(MCPUserEscalationRequest)
}

/// Запрос эскалации безопасности, помещаемый в FIFO-очередь без перезаписи активного диалога.
package struct WorkbenchEscalationRequest: Identifiable, Equatable {
    package let id: UUID
    package let kind: WorkbenchEscalationKind
    package let createdAt: Date

    package init(
        id: UUID = UUID(),
        kind: WorkbenchEscalationKind,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.createdAt = createdAt
    }

    package static func commandPermission(
        id: UUID = UUID(),
        sessionID: UUID,
        commandLine: String,
        verdict: CommandSafetyClassifierVerdict,
        createdAt: Date = Date()
    ) -> Self {
        Self(
            id: id,
            kind: .commandPermission(sessionID: sessionID, commandLine: commandLine, verdict: verdict),
            createdAt: createdAt
        )
    }

    package static func untrustedHook(
        id: UUID = UUID(),
        sessionID: UUID,
        hook: AgentHookDescriptor,
        actualSHA256: String,
        createdAt: Date = Date()
    ) -> Self {
        Self(
            id: id,
            kind: .untrustedHook(sessionID: sessionID, hook: hook, actualSHA256: actualSHA256),
            createdAt: createdAt
        )
    }

    package static func mcp(_ request: MCPUserEscalationRequest) -> Self {
        Self(
            id: request.id,
            kind: .mcp(request),
            createdAt: request.createdAt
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
        let onResolve: (AgentEscalationResolution) -> Void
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

    /// Добавляет запрос эскалации в конец FIFO-очереди; если диалог свободен, немедленно публикует его.
    package func enqueueEscalation(
        _ request: WorkbenchEscalationRequest,
        onResolve: @escaping (AgentEscalationResolution) -> Void = { _ in }
    ) {
        guard !escalationQueue.contains(where: { $0.request.id == request.id }) else {
            return
        }
        escalationQueue.append(QueuedEscalation(request: request, onResolve: onResolve))
        syncEscalationHead()
    }

    /// Разрешает текущий головной запрос эскалации и продвигает следующий элемент FIFO-очереди.
    package func resolveActiveEscalation(_ resolution: AgentEscalationResolution) {
        guard !escalationQueue.isEmpty else { return }
        let completed = escalationQueue.removeFirst()
        syncEscalationHead()
        completed.onResolve(resolution)
    }

    /// Отменяет все ожидающие эскалации с переданным вердиктом по умолчанию (например, при закрытии сессии).
    package func cancelAllEscalations(defaultResolution: AgentEscalationResolution = .deny) {
        guard !escalationQueue.isEmpty else { return }
        let drained = escalationQueue
        escalationQueue.removeAll()
        syncEscalationHead()
        for entry in drained {
            entry.onResolve(defaultResolution)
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
