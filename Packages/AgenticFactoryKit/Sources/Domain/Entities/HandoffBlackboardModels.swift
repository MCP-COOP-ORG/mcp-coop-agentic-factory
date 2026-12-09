// ABOUTME: Domain/Entities/HandoffBlackboardModels.swift
// ROLE: Доменные модели единого рекурсивного агента, пресета сессии и доски хэндоффов (#H-N).
// BOUNDARIES: Запрещены хранилища JSONL/MutexBox, сервисы рантайма и UI-фреймворки.
// CONTEXT: Каноническая схема AgentInstanceDescriptor, SystemHarnessSessionPreset и конвертов HandoffEnvelope (#H-N).

package import Foundation

// MARK: - Департаменты, изоляция и жизненный цикл агента

/// Департамент специализации роли в каталоге `SystemHarness`.
package enum AgentDepartmentKind: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case coordination
    case researchAndDiscovery = "research_and_discovery"
    case engineering
    case qaAndAudit = "qa_and_audit"

    package var id: String {
        rawValue
    }
}

/// Режим изоляции файловой системы для экземпляра агента.
package enum AgentWorkspaceIsolationMode: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    /// Общий воркспейс с проверкой непересекающихся путей (`DisjointPathOwnershipGuard`).
    case sharedDisjointPaths = "shared_disjoint_paths"
    /// Изолированный APFS CoW-клон или `git worktree`.
    case isolatedCoW = "isolated_cow"

    package var id: String {
        rawValue
    }
}

/// Унифицированное состояние жизненного цикла экземпляра агента в сессии.
package enum AgentLifecycleState: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case working
    case standby
    case stalled
    case dismissed

    package var id: String {
        rawValue
    }

    package var isWorking: Bool {
        self == .working
    }

    package var isActiveInSession: Bool {
        self != .dismissed
    }

    /// Каноническое отображение состояния экземпляра агента в `SubagentLifecycleState` для UI-инспектора.
    package var asSubagentLifecycleState: SubagentLifecycleState {
        switch self {
        case .working: .working
        case .standby: .standby
        case .stalled: .stopped
        case .dismissed: .sleeping
        }
    }
}

// MARK: - Единый дескриптор экземпляра агента в дереве отчётности

/// Неизменяемый паспорт живого экземпляра агента в сессии (`parentAgentID == nil` означает корневого агента).
package struct AgentInstanceDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: AgentInstanceID
    package let roleSlug: String
    package let displayName: String
    package let department: AgentDepartmentKind
    package let parentAgentID: AgentInstanceID?
    package let depth: Int
    package let isolationMode: AgentWorkspaceIsolationMode
    package let allowedRelativePaths: [String]
    package let skillParameters: [String: String]
    package let inboundHandoffIDs: [HandoffID]
    package let outboundHandoffIDs: [HandoffID]
    package let lifecycleState: AgentLifecycleState
    package let createdAt: Date

    /// Признак корневого агента сессии, ведущего диалог напрямую с пользователем.
    package var isRoot: Bool {
        parentAgentID == nil
    }

    package init(
        id: AgentInstanceID,
        roleSlug: String,
        displayName: String,
        department: AgentDepartmentKind,
        parentAgentID: AgentInstanceID? = nil,
        depth: Int = 0,
        isolationMode: AgentWorkspaceIsolationMode = .sharedDisjointPaths,
        allowedRelativePaths: [String] = [],
        skillParameters: [String: String] = [:],
        inboundHandoffIDs: [HandoffID] = [],
        outboundHandoffIDs: [HandoffID] = [],
        lifecycleState: AgentLifecycleState = .standby,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.roleSlug = roleSlug
        self.displayName = displayName
        self.department = department
        self.parentAgentID = parentAgentID
        self.depth = max(0, depth)
        self.isolationMode = isolationMode
        self.allowedRelativePaths = allowedRelativePaths
        self.skillParameters = skillParameters
        self.inboundHandoffIDs = inboundHandoffIDs
        self.outboundHandoffIDs = outboundHandoffIDs
        self.lifecycleState = lifecycleState
        self.createdAt = createdAt
    }
}

// MARK: - Пресет стартового состояния сессии

