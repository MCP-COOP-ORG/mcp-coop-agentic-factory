//
//  ShadowExecutionModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели гибридной политики маршрутизации песочницы (`SandboxRoutingPolicy`) и спекулятивного теневого прогона APFS Copy-on-Write (`ShadowExecutionDelta`, `ShadowDryRunOutcome`) без зависимости от UI-фреймворков (AC-5, AC-6, AC-7, AC-8 / Clean Architecture / Sendable)
//

import Foundation

/// Канонический псевдоним ошибки нарушения файловой границы песочницы (`AC-2`, `AC-3`, `AC-6`).
public typealias PathBoundaryError = SandboxExecutionError

// MARK: - Политика маршрутизации контуров изоляции (AC-5, AC-7)

/// Пользовательская политика распределения терминальных команд между `Tier 1 (Seatbelt)` и `Tier 2 (Micro-VM)` (`AC-5`, `AC-7`).
///
/// - `.autoHybrid` (`default`): нативные тулчейны macOS (`swift`, `xcodebuild`, `git`) идут в `Seatbelt`,
///   интерпретаторы/пакетные менеджеры/скрипты идут в `Micro-VM` при установленном образе с бесшовным фолбэком в `Seatbelt`.
/// - `.seatbeltOnly`: все команды принудительно исполняются в нативном контуре macOS `Seatbelt`.
/// - `.preferMicroVM`: все команды (кроме требующих macOS SDK тулчейнов) маршрутизируются в `Micro-VM`
///   с честным fail-closed отказом `.microVMRuntimeUnavailable`, если локальный образ не установлен.
nonisolated public enum SandboxRoutingPolicy: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case autoHybrid
    case seatbeltOnly
    case preferMicroVM

    public static let defaultValue: SandboxRoutingPolicy = .autoHybrid

    public var id: String { rawValue }
}

// MARK: - Спекулятивная файловая дельта теневого прогона APFS CoW (AC-6, AC-8)

/// Неизменяемый слепок файловых мутаций, произведённых командой внутри эфемерного APFS Copy-on-Write клона (`AC-6`, `AC-8`).
///
/// Удерживает путь к `shadowRootPath` до момента явного `Apply` (`commitDeltaToWorkspace`) или `Discard` (`discardShadowWorkspace`),
/// если дельта непуста и требует ревью пользователя (`requiresManualReview == true`).
nonisolated public struct ShadowExecutionDelta: Codable, Sendable, Equatable, Hashable, Identifiable {
    /// Порог суммарного числа затронутых файлов, свыше которого дельта принудительно отправляется на ручное ревью (`> 5`).
    public static let manualReviewChangedFilesThreshold: Int = 5

    public let id: UUID
    public let sessionID: UUID
    public let commandLine: String
    public let executedTier: SandboxTier
    public let shadowRootPath: String
    public let createdRelativePaths: [String]
    public let modifiedRelativePaths: [String]
    public let deletedRelativePaths: [String]
    public let requiresManualReview: Bool
    public let createdAt: Date

    /// URL эфемерного теневого клона `~/.mcp-coop/sandbox/shadow/<UUID>`.
    public var shadowRootURL: URL {
        URL(fileURLWithPath: shadowRootPath, isDirectory: true)
    }

    /// Общее количество созданных, изменённых и удалённых файлов в рамках теневого прогона.
    public var totalChangedFilesCount: Int {
        createdRelativePaths.count + modifiedRelativePaths.count + deletedRelativePaths.count
    }

    /// Признак отсутствия каких-либо файловых изменений после выполнения команды.
    public var isEmpty: Bool {
        totalChangedFilesCount == 0
    }

    /// Количество созданных файлов (`+N` в баннере ревью `AC-8`).
    public var createdCount: Int { createdRelativePaths.count }

    /// Количество модифицированных файлов (`~M` в баннере ревью `AC-8`).
    public var modifiedCount: Int { modifiedRelativePaths.count }

    /// Количество удалённых файлов (`-K` в баннере ревью `AC-8`).
    public var deletedCount: Int { deletedRelativePaths.count }

    public init(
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

    /// Позволяет определить, следует ли запрашивать ручное подтверждение для указанных списков изменений (`100% DRY`).
    public static func computeRequiresManualReview(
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

// MARK: - Составной результат теневого прогона команды (AC-6)

/// Результат выполнения команды внутри эфемерного теневого клона APFS CoW: потоки процесса и вычисленная файловая дельта (`AC-6`).
nonisolated public struct ShadowDryRunOutcome: Sendable, Equatable {
    public let executionResult: SandboxExecutionResult
    public let delta: ShadowExecutionDelta

    public init(
        executionResult: SandboxExecutionResult,
        delta: ShadowExecutionDelta
    ) {
        self.executionResult = executionResult
        self.delta = delta
    }
}
