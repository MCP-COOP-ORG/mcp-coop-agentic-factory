// ABOUTME: Domain/Entities/LLMModelCatalogConfiguration.swift
// ROLE: Конфигурация каталога моделей LLM, цепочки фолбэка по агентам и привязка по тегам [THK, DEC, EXC].
// BOUNDARIES: Запрещены хранение API-ключей в Keychain, сетевые вызовы и привязка к UI-вьюхам.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Полная конфигурация каталога подключённых моделей и активных цепочек фолбэка по агентам и модулям.
package struct LLMModelCatalogConfiguration: Sendable, Equatable, Hashable, Codable {
    package var models: [LLMModelDescriptor]
    package var moduleChainsByAgent: [String: [String: [UUID]]]

    package init(
        models: [LLMModelDescriptor] = [],
        moduleChainsByAgent: [String: [String: [UUID]]] = [:]
    ) {
        self.models = models
        self.moduleChainsByAgent = moduleChainsByAgent
    }

    /// Глобальная модель по умолчанию: модель с флагом `isDefault == true` или первая модель в каталоге.
    package var defaultModel: LLMModelDescriptor? {
        models.first(where: \.isDefault) ?? models.first
    }

    private var modelsByID: [UUID: LLMModelDescriptor] {
        Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
    }

    /// Возвращает все зарегистрированные модели, у которых рекомендованный тег совпадает с указанным модулем.
    package func profileModels(for module: AgentModelModuleKind) -> [LLMModelDescriptor] {
        models.filter { $0.recommendedTag == module }
    }

    /// Проверяет, зарегистрирована ли в каталоге хотя бы одна профильная модель для указанного модуля.
    package func hasProfileModels(for module: AgentModelModuleKind) -> Bool {
        !profileModels(for: module).isEmpty
    }

    /// Возвращает автоматически определяемый список ID моделей для модуля.
    package func defaultAutomaticModelIDs(for module: AgentModelModuleKind) -> [UUID] {
        let profileIDs = profileModels(for: module).map(\.id)
        if !profileIDs.isEmpty {
            return profileIDs
        }
        if module == .decision {
            return []
        }
        return defaultModel.map { [$0.id] } ?? []
    }

    /// Возвращает явно сохранённый пользователем массив ID моделей для агента и модуля.
    package func customConfiguredModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID]? {
        guard let rawIDs = moduleChainsByAgent[actorTag.code]?[module.rawValue] else {
            return nil
        }
        let registeredIDs = Set(models.map(\.id))
        return rawIDs.filter { registeredIDs.contains($0) }
    }

    /// Возвращает список активных ID моделей для указанного агента и модуля.
    package func explicitModelIDs(for actorTag: AgentActorTag, module: AgentModelModuleKind) -> [UUID] {
        if let customIDs = customConfiguredModelIDs(for: actorTag, module: module) {
            return customIDs
        }
        if actorTag.isSubAgent, module == .execution {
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

    /// Проверяет, включена ли конкретная модель в активную цепочку указанного агента и модуля.
    package func isModelExplicitlyEnabled(_ modelID: UUID, for actorTag: AgentActorTag,
                                          module: AgentModelModuleKind) -> Bool {
        explicitModelIDs(for: actorTag, module: module).contains(modelID)
    }

    /// Разрешает упорядоченную активную цепочку моделей для выполнения запроса.
    package func resolvedActiveChain(for actorTag: AgentActorTag,
                                     module: AgentModelModuleKind) -> [LLMModelDescriptor] {
        let activeIDs = explicitModelIDs(for: actorTag, module: module)
        guard !activeIDs.isEmpty else {
            return []
        }
        let lookup = modelsByID
        return activeIDs.compactMap { lookup[$0] }
    }

    /// Определяет, должен ли отображаться бейдж `Default` для модели.
    package func shouldDisplayDefaultBadge(for model: LLMModelDescriptor,
                                           inModule module: AgentModelModuleKind? = nil) -> Bool {
        if let module {
            if module == .decision {
                return false
            }
            return model.isDefault && !hasProfileModels(for: module)
        }
        return model.isDefault
    }

    /// Сортирует модели для отображения во всплывающем окне когнитивного модуля.
    package func sortedModelsForModulePopover(for actorTag: AgentActorTag,
                                              module: AgentModelModuleKind) -> [LLMModelDescriptor] {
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

    /// Добавляет или обновляет модель в каталоге с сохранением инварианта единственности дефолтной модели.
    package mutating func upsertModel(_ descriptor: LLMModelDescriptor) {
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

        if !models.isEmpty, !models.contains(where: \.isDefault) {
            models[0].isDefault = true
        }

        if wasCatalogEmpty {
            moduleChainsByAgent.removeAll()
            return
        }

        let targetTag = updatedDescriptor.recommendedTag
        let oldTag = previousDescriptor?.recommendedTag

        normalizeStaleForeignDefaultChains()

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

    /// Очищает устаревшие авто-записи чужих моделей у тех модулей, где есть собственные профильные модели.
    package mutating func normalizeStaleForeignDefaultChains() {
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

    /// Назначает модель с указанным ID единственной моделью по умолчанию.
    package mutating func setDefaultModel(id: UUID) {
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
    package mutating func removeModel(id: UUID) {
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

        if !models.isEmpty, !models.contains(where: \.isDefault) {
            models[0].isDefault = true
        }
    }

    /// Включает или выключает модель в цепочке указанного агента и модуля.
    package mutating func setModelEnabled(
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
