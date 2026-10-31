//
//  AgentLogsViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/AgentLogs/ViewModels
//  Изолированная ViewModel фичи потока логов работы ИИ-агента (AgentLogs): хранение, фильтрация по статусам и скролл-маска (SOLID / SRP / DRY / @Observable)
//

import Foundation
import Observation

/// Изолированная ViewModel фичи потока логов ИИ-агента (`Features/AgentLogs`),
/// встраиваемая во вкладку `Logs` панели инспектора (`InspectorView`).
/// Делегирует управление капсульной сортировкой и скролл-маской в `InspectorTabFeatureViewModel<AgentLogLevel>`
/// через `InspectorTabViewModelDelegating` (Zero Boilerplate / 100% DRY).
@Observable
@MainActor
public final class AgentLogsViewModel: InspectorTabViewModelDelegating {
    // MARK: - Стабильные идентификаторы и конфигурация демонстрационных записей (14 перемешанных логов)
    private enum DefaultSampleIDs {
        static let firstSuccess = UUID(uuidString: "10000000-0000-0000-0000-000000000001") ?? UUID()
        static let firstInfo = UUID(uuidString: "10000000-0000-0000-0000-000000000002") ?? UUID()
        static let firstWarning = UUID(uuidString: "10000000-0000-0000-0000-000000000003") ?? UUID()
        static let firstError = UUID(uuidString: "10000000-0000-0000-0000-000000000004") ?? UUID()
        static let extra05 = UUID(uuidString: "10000000-0000-0000-0000-000000000005") ?? UUID()
        static let extra06 = UUID(uuidString: "10000000-0000-0000-0000-000000000006") ?? UUID()
        static let extra07 = UUID(uuidString: "10000000-0000-0000-0000-000000000007") ?? UUID()
        static let extra08 = UUID(uuidString: "10000000-0000-0000-0000-000000000008") ?? UUID()
        static let extra09 = UUID(uuidString: "10000000-0000-0000-0000-000000000009") ?? UUID()
        static let extra10 = UUID(uuidString: "10000000-0000-0000-0000-000000000010") ?? UUID()
        static let extra11 = UUID(uuidString: "10000000-0000-0000-0000-000000000011") ?? UUID()
        static let extra12 = UUID(uuidString: "10000000-0000-0000-0000-000000000012") ?? UUID()
        static let extra13 = UUID(uuidString: "10000000-0000-0000-0000-000000000013") ?? UUID()
        static let extra14 = UUID(uuidString: "10000000-0000-0000-0000-000000000014") ?? UUID()

        static let primarySampleIDs: Set<UUID> = [
            firstSuccess,
            firstInfo,
            firstWarning,
            firstError
        ]
    }

    private struct SampleBlueprint: Sendable {
        let id: UUID
        let level: AgentLogLevel
        let actorTag: AgentActorTag
    }

    /// Перемешанный поток из 14 демонстрационных записей (4 базовых + 10 дополнительных) с разными ролями `[MA]` и `[SA-1..4]`.
    private static let sampleBlueprints: [SampleBlueprint] = [
        SampleBlueprint(id: DefaultSampleIDs.firstInfo, level: .info, actorTag: .mainAgent),
        SampleBlueprint(id: DefaultSampleIDs.firstSuccess, level: .success, actorTag: .subAgent(index: 1)),
        SampleBlueprint(id: DefaultSampleIDs.firstWarning, level: .warning, actorTag: .subAgent(index: 2)),
        SampleBlueprint(id: DefaultSampleIDs.extra05, level: .info, actorTag: .subAgent(index: 1)),
        SampleBlueprint(id: DefaultSampleIDs.firstError, level: .error, actorTag: .subAgent(index: 3)),
        SampleBlueprint(id: DefaultSampleIDs.extra06, level: .success, actorTag: .mainAgent),
        SampleBlueprint(id: DefaultSampleIDs.extra07, level: .warning, actorTag: .subAgent(index: 1)),
        SampleBlueprint(id: DefaultSampleIDs.extra08, level: .info, actorTag: .subAgent(index: 4)),
        SampleBlueprint(id: DefaultSampleIDs.extra09, level: .success, actorTag: .subAgent(index: 2)),
        SampleBlueprint(id: DefaultSampleIDs.extra10, level: .error, actorTag: .mainAgent),
        SampleBlueprint(id: DefaultSampleIDs.extra11, level: .info, actorTag: .subAgent(index: 3)),
        SampleBlueprint(id: DefaultSampleIDs.extra12, level: .warning, actorTag: .mainAgent),
        SampleBlueprint(id: DefaultSampleIDs.extra13, level: .success, actorTag: .subAgent(index: 4)),
        SampleBlueprint(id: DefaultSampleIDs.extra14, level: .error, actorTag: .subAgent(index: 2))
    ]

