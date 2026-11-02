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
/// Делегирует управление капсульной сортировкой, скролл-маской и потоком записей в `InspectorTabFeatureViewModel<AgentLogLevel>`
/// через `InspectorStreamTabViewModelDelegating` (Zero Boilerplate / 100% DRY).
@Observable
@MainActor
public final class AgentLogsViewModel: InspectorStreamTabViewModelDelegating {
    public typealias Item = AgentLogEntry

    public static var primarySampleIDs: Set<UUID> {
        AgentLogSampleCatalog.primarySampleIDs
    }

    public static func makeDefaultSampleItems() -> [AgentLogEntry] {
        defaultSampleEntries()
    }

    /// Унифицированная модель капсульной сортировки, фильтрации и скролл-маски вкладки (`DRY`).
    public let tabViewModel: InspectorTabFeatureViewModel<AgentLogLevel>

    /// Пользовательский (переопределённый или динамически накопленный) список записей логов.
    /// Если `nil`, отображается реактивно локализуемый стартовый набор из 14 перемешанных демонстрационных записей.
    public var customItemsStorage: [AgentLogEntry]?

    /// Полный упорядоченный сверху вниз список записей логов ИИ-агента.
    public var entries: [AgentLogEntry] {
        streamItems
    }

    /// Отфильтрованный список записей логов согласно выбранному в верхней капсуле статусу (`All` или конкретный `AgentLogLevel`).
    public var filteredEntries: [AgentLogEntry] {
        filteredStreamItems
    }

    public init(
        criteria: [AgentLogLevel] = Array(AgentLogLevel.allCases),
        resetAccessibilityID: String? = nil,
        sortBarAccessibilityID: String? = nil,
        contentAccessibilityID: String? = nil,
        pickerConfig: AppSegmentedPickerConfig = .sortBarIconOnly,
        initialCriterion: AgentLogLevel? = nil,
        initialEntries: [AgentLogEntry]? = nil,
        onSortChanged: ((AppSortOption<AgentLogLevel>) -> Void)? = nil
    ) {
        self.tabViewModel = InspectorTabFeatureViewModel(
            criteria: criteria,
            resetAccessibilityID: resetAccessibilityID,
            sortBarAccessibilityID: sortBarAccessibilityID,
            contentAccessibilityID: contentAccessibilityID,
            pickerConfig: pickerConfig,
            initialCriterion: initialCriterion,
            onSortChanged: onSortChanged
        )
        self.customItemsStorage = initialEntries
    }

    // MARK: - Управление потоком логов

    /// Заменяет текущий список записей логов на переданный массив.
    public func setEntries(_ newEntries: [AgentLogEntry]) {
        replaceStreamItems(newEntries)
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
        customItemsStorage = current
        return entry
    }

    /// Сбрасывает поток логов к демонстрационному набору по умолчанию (14 перемешанных логов).
    public func resetToDefaultEntries() {
        resetStreamToDefaultItems()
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
        AgentLogSampleCatalog.blueprints.map { blueprint in
            AgentLogEntry(
                id: blueprint.id,
                level: blueprint.level,
                actorTag: blueprint.actorTag,
                message: sampleMessage(for: blueprint.level)
            )
        }
    }
}
