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

    private var modelsByID: [UUID: LLMModelDescriptor] {
        Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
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

    /// Возвращает автоматически определяемый список ID моделей для модуля (`AC-10`, `con-runtime-decisions-api AC-2`):
    /// - Если у модуля есть собственные профильные модели (`profileModels`), возвращает их ID (все они включаются в цепочку фолбэка).
    /// - Для негенеративного слота `.decision` (`[DEC]`) никогда не подставляет генеративную `defaultModel` (возвращает `[]` при отсутствии профильных моделей).
    /// - Для `.thinking` и `.execution` при отсутствии профильных моделей возвращает ID дефолтной модели (`[defaultModel.id]`), либо пустой массив.
    public func defaultAutomaticModelIDs(for module: AgentModelModuleKind) -> [UUID] {
        let profileIDs = profileModels(for: module).map(\.id)
        if !profileIDs.isEmpty {
            return profileIDs
        }
        if module == .decision {
            return []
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

    /// Возвращает список активных ID моделей для указанного агента и модуля (`AC-7`, `AC-10`, `100% DRY`):
    /// - если пользователь явно настраивал модуль для этого агента (включая явное выключение всех тумблеров до `[]`), возвращает ровно этот список;
    /// - для ненастроенного слота `[LOOP]` (`.execution`) у резидентного саб-агента динамически наследует цепочку `[MA]` (сначала выделенный `.execution`, иначе `.thinking`, иначе авто-цепочку);
    /// - для всех остальных ненастроенных модулей возвращает `defaultAutomaticModelIDs(for: module)`.
    public func explicitModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID] {
        if let customIDs = customConfiguredModelIDs(for: actorTag, module: module) {
            return customIDs
        }
        if actorTag.isSubAgent && module == .execution {
            let mainCustomExec = customConfiguredModelIDs(for: .mainAgent, module: .execution) ?? []
            let hasDedicatedMainExecution = !mainCustomExec.isEmpty || hasProfileModels(for: .execution)
            if hasDedicatedMainExecution {
                let mainExecIDs = explicitModelIDs(for: .mainAgent, module: .execution)
                if !mainExecIDs.isEmpty {
                    return mainExecIDs
                }
            }
            let mainThinkingIDs = explicitModelIDs(for: .mainAgent, module: .thinking)
            if !mainThinkingIDs.isEmpty {
                return mainThinkingIDs
            }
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
        let lookup = modelsByID
        return activeIDs.compactMap { lookup[$0] }
    }

    /// Определяет, должен ли отображаться бейдж `Default` для модели:
    /// - В общей таблице каталога (`module == nil`, например `Settings -> Models`) бейдж отображается, если `model.isDefault == true`.
    /// - В контексте конкретного модуля (`let module`, например в поповере `[THK]`/`[DEC]`/`[EXC]`) бейдж `Default`
    ///   отображается только если у этого модуля нет ни одной собственной профильной модели (`model.isDefault && !hasProfileModels(for: module)`).
    public func shouldDisplayDefaultBadge(for model: LLMModelDescriptor, inModule module: AgentModelModuleKind? = nil) -> Bool {
        if let module {
            if module == .decision {
                return false
            }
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
        let lookup = modelsByID

        let activeModels: [LLMModelDescriptor] = activeIDs.compactMap { lookup[$0] }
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

        // 1. Очищаем устаревшие фолбэк-цепочки из чужих моделей у модулей, получивших собственные профильные модели:
        normalizeStaleForeignDefaultChains()

        // 2. Синхронизируем цепочки при смене тега или добавлении новой профильной модели в уже настроенную цепочку:
        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules

            if let oldTag, oldTag != targetTag, var oldChain = updatedModules[oldTag.rawValue] {
                oldChain.removeAll(where: { $0 == updatedDescriptor.id })
                if oldChain.isEmpty {
                    updatedModules.removeValue(forKey: oldTag.rawValue)
                } else {
                    updatedModules[oldTag.rawValue] = oldChain
                }
            }

            if var targetChain = updatedModules[targetTag.rawValue],
               !targetChain.isEmpty,
               !targetChain.contains(updatedDescriptor.id) {
                targetChain.append(updatedDescriptor.id)
                updatedModules[targetTag.rawValue] = targetChain
            }

            moduleChainsByAgent[agentCode] = updatedModules
        }
    }

    /// Очищает устаревшие авто-записи чужих моделей (например, `[defaultModel.id]`) у тех модулей,
    /// для которых в каталоге присутствуют собственные профильные модели (`AC-10` / `100% DRY`).
    public mutating func normalizeStaleForeignDefaultChains() {
        let lookup = modelsByID
        for (agentCode, modules) in moduleChainsByAgent {
            var updatedModules = modules
            for (moduleRaw, chain) in modules where !chain.isEmpty {
                guard let moduleKind = AgentModelModuleKind(rawValue: moduleRaw),
                      hasProfileModels(for: moduleKind) else {
                    continue
                }
                let allForeign = chain.allSatisfy { id in
                    guard let model = lookup[id] else { return true }
                    return model.recommendedTag != moduleKind
                }
                if allForeign {
                    updatedModules.removeValue(forKey: moduleRaw)
                }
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
                if let moduleKind = AgentModelModuleKind(rawValue: moduleRaw),
                   moduleKind != .decision,
                   !hasProfileModels(for: moduleKind) {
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
