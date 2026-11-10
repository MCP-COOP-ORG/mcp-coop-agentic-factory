//
//  LLMModelCatalogConfiguration.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Конфигурация каталога моделей LLM, приоритет профильных моделей по тегам ([THK], [DEC], [EXC]), цепочки фолбэка и управление дефолтной моделью (SDD AC-10, AC-11 / Clean Architecture / DIP / Sendable)
//

import Foundation

// MARK: - AC-2, AC-4, AC-6, AC-10, AC-11: Конфигурация каталога моделей и цепочек фолбэка

/// Полная конфигурация каталога подключённых моделей и активных цепочек фолбэка по агентам и когнитивным модулям.
nonisolated public struct LLMModelCatalogConfiguration: Sendable, Equatable, Hashable, Codable {
    /// Список всех зарегистрированных пользователем моделей.
    public var models: [LLMModelDescriptor]

    /// Привязки активных моделей: `[agentCode: [moduleKindRaw: [orderedModelUUIDs]]]`.
    /// Порядок ID в массиве определяет приоритет: первый элемент — основная модель, последующие — цепочка фолбэка.
    public var moduleChainsByAgent: [String: [String: [UUID]]]

    public init(
        models: [LLMModelDescriptor] = [],
        moduleChainsByAgent: [String: [String: [UUID]]] = [:]
    ) {
        self.models = models
        self.moduleChainsByAgent = moduleChainsByAgent
    }

    /// Глобальная модель по умолчанию: модель с флагом `isDefault == true` или первая модель в каталоге.
    public var defaultModel: LLMModelDescriptor? {
        models.first(where: \.isDefault) ?? models.first
    }

    // MARK: - AC-10: Профильные модели по тегу когнитивного модуля и авто-цепочки

    /// Возвращает все зарегистрированные модели, у которых рекомендованный тег совпадает с указанным модулем (`recommendedTag == module`).
    public func profileModels(for module: AgentModelModuleKind) -> [LLMModelDescriptor] {
        models.filter { $0.recommendedTag == module }
    }

    /// Проверяет, зарегистрирована ли в каталоге хотя бы одна профильная модель для указанного модуля.
    public func hasProfileModels(for module: AgentModelModuleKind) -> Bool {
        !profileModels(for: module).isEmpty
    }

    /// Возвращает автоматически определяемый список ID моделей для модуля:
    /// - Если у модуля есть собственные профильные модели (`profileModels`), возвращает их ID (все они включаются в цепочку фолбэка).
    /// - Если собственных профильных моделей нет, возвращает ID дефолтной модели (`[defaultModel.id]`), либо пустой массив.
    public func defaultAutomaticModelIDs(for module: AgentModelModuleKind) -> [UUID] {
        let profileIDs = profileModels(for: module).map(\.id)
        if !profileIDs.isEmpty {
            return profileIDs
        }
        return defaultModel.map { [$0.id] } ?? []
    }

    /// Возвращает явно сохранённый пользователем массив ID моделей для агента и модуля, либо `nil`, если модуль ещё не настраивался вручную.
    /// Позволяет отличить ненастроенный модуль (`nil` -> авто-подстановка профильных моделей или `defaultModel`)
    /// от явно выключенного пользователем (`.some([])` -> `Models (0)` без скрытого фолбэка — `AC-1`).
    public func customConfiguredModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID]? {
        guard let rawIDs = moduleChainsByAgent[actorTag.code]?[module.rawValue] else {
            return nil
        }
        let registeredIDs = Set(models.map(\.id))
        return rawIDs.filter { registeredIDs.contains($0) }
    }

    /// Возвращает список активных ID моделей для указанного агента и модуля:
    /// - если пользователь явно настраивал модуль (включая явное выключение всех тумблеров до `[]`), возвращает ровно этот список;
    /// - если модуль ещё не настраивался (`nil`), возвращает `defaultAutomaticModelIDs(for: module)` (`AC-10`).
    public func explicitModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID] {
        if let customIDs = customConfiguredModelIDs(for: actorTag, module: module) {
            return customIDs
        }
        return defaultAutomaticModelIDs(for: module)
    }

    /// Проверяет, включена ли конкретная модель в активную цепочку указанного агента и модуля (`AC-1`).
    public func isModelExplicitlyEnabled(_ modelID: UUID, for actorTag: AgentActorTag, module: AgentModelModuleKind) -> Bool {
        explicitModelIDs(for: actorTag, module: module).contains(modelID)
    }

    /// Разрешает упорядоченную активную цепочку моделей для выполнения запроса и отображения на плитке (`AC-1`, `AC-10`):
    /// 1. Если для модуля явно задан список моделей (даже пустой `[]` при выключенном тумблере), возвращает ровно эти модели без скрытого фолбэка.
    /// 2. Если модуль ещё не настраивался (`nil`), возвращает профильные модели или `defaultModel` по правилу `AC-10`.
    /// 3. Иначе возвращает пустой список (`Not Connected` / `Models (0)`).
    public func resolvedActiveChain(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [LLMModelDescriptor] {
        let activeIDs = explicitModelIDs(for: actorTag, module: module)
        guard !activeIDs.isEmpty else {
            return []
        }
        let modelMap = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
        return activeIDs.compactMap { modelMap[$0] }
    }

    /// Определяет, должен ли отображаться бейдж `Default` для модели:
    /// - В общей таблице каталога (`module == nil`, например `Settings -> Models`) бейдж отображается, если `model.isDefault == true`.
    /// - В контексте конкретного модуля (`let module`, например в поповере `[THK]`/`[DEC]`/`[EXC]`) бейдж `Default`
    ///   отображается только если у этого модуля нет ни одной собственной профильной модели (`model.isDefault && !hasProfileModels(for: module)`).
    public func shouldDisplayDefaultBadge(for model: LLMModelDescriptor, inModule module: AgentModelModuleKind? = nil) -> Bool {
        if let module {
            return model.isDefault && !hasProfileModels(for: module)
        }
        return model.isDefault
    }

    // MARK: - AC-11: Сортировка моделей для поповера когнитивного модуля

    /// Сортирует модели для отображения во всплывающем окне когнитивного модуля (`AC-11`):
    /// 1. Первыми идут все активные (включённые) для `(actorTag, module)` модели в точном порядке их цепочки `explicitModelIDs`.
    /// 2. Далее идут неактивные модели, у которых `model.recommendedTag == module` (в порядке каталога).
    /// 3. В конце идут остальные неактивные модели (сначала `isDefault`, затем остальные в порядке каталога).
    public func sortedModelsForModulePopover(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [LLMModelDescriptor] {
        let activeIDs = explicitModelIDs(for: actorTag, module: module)
        let activeIDSet = Set(activeIDs)
        let modelMap = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })

        let activeModels: [LLMModelDescriptor] = activeIDs.compactMap { modelMap[$0] }
        let inactiveModels = models.filter { !activeIDSet.contains($0.id) }

        let inactiveProfileModels = inactiveModels.filter { $0.recommendedTag == module }
        let otherInactiveModels = inactiveModels.filter { $0.recommendedTag != module }
        let otherInactiveDefaultModels = otherInactiveModels.filter(\.isDefault)
        let otherInactiveNonDefaultModels = otherInactiveModels.filter { !$0.isDefault }

        return activeModels + inactiveProfileModels + otherInactiveDefaultModels + otherInactiveNonDefaultModels
    }

    // MARK: - Модификация каталога и синхронизация цепочек (AC-10, AC-12)

    /// Добавляет или обновляет модель в каталоге с сохранением инварианта единственности дефолтной модели
    /// и адаптивной синхронизацией цепочек фолбэка по агентам (`AC-10`, `AC-12`).
    public mutating func upsertModel(_ descriptor: LLMModelDescriptor) {
        let previousDescriptor = models.first(where: { $0.id == descriptor.id })
        let wasCatalogEmpty = models.isEmpty
        var updatedDescriptor = descriptor
        if wasCatalogEmpty {
            updatedDescriptor.isDefault = true
        }

        if updatedDescriptor.isDefault {
            for index in models.indices {
                models[index].isDefault = false
            }
        }

        if let index = models.firstIndex(where: { $0.id == updatedDescriptor.id }) {
            models[index] = updatedDescriptor
        } else {
            models.append(updatedDescriptor)
        }

        if !models.isEmpty && !models.contains(where: \.isDefault) {
            models[0].isDefault = true
        }

        if wasCatalogEmpty {
            moduleChainsByAgent.removeAll()
            return
        }

        let targetTag = updatedDescriptor.recommendedTag
        let oldTag = previousDescriptor?.recommendedTag

        // Обновление moduleChainsByAgent для всех агентов:
        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules

            // б) Если модель редактировалась и сменила тег, удаляем её из старого модуля:
            if let oldTag, oldTag != targetTag, var oldChain = updatedModules[oldTag.rawValue] {
                oldChain.removeAll(where: { $0 == updatedDescriptor.id })
                if oldChain.isEmpty {
                    updatedModules.removeValue(forKey: oldTag.rawValue)
                } else {
                    updatedModules[oldTag.rawValue] = oldChain
                }
            }

            // а) Если у модуля descriptor.recommendedTag ранее хранился фоллбэк на чужую Default-модель
            // (непустая цепочка состояла только из моделей с recommendedTag != descriptor.recommendedTag),
            // эта устаревшая запись удаляется, чтобы модуль автоматически переключился на свою профильную модель!
            if let targetChain = updatedModules[targetTag.rawValue], !targetChain.isEmpty {
                let modelMap = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
                let allForeign = targetChain.allSatisfy { id in
                    guard let m = modelMap[id] else { return true }
                    return m.recommendedTag != targetTag
                }
                if allForeign {
                    updatedModules.removeValue(forKey: targetTag.rawValue)
                }
            }

            // б) В целевом модуле targetTag модель автоматически добавляется в непустую цепочку (при добавлении новой или смене тега):
            if var targetChain = updatedModules[targetTag.rawValue],
               !targetChain.isEmpty,
               !targetChain.contains(updatedDescriptor.id) {
                targetChain.append(updatedDescriptor.id)
                updatedModules[targetTag.rawValue] = targetChain
            }

            moduleChainsByAgent[agentCode] = updatedModules
        }
    }

    /// Очищает устаревшие авто-записи `[defaultModel.id]` у тех модулей, для которых в каталоге есть собственные профильные модели (`AC-10`).
    public mutating func normalizeStaleForeignDefaultChains() {
        guard let currentDefault = defaultModel else { return }
        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules
            for (moduleRaw, chain) in modules {
                guard let moduleKind = AgentModelModuleKind(rawValue: moduleRaw),
                      hasProfileModels(for: moduleKind),
                      currentDefault.recommendedTag != moduleKind,
                      chain == [currentDefault.id] else {
                    continue
                }
                updatedModules.removeValue(forKey: moduleRaw)
            }
            moduleChainsByAgent[agentCode] = updatedModules
        }
    }

    /// Назначает модель с указанным ID единственной моделью по умолчанию (`AC-10`).
    public mutating func setDefaultModel(id: UUID) {
        let previousDefaultID = defaultModel?.id
        for index in models.indices {
            models[index].isDefault = (models[index].id == id)
        }
        guard let previousDefaultID, previousDefaultID != id else {
            return
        }
        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules
            for (moduleRaw, chain) in modules where chain == [previousDefaultID] {
                if let moduleKind = AgentModelModuleKind(rawValue: moduleRaw), !hasProfileModels(for: moduleKind) {
                    updatedModules[moduleRaw] = [id]
                }
            }
            moduleChainsByAgent[agentCode] = updatedModules
        }
    }

    /// Удаляет модель из каталога и очищает ссылки на неё из цепочек всех агентов и модулей.
    public mutating func removeModel(id: UUID) {
        models.removeAll(where: { $0.id == id })

        if models.isEmpty {
            moduleChainsByAgent.removeAll()
            return
        }

        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules
            for (moduleRaw, chain) in modules {
                let filtered = chain.filter { $0 != id }
                if filtered.isEmpty {
                    updatedModules.removeValue(forKey: moduleRaw)
                } else {
                    updatedModules[moduleRaw] = filtered
                }
            }
            moduleChainsByAgent[agentCode] = updatedModules
        }

        if !models.isEmpty && !models.contains(where: \.isDefault) {
            models[0].isDefault = true
        }
    }

    /// Включает или выключает модель в цепочке указанного агента и модуля (`AC-1`, `AC-4`).
    /// При первом изменении отталкивается от текущей разрешённой цепочки (`explicitModelIDs`),
    /// поэтому выключение тумблера у модели записывает явный пустой список `[]` (`Models (0)` / `Not Connected`).
    public mutating func setModelEnabled(
        _ isEnabled: Bool,
        modelID: UUID,
        for actorTag: AgentActorTag,
        module: AgentModelModuleKind
    ) {
        var agentChains = moduleChainsByAgent[actorTag.code] ?? [:]
        var chain = explicitModelIDs(for: actorTag, module: module)

        if isEnabled {
            if !chain.contains(modelID) {
                chain.append(modelID)
            }
        } else {
            chain.removeAll(where: { $0 == modelID })
        }

        agentChains[module.rawValue] = chain
        moduleChainsByAgent[actorTag.code] = agentChains
    }
}
