// ABOUTME: EngineRuntime/Caching/ToolOutputReadCacheStore.swift
// ROLE: Потокобезопасное SHA-256 хранилище дедупликации повторных чтений Контура #4 с LRU-квотами и мгновенной инвалидацией при мутациях.
// BOUNDARIES: Nonisolated-класс на базе MutexBox; запрещены файловый или сетевой I/O и зависимость от SwiftUI.
// CONTEXT: Обслуживает AgentToolDispatcher и исполнители инструментов чтения (read_file, query_context), заменяя неизменные выводы компактными заглушками в пределах квот веток и байтов.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасное хранилище детерминированного `SHA-256` кеша операций чтения (`read_file`, `query_context`) на базе
/// `MutexBox`.
package final class ToolOutputReadCacheStore: Sendable {
    private struct CacheEntryKey: Hashable, Sendable {
        let toolName: String
        let targetKey: String
    }

    private struct CacheEntryValue: Sendable {
        let stepIndex: Int
        let contentSHA256: String
        var accessSequence: UInt64
        let estimatedBytes: Int
    }

    private struct BranchReadCacheState: Sendable {
        var entries: [CacheEntryKey: CacheEntryValue] = [:]
        var currentStepIndex: Int = 0
        var pendingHitsCount: Int = 0
        var pendingSavedTokens: Int = 0
        var lastAccessSequence: UInt64 = 0
    }

    private struct CacheRegistry: Sendable {
        var branches: [AgentBranchCacheKey: BranchReadCacheState] = [:]
        var nextAccessSequence: UInt64 = 0
        var totalEstimatedBytes: Int = 0
        let maxBranches: Int
        let maxEntriesPerBranch: Int
        let maxTotalBytes: Int

        mutating func nextSequence() -> UInt64 {
            nextAccessSequence &+= 1
            return nextAccessSequence
        }

        mutating func removeEntry(_ entryKey: CacheEntryKey, from branchKey: AgentBranchCacheKey) {
            guard var branch = branches[branchKey],
                  let removed = branch.entries.removeValue(forKey: entryKey) else { return }
            totalEstimatedBytes = max(0, totalEstimatedBytes - removed.estimatedBytes)
            branches[branchKey] = branch
        }

        mutating func removeBranch(_ branchKey: AgentBranchCacheKey) {
            guard let removed = branches.removeValue(forKey: branchKey) else { return }
            let branchBytes = removed.entries.values.reduce(0) { $0 + $1.estimatedBytes }
            totalEstimatedBytes = max(0, totalEstimatedBytes - branchBytes)
        }

        mutating func enforceQuotas(preserving pinnedBranchKey: AgentBranchCacheKey?) {
            if let pinnedBranchKey, var branch = branches[pinnedBranchKey] {
                while branch.entries.count > maxEntriesPerBranch {
                    guard let victim = branch.entries.min(by: {
                        $0.value.accessSequence < $1.value.accessSequence
                    }) else { break }
                    branch.entries.removeValue(forKey: victim.key)
                    totalEstimatedBytes = max(0, totalEstimatedBytes - victim.value.estimatedBytes)
                }
                branches[pinnedBranchKey] = branch
            }

            while branches.count > maxBranches {
                let candidateKeys = branches.keys.filter { $0 != pinnedBranchKey }
                guard let victimBranch = candidateKeys.min(by: {
                    (branches[$0]?.lastAccessSequence ?? 0) < (branches[$1]?.lastAccessSequence ?? 0)
                }) else { break }
                removeBranch(victimBranch)
            }

            while totalEstimatedBytes > maxTotalBytes {
                guard let victim = findOldestEntryAcrossBranches() else { break }
                removeEntry(victim.entryKey, from: victim.branchKey)
            }
        }

        private func findOldestEntryAcrossBranches() -> (branchKey: AgentBranchCacheKey, entryKey: CacheEntryKey)? {
            var best: (branchKey: AgentBranchCacheKey, entryKey: CacheEntryKey, seq: UInt64)?
            for (branchKey, branch) in branches {
                for (entryKey, value) in branch.entries {
                    if best == nil || value.accessSequence < (best?.seq ?? UInt64.max) {
                        best = (branchKey, entryKey, value.accessSequence)
                    }
                }
            }
            return best.map { ($0.branchKey, $0.entryKey) }
        }
    }

    private let state: MutexBox<CacheRegistry>

    package init(
        maxBranches: Int = AgentCacheTokens.toolReadCacheMaxBranches,
        maxEntriesPerBranch: Int = AgentCacheTokens.toolReadCacheMaxEntriesPerBranch,
        maxTotalBytes: Int = AgentCacheTokens.toolReadCacheMaxTotalBytes
    ) {
        self.state = MutexBox(CacheRegistry(
            maxBranches: max(1, maxBranches),
            maxEntriesPerBranch: max(1, maxEntriesPerBranch),
            maxTotalBytes: max(1, maxTotalBytes)
        ))
    }

    /// Проверяет возможность замены вывода неизменного инструмента чтения на компактную заглушку Контура #4.
    package func deduplicateIfUnchanged(
        branch: AgentBranchCacheKey,
        stepIndex: Int,
        toolName: String,
        targetKey: String,
        freshOutput: String,
        fileModificationGuardSHA256: String? = nil
    ) -> (output: String, wasCacheHit: Bool, savedTokens: Int) {
        let contentSHA256 = Self.resolveContentDigest(
            content: freshOutput,
            guardSHA256: fileModificationGuardSHA256
        )
        let shortHash = String(contentSHA256.prefix(AgentCacheTokens.shortHashPrefixLength))
        let branchKey = branch
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)

        return state.withLock { registry in
            let seq = registry.nextSequence()
            var branch = registry.branches[branchKey] ?? BranchReadCacheState()
            branch.lastAccessSequence = seq

            if var cached = branch.entries[entryKey],
               cached.contentSHA256 == contentSHA256,
               cached.stepIndex <= stepIndex {
                cached.accessSequence = seq
                branch.entries[entryKey] = cached
                registry.branches[branchKey] = branch
                let stub = AgentCacheTokens.makeReadCacheStub(shortHash: shortHash, stepIndex: cached.stepIndex)
                let originalTokens = HarnessTokens.estimateTokens(for: freshOutput)
                let stubTokens = HarnessTokens.estimateTokens(for: stub)
                guard originalTokens > stubTokens else {
                    return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
                }
                return (output: stub, wasCacheHit: true, savedTokens: originalTokens - stubTokens)
            }

            let estimatedBytes = entryKey.toolName.utf8.count + entryKey.targetKey.utf8.count + contentSHA256.utf8.count
            if let old = branch.entries[entryKey] {
                registry.totalEstimatedBytes = max(0, registry.totalEstimatedBytes - old.estimatedBytes)
            }
            branch.entries[entryKey] = CacheEntryValue(
                stepIndex: stepIndex,
                contentSHA256: contentSHA256,
                accessSequence: seq,
                estimatedBytes: estimatedBytes
            )
            registry.totalEstimatedBytes += estimatedBytes
            registry.branches[branchKey] = branch
            registry.enforceQuotas(preserving: branchKey)
            return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
        }
    }

    /// Прогревает `SHA-256` кэш чтения для инжектированных `@`-меншенов без инкремента `pendingHitsCount`.
    package func seedPreloadedRead(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKinds: [AgentModelModuleKind] = AgentModelModuleKind.allCases,
        toolName: String,
        targetKey: String,
        content: String,
        fileModificationGuardSHA256: String? = nil
    ) {
        let contentSHA256 = Self.resolveContentDigest(
            content: content,
            guardSHA256: fileModificationGuardSHA256
        )
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)
        let estimatedBytes = entryKey.toolName.utf8.count + entryKey.targetKey.utf8.count + contentSHA256.utf8.count

        state.withLock { registry in
            for moduleKind in moduleKinds {
                let seq = registry.nextSequence()
                let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
                var branch = registry.branches[branchKey] ?? BranchReadCacheState()
                branch.lastAccessSequence = seq
                let stepIndex = max(1, branch.currentStepIndex)
                if let old = branch.entries[entryKey] {
                    registry.totalEstimatedBytes = max(0, registry.totalEstimatedBytes - old.estimatedBytes)
                }
                branch.entries[entryKey] = CacheEntryValue(
                    stepIndex: stepIndex,
                    contentSHA256: contentSHA256,
                    accessSequence: seq,
                    estimatedBytes: estimatedBytes
                )
                registry.totalEstimatedBytes += estimatedBytes
                registry.branches[branchKey] = branch
                registry.enforceQuotas(preserving: branchKey)
            }
        }
    }

    /// Инвалидирует записи `read_file` для затронутого пути и все записи `query_context` в сессии.
    package func invalidateFile(sessionID: UUID, relativePath: String) {
        let normalized = Self.normalizeRelativePath(relativePath)
        state.withLock { registry in
            for (branchKey, branch) in registry.branches where branchKey.sessionID == sessionID {
                for entryKey in branch.entries.keys {
                    if entryKey.toolName == AgentToolTokens.readFileToolName {
                        let entryPath = entryKey.targetKey
                            .components(separatedBy: AgentCacheTokens.hashFragmentSeparator)
                            .first ?? entryKey.targetKey
                        if Self.normalizeRelativePath(entryPath) == normalized {
                            registry.removeEntry(entryKey, from: branchKey)
                        }
                    } else if entryKey.toolName == AgentToolTokens.queryContextToolName {
                        registry.removeEntry(entryKey, from: branchKey)
                    }
                }
            }
        }
    }

    /// Очищает кеш чтений ветки при выполнении `run_command` или после компакции Контуром #5, сохраняя счётчик шагов.
    package func invalidateBranchOnCommandOrCompaction(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind
    ) {
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        state.withLock { registry in
            guard var branch = registry.branches[branchKey] else { return }
            let branchBytes = branch.entries.values.reduce(0) { $0 + $1.estimatedBytes }
            registry.totalEstimatedBytes = max(0, registry.totalEstimatedBytes - branchBytes)
            branch.entries.removeAll()
            registry.branches[branchKey] = branch
        }
    }

    package func invalidateSession(_ sessionID: UUID) {
        state.withLock { registry in
            let keys = registry.branches.keys.filter { $0.sessionID == sessionID }
            for key in keys {
                registry.removeBranch(key)
            }
        }
    }

    package func invalidateAgent(sessionID: UUID, actorTag: AgentActorTag) {
        state.withLock { registry in
            let keys = registry.branches.keys.filter { $0.sessionID == sessionID && $0.actorTag == actorTag }
            for key in keys {
                registry.removeBranch(key)
            }
        }
    }

    package func invalidateAll() {
        state.withLock { registry in
            registry.branches.removeAll()
            registry.totalEstimatedBytes = 0
        }
    }

    /// Возвращает накопленные попадания и сэкономленные токены за предыдущий шаг и продвигает счётчик шага ветки.
    package func consumePendingReadMetricsAndAdvanceStep(
        branchKey: AgentBranchCacheKey
    ) -> (hitsCount: Int, savedTokens: Int) {
        state.withLock { registry in
            var branch = registry.branches[branchKey] ?? BranchReadCacheState()
            branch.currentStepIndex += 1
            let hits = branch.pendingHitsCount
            let saved = branch.pendingSavedTokens
            branch.pendingHitsCount = 0
            branch.pendingSavedTokens = 0
            registry.branches[branchKey] = branch
            return (hits, saved)
        }
    }

    package func currentStepIndex(for branchKey: AgentBranchCacheKey) -> Int {
        state.withLock { registry in
            max(1, registry.branches[branchKey]?.currentStepIndex ?? 1)
        }
    }

    package func recordReadCacheHit(branchKey: AgentBranchCacheKey, savedTokens: Int) {
        state.withLock { registry in
            var branch = registry.branches[branchKey] ?? BranchReadCacheState()
            branch.pendingHitsCount += 1
            branch.pendingSavedTokens += max(0, savedTokens)
            registry.branches[branchKey] = branch
        }
    }

    /// Формирует канонический ключ выборки для `read_file` (`path#startLine-endLine`).
    package static func makeReadFileTargetKey(
        path: String,
        startLine: Int? = nil,
        endLine: Int? = nil
    ) -> String {
        let normalizedPath = normalizeRelativePath(path)
        let hashSep = AgentCacheTokens.hashFragmentSeparator
        let dashSep = AgentCacheTokens.rangeDashSeparator
        if let start = startLine, let end = endLine {
            return "\(normalizedPath)\(hashSep)\(start)\(dashSep)\(end)"
        } else if let start = startLine {
            return "\(normalizedPath)\(hashSep)\(start)\(dashSep)"
        } else {
            return normalizedPath
        }
    }

    /// Формирует канонический ключ выборки для `query_context` (`query#depth#includeAST`).
    package static func makeQueryContextTargetKey(
        query: String,
        depth: Int? = nil,
        // swiftlint:disable:next discouraged_optional_boolean
        includeAST: Bool? = nil
    ) -> String {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDepth = depth ?? AgentCacheTokens.defaultQueryDepth
        let resolvedAST = includeAST ?? AgentCacheTokens.defaultIncludeAST
        let sep = AgentCacheTokens.hashFragmentSeparator
        return "\(normalizedQuery)\(sep)\(resolvedDepth)\(sep)\(resolvedAST)"
    }

    private static func resolveContentDigest(content: String, guardSHA256: String?) -> String {
        if let guardSHA = guardSHA256, !guardSHA.isEmpty {
            if guardSHA.count == AgentCacheTokens.sha256HexLength, guardSHA.allSatisfy(\.isHexDigit) {
                return guardSHA.lowercased()
            }
            return SHA256Digest.hex(for: guardSHA)
        }
        return SHA256Digest.hex(for: content)
    }

    private static func normalizeRelativePath(_ path: String) -> String {
        var trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasPrefix(AgentCacheTokens.slashPrefix) || trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) {
            if trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.dotSlashPrefix.count))
            } else if trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.slashPrefix.count))
            }
        }
        return trimmed
    }
}
