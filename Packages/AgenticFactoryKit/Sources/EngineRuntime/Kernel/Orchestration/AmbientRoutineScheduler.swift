// ABOUTME: EngineRuntime/Kernel/Orchestration/AmbientRoutineScheduler.swift
// ROLE: Ограниченный планировщик опциональных фоновых проверок дрейфа контекста с ContinuousClock и паузой при активном ходе.
// BOUNDARIES: Nonisolated actor; ноль сетевых/LLM-вызовов, ноль мутаций файлов, макс. 1 параллельная рутина.
// CONTEXT: Запускает 0-токенную проверку дрейфа графа контекста при opt-in пользователя и публикует статусы в AgentEventBus.

package import Domain
package import Foundation

/// Результат быстрой оффлайн-проверки дрейфа `.context/` для проекта.
package struct AmbientRoutineDriftCheckResult: Sendable, Equatable {
    package let isDriftDetected: Bool
    package let summary: String?

    package init(isDriftDetected: Bool, summary: String? = nil) {
        self.isDriftDetected = isDriftDetected
        self.summary = summary
    }
}

/// Актор-планировщик фоновых ambient-рутин проверки дрейфа `.context/` с кулдауном на `ContinuousClock`.
package actor AmbientRoutineScheduler {
    package static let maxConcurrentRoutines = 1

    private enum Tokens {
        static let contextDirectoryName = ".context"
        static let contextIndexFileName = "index.md"
        static let obsidianDirectoryName = ".obsidian"
        static let snapshotFileName = "scan-snapshot.json"
        static let swiftExtension = "swift"
        static let sourcesDirectoryCandidates = ["Sources", "Packages"]
        static let missingIndexSummary = "Missing .context/index.md"
        static let missingSnapshotSummary = "Missing .context/.obsidian/scan-snapshot.json"
        static let staleSnapshotSummary = "Context snapshot is older than Swift sources"
    }

    private let clock = ContinuousClock()
    private let isUserTurnActive: @Sendable () async -> Bool
    private let runDriftCheck: @Sendable (_ projectRootURL: URL) async -> AmbientRoutineDriftCheckResult
    private let onStatusChanged: @Sendable (_ projectID: UUID, _ status: AmbientRoutineStatus) async -> Void

    private var activeTasksByProjectID: [UUID: Task<Void, Never>] = [:]
    private var lastRunInstantByProjectID: [UUID: ContinuousClock.Instant] = [:]
    private var isRunningAnyRoutine: Bool = false
    private var isShutDown: Bool = false

    package init(
        isUserTurnActive: @escaping @Sendable () async -> Bool,
        runDriftCheck: @escaping @Sendable (_ projectRootURL: URL) async -> AmbientRoutineDriftCheckResult = {
            AmbientRoutineScheduler.defaultContextDriftCheck(projectRootURL: $0)
        },
        onStatusChanged: @escaping @Sendable (_ projectID: UUID, _ status: AmbientRoutineStatus) async -> Void
    ) {
        self.isUserTurnActive = isUserTurnActive
        self.runDriftCheck = runDriftCheck
        self.onStatusChanged = onStatusChanged
    }

    /// Планирует проверку дрейфа контекста для проекта с учётом opt-in политики, кулдауна и активного хода.
    package func scheduleCheck(
        projectID: UUID,
        projectRootURL: URL,
        policy: AmbientRoutinePolicy
    ) async {
        guard !isShutDown else { return }

        guard policy.isEnabled else {
            await cancel(projectID: projectID)
            guard !isShutDown else { return }
            await onStatusChanged(projectID, AmbientRoutineStatus(projectID: projectID, state: .idle))
            return
        }

        if let lastInstant = lastRunInstantByProjectID[projectID] {
            let cooldown = Duration.seconds(AmbientRoutinePolicy.clampedCooldown(policy.cooldownSeconds))
            if clock.now - lastInstant < cooldown {
                return
            }
        }

        if await isUserTurnActive() {
            guard !isShutDown else { return }
            await onStatusChanged(
                projectID,
                AmbientRoutineStatus(projectID: projectID, state: .pausedForActiveTurn)
            )
            return
        }

        guard !isShutDown, !isRunningAnyRoutine, activeTasksByProjectID.count < Self.maxConcurrentRoutines else {
            return
        }

        isRunningAnyRoutine = true
        let task = Task { [weak self] in
            guard let self else { return }
            await self.executeRoutine(projectID: projectID, projectRootURL: projectRootURL)
        }
        activeTasksByProjectID[projectID] = task
    }

    /// Отменяет активную фоновую рутину указанного проекта и дожидается её завершения.
    package func cancel(projectID: UUID) async {
        lastRunInstantByProjectID.removeValue(forKey: projectID)
        let task = activeTasksByProjectID.removeValue(forKey: projectID)
        task?.cancel()
        await task?.value
        if activeTasksByProjectID.isEmpty {
            isRunningAnyRoutine = false
        }
    }

    /// Завершает планировщик, отменяя все активные задачи и дожидаясь их полного останова.
    package func shutdown() async {
        isShutDown = true
        lastRunInstantByProjectID.removeAll()
        let tasks = Array(activeTasksByProjectID.values)
        activeTasksByProjectID.removeAll()
        for task in tasks {
            task.cancel()
        }
        for task in tasks {
            await task.value
        }
        isRunningAnyRoutine = false
    }

    /// Базовая 0-токенная оффлайн-проверка наличия `.context/index.md` и актуальности `scan-snapshot.json`.
    package nonisolated static func defaultContextDriftCheck(
        projectRootURL: URL
    ) -> AmbientRoutineDriftCheckResult {
        let fileManager = FileManager.default
        let contextURL = projectRootURL.appendingPathComponent(Tokens.contextDirectoryName, isDirectory: true)
        guard (try? contextURL.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
            return AmbientRoutineDriftCheckResult(isDriftDetected: false)
        }

        let indexURL = contextURL.appendingPathComponent(Tokens.contextIndexFileName, isDirectory: false)
        guard fileManager.fileExists(atPath: indexURL.path) else {
            return AmbientRoutineDriftCheckResult(
                isDriftDetected: true,
                summary: Tokens.missingIndexSummary
            )
        }

        let snapshotURL = contextURL
            .appendingPathComponent(Tokens.obsidianDirectoryName, isDirectory: true)
            .appendingPathComponent(Tokens.snapshotFileName, isDirectory: false)
        guard let snapshotAttrs = try? fileManager.attributesOfItem(atPath: snapshotURL.path),
              let snapshotDate = snapshotAttrs[.modificationDate] as? Date else {
            return AmbientRoutineDriftCheckResult(
                isDriftDetected: true,
                summary: Tokens.missingSnapshotSummary
            )
        }

        if let latestSourceDate = latestSwiftSourceModificationDate(in: projectRootURL, fileManager: fileManager),
           latestSourceDate > snapshotDate {
            return AmbientRoutineDriftCheckResult(
                isDriftDetected: true,
                summary: Tokens.staleSnapshotSummary
            )
        }
        return AmbientRoutineDriftCheckResult(isDriftDetected: false)
    }

    // MARK: - Внутреннее выполнение

    private func executeRoutine(projectID: UUID, projectRootURL: URL) async {
        defer { finishRoutine(projectID: projectID) }
        guard !Task.isCancelled, !isShutDown else { return }

        await onStatusChanged(projectID, AmbientRoutineStatus(projectID: projectID, state: .running))
        guard !Task.isCancelled, !isShutDown else { return }

        let checkResult = await runDriftCheck(projectRootURL)
        guard !Task.isCancelled, !isShutDown else { return }

        lastRunInstantByProjectID[projectID] = clock.now
        let finalState: AmbientRoutineState = checkResult.isDriftDetected ? .driftDetected : .clean
        await onStatusChanged(
            projectID,
            AmbientRoutineStatus(
                projectID: projectID,
                state: finalState,
                driftSummary: checkResult.summary,
                lastCheckedAt: Date()
            )
        )
    }

    private func finishRoutine(projectID: UUID) {
        activeTasksByProjectID.removeValue(forKey: projectID)
        if activeTasksByProjectID.isEmpty {
            isRunningAnyRoutine = false
        }
    }

    private nonisolated static func latestSwiftSourceModificationDate(
        in projectRootURL: URL,
        fileManager: FileManager
    ) -> Date? {
        var latestDate: Date?
        for folderName in Tokens.sourcesDirectoryCandidates {
            let candidateRoot = projectRootURL.appendingPathComponent(folderName, isDirectory: true)
            guard let enumerator = fileManager.enumerator(
                at: candidateRoot,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }
            while let fileURL = enumerator.nextObject() as? URL {
                guard fileURL.pathExtension == Tokens.swiftExtension,
                      let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]),
                      let modDate = values.contentModificationDate else {
                    continue
                }
                latestDate = latestDate.map { max($0, modDate) } ?? modDate
            }
        }
        return latestDate
    }
}
