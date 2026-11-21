// ABOUTME: Domain/ValueObjects/ShadowExecutionModels.swift
// ROLE: Модели маршрутизации песочницы (SandboxRoutingPolicy) и теневого прогона CoW (ShadowExecutionDelta).
// BOUNDARIES: Запрещены файловые I/O вызовы APFS clonefile и git worktree.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Канонический псевдоним ошибки нарушения файловой границы песочницы.
package typealias PathBoundaryError = SandboxExecutionError

/// Пользовательская политика распределения терминальных команд между Seatbelt и Micro-VM.
package enum SandboxRoutingPolicy: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case autoHybrid
    case seatbeltOnly
    case preferMicroVM

    package static let defaultValue: SandboxRoutingPolicy = .autoHybrid

    package var id: String {
        rawValue
    }
}

/// Неизменяемый слепок файловых мутаций теневого прогона APFS Copy-on-Write.
package struct ShadowExecutionDelta: Codable, Sendable, Equatable, Hashable, Identifiable {
    package static let manualReviewChangedFilesThreshold: Int = 5

    package let id: UUID
    package let sessionID: UUID
    package let commandLine: String
    package let executedTier: SandboxTier
    package let shadowRootPath: String
    package let createdRelativePaths: [String]
    package let modifiedRelativePaths: [String]
    package let deletedRelativePaths: [String]
    package let requiresManualReview: Bool
    package let createdAt: Date

    package var shadowRootURL: URL {
        URL(fileURLWithPath: shadowRootPath, isDirectory: true)
    }

    package var totalChangedFilesCount: Int {
        createdRelativePaths.count + modifiedRelativePaths.count + deletedRelativePaths.count
    }

    package var isEmpty: Bool {
        totalChangedFilesCount == 0
    }

    package var createdCount: Int {
        createdRelativePaths.count
    }

    package var modifiedCount: Int {
        modifiedRelativePaths.count
    }

    package var deletedCount: Int {
        deletedRelativePaths.count
    }

    package init(
        id: UUID = UUID(),
        sessionID: UUID,
        commandLine: String,
        executedTier: SandboxTier,
        shadowRootPath: String,
        createdRelativePaths: [String] = [],
        modifiedRelativePaths: [String] = [],
        deletedRelativePaths: [String] = [],
        forceManualReview: Bool = false,
        createdAt: Date = Date()
    ) {
        let sortedCreated = Array(Set(createdRelativePaths)).sorted()
        let sortedModified = Array(Set(modifiedRelativePaths)).sorted()
        let sortedDeleted = Array(Set(deletedRelativePaths)).sorted()
        let totalCount = sortedCreated.count + sortedModified.count + sortedDeleted.count

        self.id = id
        self.sessionID = sessionID
        self.commandLine = commandLine
        self.executedTier = executedTier
        self.shadowRootPath = shadowRootPath
        self.createdRelativePaths = sortedCreated
        self.modifiedRelativePaths = sortedModified
        self.deletedRelativePaths = sortedDeleted
        self.requiresManualReview = forceManualReview
            || !sortedDeleted.isEmpty
            || totalCount > Self.manualReviewChangedFilesThreshold
        self.createdAt = createdAt
    }

    /// Определяет, требуется ли ручное подтверждение для указанных списков изменений.
    package static func computeRequiresManualReview(
        createdCount: Int,
        modifiedCount: Int,
        deletedCount: Int,
        forceManualReview: Bool = false
    ) -> Bool {
        forceManualReview
            || deletedCount > 0
            || (createdCount + modifiedCount + deletedCount) > manualReviewChangedFilesThreshold
    }
}

/// Составной результат теневого прогона команды: потоки процесса и файловая дельта.
package struct ShadowDryRunOutcome: Sendable, Equatable {
    package let executionResult: SandboxExecutionResult
    package let delta: ShadowExecutionDelta

    package init(
        executionResult: SandboxExecutionResult,
        delta: ShadowExecutionDelta
    ) {
        self.executionResult = executionResult
        self.delta = delta
    }
}