/// Стартовая конфигурация новой сессии: роль корневого агента, доступные роли и лимит глубины делегирования.
package struct SystemHarnessSessionPreset: Identifiable, Codable, Sendable, Equatable, Hashable {
    package static let defaultPresetID = "default"
    package static let defaultPresetDisplayName = "Agentic Factory Default"

    package let id: String
    package let displayName: String
    package let rootRoleSlug: String
    package let availableRoleSlugs: [String]
    package let maxDelegationDepth: Int

    package init(
        id: String = defaultPresetID,
        displayName: String = defaultPresetDisplayName,
        rootRoleSlug: String = AgentInstanceID.defaultRootRoleSlug,
        availableRoleSlugs: [String] = [],
        maxDelegationDepth: Int = AgentToolTokens.defaultMaxDelegationDepth
    ) {
        self.id = id
        self.displayName = displayName
        self.rootRoleSlug = rootRoleSlug
        self.availableRoleSlugs = availableRoleSlugs
        self.maxDelegationDepth = ProjectResourceConfig.clampedDelegationDepth(maxDelegationDepth)
    }

    /// Возвращает копию пресета с обновлённой глубиной делегирования без потери остальных полей.
    package func withMaxDelegationDepth(_ depth: Int) -> SystemHarnessSessionPreset {
        SystemHarnessSessionPreset(
            id: id,
            displayName: displayName,
            rootRoleSlug: rootRoleSlug,
            availableRoleSlugs: availableRoleSlugs,
            maxDelegationDepth: depth
        )
    }

    /// Пресет по умолчанию с корневой ролью `coordinator` и глубиной делегирования `1`.
    package static let defaultPreset = SystemHarnessSessionPreset(
        id: defaultPresetID,
        displayName: defaultPresetDisplayName,
        rootRoleSlug: AgentInstanceID.defaultRootRoleSlug,
        availableRoleSlugs: [AgentInstanceID.defaultRootRoleSlug],
        maxDelegationDepth: AgentToolTokens.defaultMaxDelegationDepth
    )
}

// MARK: - Идентификатор и модели хэндофф-конверта (#H-N)

/// Типизированный идентификатор артефакта-хэндоффа на доске сессии (`H-1`, `H-2`, ...).
package struct HandoffID: Identifiable, Codable, Sendable, Equatable, Hashable, CustomStringConvertible {
    package static let prefix = "H-"
    package static let displayTagPrefix = "#"
    package static let minSequenceNumber = 1

    package let rawValue: String
    package let sequenceNumber: Int

    package var id: String {
        rawValue
    }

    /// Отображаемый тег чипа (`#H-1`).
    package var displayTag: String {
        "\(Self.displayTagPrefix)\(rawValue)"
    }

    package var description: String {
        rawValue
    }

    package init(sequenceNumber: Int) {
        let clamped = max(Self.minSequenceNumber, sequenceNumber)
        self.sequenceNumber = clamped
        self.rawValue = "\(Self.prefix)\(clamped)"
    }

    /// Парсит идентификатор формата `H-N` или `#H-N`.
    package init?(rawValue: String) {
        var trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(Self.displayTagPrefix) {
            trimmed = String(trimmed.dropFirst(Self.displayTagPrefix.count))
        }
        guard trimmed.hasPrefix(Self.prefix) else {
            return nil
        }
        let digits = String(trimmed.dropFirst(Self.prefix.count))
        guard let number = Int(digits),
              number >= Self.minSequenceNumber,
              String(number) == digits else {
            return nil
        }
        self.sequenceNumber = number
        self.rawValue = "\(Self.prefix)\(number)"
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let parsed = HandoffID(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid HandoffID rawValue: \(raw)"
            )
        }
        self = parsed
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Итоговый статус завершения хэндоффа агента.
package enum HandoffOutcomeStatus: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case completed
    case partial
    case architecturalBlocker = "architectural_blocker"

    package var id: String {
        rawValue
    }
}

/// Точный файловый/строковый якорь в отчёте хэндоффа (`file#Lstart-Lend`).
package struct HandoffExactAnchor: Codable, Sendable, Equatable, Hashable {
    package let relativePath: String
    package let startLine: Int?
    package let endLine: Int?
    package let symbolName: String?

    package init(
        relativePath: String,
        startLine: Int? = nil,
        endLine: Int? = nil,
        symbolName: String? = nil
    ) {
        self.relativePath = relativePath
        self.startLine = startLine.map { max(1, $0) }
        self.endLine = endLine.map { max(1, $0) }
        self.symbolName = symbolName
    }

    /// Каноническая строковая ссылка якоря (`relativePath#Lstart-Lend`, `relativePath#Lstart` или `relativePath`).
    package var formattedReference: String {
        if let startLine, let endLine {
            return "\(relativePath)#L\(startLine)-L\(endLine)"
        }
        if let startLine {
            return "\(relativePath)#L\(startLine)"
        }
        return relativePath
    }
}