    /// Унифицированная модель капсульной сортировки, фильтрации и скролл-маски вкладки (`DRY`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentLogLevel>

    /// Пользовательский (переопределённый или динамически накопленный) список записей логов.
    /// Если `nil`, отображается реактивно локализуемый стартовый набор из 14 перемешанных демонстрационных записей.
    private var customEntries: [AgentLogEntry]?

    /// Полный упорядоченный сверху вниз список записей логов ИИ-агента.
    public var entries: [AgentLogEntry] {
        customEntries ?? Self.defaultSampleEntries()
    }

    /// Отфильтрованный список записей логов согласно выбранному в верхней капсуле статусу (`All` или конкретный `AgentLogLevel`).
    public var filteredEntries: [AgentLogEntry] {
        tabViewModel.filterItems(entries)
    }

    public init(
        criteria: [AgentLogLevel] = Array(AgentLogLevel.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentLogLevel? = nil,
        initialEntries: [AgentLogEntry]? = nil
    ) {
        self.tabViewModel = InspectorTabFeatureViewModel(
            criteria: criteria,
            resetAccessibilityID: resetAccessibilityID,
            sortBarAccessibilityID: sortBarAccessibilityID,
            contentAccessibilityID: contentAccessibilityID,
            pickerConfig: pickerConfig,
            initialCriterion: initialCriterion
        )
        self.customEntries = initialEntries
    }

    // MARK: - Управление потоком логов

    /// Заменяет текущий список записей логов на переданный массив.
    public func setEntries(_ newEntries: [AgentLogEntry]) {
        customEntries = newEntries
    }

    /// Добавляет новую запись лога в поток (сверху вниз в конец текущего списка).
    @discardableResult
    public func appendEntry(
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        message: String
    ) -> AgentLogEntry? {
        guard let sanitizedMessage = message.trimmedNonEmpty else {
            return nil
        }
        var current = entries
        let entry = AgentLogEntry(level: level, actorTag: actorTag, message: sanitizedMessage)
        current.append(entry)
        customEntries = current
        return entry
    }

    /// Сбрасывает поток логов к демонстрационному набору по умолчанию (14 перемешанных логов).
    public func resetToDefaultEntries() {
        customEntries = nil
        tabViewModel.resetScrollFadeState()
    }

    /// Возвращает стабильный идентификатор доступности (`accessibilityIdentifier`) для строки лога (`DRY` через `AgentLogLevel.rowAccessibilityID`).
    public func rowAccessibilityID(for entry: AgentLogEntry) -> String {
        if DefaultSampleIDs.primarySampleIDs.contains(entry.id) {
            return entry.level.rowAccessibilityID
        }
        return AppAccessibilityIDs.inspectorLogsRowPrefix + entry.id.uuidString
    }

    /// Возвращает локализованный демонстрационный текст для указанного уровня лога (`DRY`).
    public static func sampleMessage(for level: AgentLogLevel) -> String {
        switch level {
        case .success:
            return AppStrings.agentLogsSampleSuccess
        case .info:
            return AppStrings.agentLogsSampleInfo
        case .warning:
            return AppStrings.agentLogsSampleWarning
        case .error:
            return AppStrings.agentLogsSampleError
        }
    }

    /// Формирует стартовый перемешанный демонстрационный набор из 14 логов (`Success`, `Info`, `Warning`, `Error`)
    /// с ролями главного агента (`[MA]`) и саб-агентов (`[SA-1..4]`), реактивно локализуемый через `AppStrings`.
    public static func defaultSampleEntries() -> [AgentLogEntry] {
        sampleBlueprints.map { blueprint in
            AgentLogEntry(
                id: blueprint.id,
                level: blueprint.level,
                actorTag: blueprint.actorTag,
                message: sampleMessage(for: blueprint.level)
            )
        }
    }
}
