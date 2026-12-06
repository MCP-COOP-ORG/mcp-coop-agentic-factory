// ABOUTME: Domain/Entities/ModelReadinessModels.swift
// ROLE: Чистые доменные типы паспорта готовности LLM-модели и шагов role-specific проверки (THK/DEC/EXC).
// BOUNDARIES: Запрещены UI-фреймворки, сетевой I/O и локализованные строки AppStrings; только Sendable-модели.
// CONTEXT: Единый контракт данных между EngineRuntime (ModelReadinessProbeService), PresentationState и FeatureSettings.

package import Foundation

/// Итоговый статус готовности модели к работе в выбранной когнитивной роли.
package enum ModelReadinessStatus: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case passed
    case warning
    case failed
}

/// Тип отдельной проверки готовности модели под конкретную роль когнитивного конвейера.
package enum ModelReadinessProbeStepKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case connectivity
    case decisionRouting
    case toolSchemaCompliance
    case parallelToolCalling
    case structuredPlanning

    /// Возвращает упорядоченный набор проверок для указанной когнитивной роли.
    package static func steps(for role: AgentModelModuleKind) -> [Self] {
        switch role {
        case .thinking:
            [.connectivity, .structuredPlanning]
        case .decision:
            [.connectivity, .decisionRouting]
        case .execution:
            [.connectivity, .toolSchemaCompliance, .parallelToolCalling]
        }
    }
}

/// Текущее состояние выполнения отдельного шага проверки готовности модели.
package enum ModelReadinessProbeStepStatus: String, Sendable, Equatable, Hashable, Codable {
    case pending
    case running
    case passed
    case warning
    case failed
}

/// Типизированный код сбоя или предупреждения проверки готовности модели без привязки к UI-текстам.
package enum ModelReadinessProbeFailureCode: String, Sendable, Equatable, Hashable, Codable {
    case missingAPIKey
    case invalidEndpoint
    case authenticationFailed
    case rateLimited
    case timeout
    case networkError
    case emptyResponse
    case invalidToolArguments
    case missingParallelToolCalls
    case invalidDecisionOutput
    case invalidPlanFormat
    case cancelled
    case providerError
}

/// Результат выполнения одного шага проверки готовности модели.
package struct ModelReadinessProbeStepResult: Identifiable, Sendable, Equatable, Hashable, Codable {
    package var id: ModelReadinessProbeStepKind {
        kind
    }

    package let kind: ModelReadinessProbeStepKind
    package let status: ModelReadinessProbeStepStatus
    package let latencyMs: Int?
    package let failureCode: ModelReadinessProbeFailureCode?
    package let diagnosticDetail: String?

    package init(
        kind: ModelReadinessProbeStepKind,
        status: ModelReadinessProbeStepStatus,
        latencyMs: Int? = nil,
        failureCode: ModelReadinessProbeFailureCode? = nil,
        diagnosticDetail: String? = nil
    ) {
        self.kind = kind
        self.status = status
        self.latencyMs = latencyMs
        self.failureCode = failureCode
        self.diagnosticDetail = diagnosticDetail
    }
}

/// Запрос на запуск проверки готовности модели перед сохранением в каталог.
package struct ModelReadinessProbeRequest: Sendable, Equatable, Hashable {
    package let model: LLMModelDescriptor
    package let apiKeyOverride: String?
    package let timeoutSeconds: Double

    package init(
        model: LLMModelDescriptor,
        apiKeyOverride: String? = nil,
        timeoutSeconds: Double = 30.0
    ) {
        self.model = model
        self.apiKeyOverride = apiKeyOverride
        self.timeoutSeconds = timeoutSeconds
    }
}

/// Сохранённый паспорт готовности модели для конкретной когнитивной роли.
package struct ModelReadinessPassport: Sendable, Equatable, Hashable, Codable {
    package let role: AgentModelModuleKind
    package let status: ModelReadinessStatus
    package let averageLatencyMs: Int?
    package let checkedAt: Date
    package let steps: [ModelReadinessProbeStepResult]

    package init(
        role: AgentModelModuleKind,
        status: ModelReadinessStatus,
        averageLatencyMs: Int? = nil,
        checkedAt: Date = Date(),
        steps: [ModelReadinessProbeStepResult] = []
    ) {
        self.role = role
        self.status = status
        self.averageLatencyMs = averageLatencyMs
        self.checkedAt = checkedAt
        self.steps = steps
    }

    /// Проверяет, соответствует ли сохранённый паспорт текущей выбранной роли модели.
    package func isValid(for currentRole: AgentModelModuleKind) -> Bool {
        role == currentRole
    }

    /// Вычисляет итоговый паспорт на основе завершённых шагов проверки.
    package static func aggregate(
        role: AgentModelModuleKind,
        steps: [ModelReadinessProbeStepResult],
        checkedAt: Date = Date()
    ) -> Self {
        let status: ModelReadinessStatus =
            if steps.contains(where: { $0.status == .failed }) {
                .failed
            } else if steps
                .contains(where: { $0.status == .warning || $0.status == .pending || $0.status == .running }) {
                .warning
            } else {
                .passed
            }

        let latencies = steps.compactMap(\.latencyMs)
        let averageLatencyMs: Int? =
            latencies.isEmpty ? nil : latencies.reduce(0, +) / latencies.count

        return Self(
            role: role,
            status: status,
            averageLatencyMs: averageLatencyMs,
            checkedAt: checkedAt,
            steps: steps
        )
    }
}

/// Снимок прогресса выполнения проверки готовности модели для реактивного UI.
package struct ModelReadinessProbeProgress: Sendable, Equatable {
    package let role: AgentModelModuleKind
    package let steps: [ModelReadinessProbeStepResult]
    package let isCompleted: Bool
    package let passport: ModelReadinessPassport?

    package init(
        role: AgentModelModuleKind,
        steps: [ModelReadinessProbeStepResult],
        isCompleted: Bool = false,
        passport: ModelReadinessPassport? = nil
    ) {
        self.role = role
        self.steps = steps
        self.isCompleted = isCompleted
        self.passport = passport
    }
}