/// Лёгкий UI-паспорт хэндоффа (`~150B`) для передачи через `AgentEventBus` без тяжёлого тела отчёта.
package struct HandoffChipProjection: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: HandoffID
    package let authorAgentID: AgentInstanceID
    package let authorRoleSlug: String
    package let recipientAgentID: AgentInstanceID?
    package let status: HandoffOutcomeStatus
    package let headline: String
    package let anchorCount: Int
    package let openRiskCount: Int
    package let createdAt: Date

    package init(
        id: HandoffID,
        authorAgentID: AgentInstanceID,
        authorRoleSlug: String,
        recipientAgentID: AgentInstanceID? = nil,
        status: HandoffOutcomeStatus,
        headline: String,
        anchorCount: Int = 0,
        openRiskCount: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.authorAgentID = authorAgentID
        self.authorRoleSlug = authorRoleSlug
        self.recipientAgentID = recipientAgentID
        self.status = status
        self.headline = headline
        self.anchorCount = max(0, anchorCount)
        self.openRiskCount = max(0, openRiskCount)
        self.createdAt = createdAt
    }
}

/// Полный иммутабельный конверт хэндоффа на доске `SessionHandoffBlackboard`.
package struct HandoffEnvelope: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: HandoffID
    package let sessionID: UUID
    package let authorAgentID: AgentInstanceID
    package let authorRoleSlug: String
    package let recipientAgentID: AgentInstanceID?
    package let status: HandoffOutcomeStatus
    package let headline: String
    package let summary: String
    package let bodyBlobReference: SessionBlobReference?
    package let exactAnchors: [HandoffExactAnchor]
    package let openRisks: [String]
    package let modifiedRelativePaths: [String]
    package let createdAt: Date

    package init(
        id: HandoffID,
        sessionID: UUID,
        authorAgentID: AgentInstanceID,
        authorRoleSlug: String,
        recipientAgentID: AgentInstanceID? = nil,
        status: HandoffOutcomeStatus,
        headline: String,
        summary: String,
        bodyBlobReference: SessionBlobReference? = nil,
        exactAnchors: [HandoffExactAnchor] = [],
        openRisks: [String] = [],
        modifiedRelativePaths: [String] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sessionID = sessionID
        self.authorAgentID = authorAgentID
        self.authorRoleSlug = authorRoleSlug
        self.recipientAgentID = recipientAgentID
        self.status = status
        self.headline = headline
        self.summary = summary
        self.bodyBlobReference = bodyBlobReference
        self.exactAnchors = exactAnchors
        self.openRisks = openRisks
        self.modifiedRelativePaths = modifiedRelativePaths
        self.createdAt = createdAt
    }

    /// Возвращает копию конверта с обновлённым текстом `summary` и ссылкой на внешний блоб.
    package func replacingBody(
        summary: String,
        bodyBlobReference: SessionBlobReference?
    ) -> HandoffEnvelope {
        HandoffEnvelope(
            id: id,
            sessionID: sessionID,
            authorAgentID: authorAgentID,
            authorRoleSlug: authorRoleSlug,
            recipientAgentID: recipientAgentID,
            status: status,
            headline: headline,
            summary: summary,
            bodyBlobReference: bodyBlobReference,
            exactAnchors: exactAnchors,
            openRisks: openRisks,
            modifiedRelativePaths: modifiedRelativePaths,
            createdAt: createdAt
        )
    }

    /// Проецирует полный конверт в компактный паспорт чипа (`HandoffChipProjection`).
    package func makeChipProjection() -> HandoffChipProjection {
        let clampedHeadline = String(headline.prefix(AgentToolTokens.handoffHeadlineMaxLength))
        return HandoffChipProjection(
            id: id,
            authorAgentID: authorAgentID,
            authorRoleSlug: authorRoleSlug,
            recipientAgentID: recipientAgentID,
            status: status,
            headline: clampedHeadline,
            anchorCount: exactAnchors.count,
            openRiskCount: openRisks.count,
            createdAt: createdAt
        )
    }
}
