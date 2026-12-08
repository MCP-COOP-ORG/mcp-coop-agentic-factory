// ABOUTME: PresentationState/DiagnosticsStore+LogFeed.swift
// ROLE: Единая проекция ленты логов (Activity + Security Audit), 5-видовая фильтрация и настраиваемая сортировка.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/WebKit/Engine* и модификация доменных моделей в Domain.
// CONTEXT: Расширение DiagnosticsStore в модуле PresentationState пакета AgenticFactoryKit.

package import Domain
package import Foundation

/// Пять категорий фильтрации единой ленты логов: четыре уровня активности и события безопасности.
package enum DiagnosticsLogFilterKind: String, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case success
    case info
    case warning
    case error
    case security

    package var id: String {
        rawValue
    }

    package var activityLevel: AgentLogLevel? {
        switch self {
        case .success: .success
        case .info: .info
        case .warning: .warning
        case .error: .error
        case .security: nil
        }
    }
}

/// Порядок сортировки единой ленты логов по реальным полям и тегам записей.
package enum DiagnosticsLogSortOrder: String, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case newest
    case oldest
    case severity
    case actor

    package var id: String {
        rawValue
    }
}

/// Элемент объединённой ленты логов правого сайдбара (запись активности или событие аудита безопасности).
package enum DiagnosticsLogFeedItem: Identifiable, Sendable, Equatable {
    case activity(AgentLogEntry)
    case security(SecurityAuditEvent)

    private enum SortRankTokens {
        static let criticalSeverity = 4
        static let warningSeverity = 3
        static let infoSeverity = 2
        static let successSeverity = 1

        static let mainActorGroup = 0
        static let subActorGroup = 1
        static let systemActorGroup = 2
    }

    package var id: String {
        switch self {
        case let .activity(entry):
            "activity-\(entry.id.uuidString)"
        case let .security(event):
            "security-\(event.id.uuidString)"
        }
    }

    package var timestamp: Date {
        switch self {
        case let .activity(entry):
            entry.runtimeRecord.timestamp
        case let .security(event):
            event.timestamp
        }
    }

    package var filterKind: DiagnosticsLogFilterKind {
        switch self {
        case let .activity(entry):
            switch entry.level {
            case .success: .success
            case .info: .info
            case .warning: .warning
            case .error: .error
            }
        case .security:
            .security
        }
    }

    package var actorTag: AgentActorTag? {
        switch self {
        case let .activity(entry):
            entry.actorTag
        case .security:
            nil
        }
    }

    fileprivate var severityRank: Int {
        switch self {
        case let .activity(entry):
            switch entry.level {
            case .error: SortRankTokens.criticalSeverity
            case .warning: SortRankTokens.warningSeverity
            case .info: SortRankTokens.infoSeverity
            case .success: SortRankTokens.successSeverity
            }
        case let .security(event):
            event.kind.isHighSeverity
                ? SortRankTokens.criticalSeverity
                : SortRankTokens.warningSeverity
        }
    }

    fileprivate var actorSortKey: (group: Int, roleSlug: String, ordinal: Int) {
        guard let actorTag else {
            return (SortRankTokens.systemActorGroup, "", 0)
        }
        if actorTag.isDefaultRoot {
            return (SortRankTokens.mainActorGroup, actorTag.roleSlug, actorTag.ordinal)
        }
        return (SortRankTokens.subActorGroup, actorTag.roleSlug, actorTag.ordinal)
    }
}

package extension DiagnosticsStore {
    /// Единая отфильтрованная и отсортированная лента логов активности и событий безопасности.
    var filteredLogFeedItems: [DiagnosticsLogFeedItem] {
        _ = logFeedRevision
        if let cached = cachedFilteredLogFeedItems {
            return cached
        }
        let activityItems = logs.map(DiagnosticsLogFeedItem.activity)
        let securityItems = securityAuditEvents.map(DiagnosticsLogFeedItem.security)
        let filtered = (activityItems + securityItems).filter { item in
            let matchesKind = selectedLogFilter == nil || item.filterKind == selectedLogFilter
            let matchesActor = selectedActorFilter == nil || item.actorTag == selectedActorFilter
            return matchesKind && matchesActor
        }
        let sorted = sortLogFeedItems(filtered, by: logSortOrder)
        cachedFilteredLogFeedItems = sorted
        return sorted
    }

    /// Уникальные теги акторов, реально присутствующие в логах, в детерминированном порядке (`MA`, `SA-1`, `SA-2`,
    /// ...).
    var availableLogActors: [AgentActorTag] {
        _ = logFeedRevision
        if let cached = cachedAvailableLogActors {
            return cached
        }
        let computed = Self.sortedUniqueActors(logs.map(\.actorTag), including: selectedActorFilter)
        cachedAvailableLogActors = computed
        return computed
    }

    /// Уникальные теги акторов, реально присутствующие в артефактах, в детерминированном порядке.
    var availableArtifactActors: [AgentActorTag] {
        _ = artifactsRevision
        if let cached = cachedAvailableArtifactActors {
            return cached
        }
        let computed = Self.sortedUniqueActors(artifacts.map(\.actorTag), including: selectedArtifactActorFilter)
        cachedAvailableArtifactActors = computed
        return computed
    }

    /// Общее количество записей в памяти (активность + аудит безопасности).
    var totalLogCount: Int {
        logs.count + securityAuditEvents.count
    }

    private static func sortedUniqueActors(
        _ tags: [AgentActorTag],
        including selected: AgentActorTag?
    ) -> [AgentActorTag] {
        var unique = Set(tags)
        if let selected {
            unique.insert(selected)
        }
        return unique.sorted { lhs, rhs in
            if lhs.isDefaultRoot != rhs.isDefaultRoot {
                return lhs.isDefaultRoot
            }
            if lhs.roleSlug != rhs.roleSlug {
                return lhs.roleSlug < rhs.roleSlug
            }
            return lhs.ordinal < rhs.ordinal
        }
    }

    /// Очищает релевантный журнал логов с учётом активного фильтра в объединённой ленте.
    func clearUnifiedLogsPersisting() async {
        switch selectedLogFilter {
        case .security:
            await clearSecurityAuditEventsPersisting()
        case nil:
            await clearLogsPersisting()
            await clearSecurityAuditEventsPersisting()
        case .success, .info, .warning, .error:
            await clearLogsPersisting()
        }
    }

    private func sortLogFeedItems(
        _ items: [DiagnosticsLogFeedItem],
        by order: DiagnosticsLogSortOrder
    ) -> [DiagnosticsLogFeedItem] {
        items.sorted { lhs, rhs in
            switch order {
            case .newest:
                return compareNewestFirst(lhs, rhs)
            case .oldest:
                if lhs.timestamp != rhs.timestamp {
                    return lhs.timestamp < rhs.timestamp
                }
                return lhs.id < rhs.id
            case .severity:
                if lhs.severityRank != rhs.severityRank {
                    return lhs.severityRank > rhs.severityRank
                }
                return compareNewestFirst(lhs, rhs)
            case .actor:
                let lhsKey = lhs.actorSortKey
                let rhsKey = rhs.actorSortKey
                if lhsKey != rhsKey {
                    return lhsKey < rhsKey
                }
                return compareNewestFirst(lhs, rhs)
            }
        }
    }

    private func compareNewestFirst(_ lhs: DiagnosticsLogFeedItem, _ rhs: DiagnosticsLogFeedItem) -> Bool {
        if lhs.timestamp != rhs.timestamp {
            return lhs.timestamp > rhs.timestamp
        }
        return lhs.id < rhs.id
    }
}
