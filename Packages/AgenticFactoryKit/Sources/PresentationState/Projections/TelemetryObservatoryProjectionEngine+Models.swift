// ABOUTME: PresentationState/Projections/TelemetryObservatoryProjectionEngine+Models.swift
// ROLE: Сбор и группировка шагов телеметрии по привязанным моделям и слотам когнитивного пайплайна.
// BOUNDARIES: Чистые nonisolated-функции без состояния, SwiftUI, Swift Charts, сетевых вызовов и I/O.
// CONTEXT: Выделяет агрегацию моделей и слотов из TelemetryObservatoryProjectionEngine для соблюдения потолка строк.

package import Domain
import Foundation

extension TelemetryObservatoryProjectionEngine {
    struct ModelRingLayoutOptions {
        let pinnedModelKeys: [String]
        let orderedModelKeys: [String]
        let referenceDate: Date
    }

    struct ModelSlotAccumulator {
        let modelKey: String
        let modelID: String
        let modelDisplayName: String
        let providerKind: String
        var boundSlots: [AgentModelModuleKind]
    }

    static func collectModelsAndSteps(
        allSteps: [AgentTelemetryStepRecord],
        boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor]
    ) -> ([String: ModelSlotAccumulator], [String: [AgentTelemetryStepRecord]]) {
        var modelsByKey: [String: ModelSlotAccumulator] = [:]

        for slot in AgentModelModuleKind.allCases {
            guard let descriptor = boundModelsBySlot[slot] else { continue }
            let key = LLMModelCapabilitiesTokens.makeModelKey(
                provider: descriptor.provider,
                modelID: descriptor.modelIdentifier
            )
            if var existing = modelsByKey[key] {
                if !existing.boundSlots.contains(slot) {
                    existing.boundSlots.append(slot)
                }
                modelsByKey[key] = existing
            } else {
                modelsByKey[key] = ModelSlotAccumulator(
                    modelKey: key,
                    modelID: descriptor.modelIdentifier,
                    modelDisplayName: descriptor.title,
                    providerKind: descriptor.provider,
                    boundSlots: [slot]
                )
            }
        }

        var stepsByModelKey: [String: [AgentTelemetryStepRecord]] = [:]
        for step in allSteps {
            let key = LLMModelCapabilitiesTokens.makeModelKey(provider: step.providerKind, modelID: step.modelID)
            stepsByModelKey[key, default: []].append(step)
            if modelsByKey[key] == nil {
                modelsByKey[key] = ModelSlotAccumulator(
                    modelKey: key,
                    modelID: step.modelID,
                    modelDisplayName: step.modelDisplayName,
                    providerKind: step.providerKind,
                    boundSlots: []
                )
            }
        }

        return (modelsByKey, stepsByModelKey)
    }
}
