// ABOUTME: EngineRuntime/Caching/ToolOutputReadCacheStore.swift
// ROLE: Хранилище детерминированного SHA-256 кеша операций чтения Контура #4 и мгновенной инвалидации при мутациях.
// BOUNDARIES: Запрещены файловый I/O, сетевые вызовы и зависимость от UI/AppStrings.
// CONTEXT: Модуль EngineRuntime (Caching) пакета AgenticFactoryKit.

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
        // periphery:ignore
        let shortHash: String
    }

    private struct BranchReadCacheState: Sendable {
        var entries: [CacheEntryKey: CacheEntryValue] = [:]
        var currentStepIndex: Int = 0
        var pendingHitsCount: Int = 0
        var pendingSavedTokens: Int = 0
    }

    private let state: MutexBox<[AgentBranchCacheKey: BranchReadCacheState]>

    package init() {
        self.state = MutexBox([:])
    }

    /// Проверяет возможность замены вывода неизменного инструмента чтения на компактную заглушку Контура #4.
    // swiftlint:disable:next function_parameter_count
    package func deduplicateIfUnchanged(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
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

        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)

        return state.withLock { branches in
            var branch = branches[branchKey] ?? BranchReadCacheState()

            if let cached = branch.entries[entryKey],
               cached.contentSHA256 == contentSHA256,
               cached.stepIndex <= stepIndex {
                let stub = AgentCacheTokens.makeReadCacheStub(shortHash: shortHash, stepIndex: cached.stepIndex)
                let originalTokens = HarnessTokens.estimateTokens(for: freshOutput)
                let stubTokens = HarnessTokens.estimateTokens(for: stub)
                if originalTokens > stubTokens {
                    let saved = originalTokens - stubTokens
                    return (output: stub, wasCacheHit: true, savedTokens: saved)
                } else {
                    return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
                }
            }

            branch.entries[entryKey] = CacheEntryValue(
                stepIndex: stepIndex,
                contentSHA256: contentSHA256,
                shortHash: shortHash
            )
            branches[branchKey] = branch
            return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
        }
    }

    /// Прогревает `SHA-256` кэш чтения для инжектированных `@`-меншенов без инкремента `pendingHitsCount`.
    // periphery:ignore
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
        let shortHash = String(contentSHA256.prefix(AgentCacheTokens.shortHashPrefixLength))
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)

        state.withLock { branches in
            for moduleKind in moduleKinds {
                let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
                var branch = branches[branchKey] ?? BranchReadCacheState()
                let stepIndex = max(1, branch.currentStepIndex)
                branch.entries[entryKey] = CacheEntryValue(
                    stepIndex: stepIndex,
                    contentSHA256: contentSHA256,
                    shortHash: shortHash
                )
                branches[branchKey] = branch
            }
        }
    }

    /// Инвалидирует записи `read_file` для затронутого пути и все записи `query_context` в сессии.
    package func invalidateFile(sessionID: UUID, relativePath: String) {
        let normalized = Self.normalizeRelativePath(relativePath)
        state.withLock { branches in
            for (branchKey, var branch) in branches where branchKey.sessionID == sessionID {
                for (entryKey, _) in branch.entries {
                    if entryKey.toolName == AgentToolTokens.readFileToolName {
                        let entryPath = entryKey.targetKey
                            .components(separatedBy: AgentCacheTokens.hashFragmentSeparator)
                            .first ?? entryKey.targetKey
                        if Self.normalizeRelativePath(entryPath) == normalized {
                            _ = branch.entries.removeValue(forKey: entryKey)
                        }
                    } else if entryKey.toolName == AgentToolTokens.queryContextToolName {
                        _ = branch.entries.removeValue(forKey: entryKey)
                    }
                }
                branches[branchKey] = branch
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
        state.withLock { branches in
            guard var branch = branches[branchKey] else { return }
            branch.entries.removeAll()
            branches[branchKey] = branch
        }
    }

    package func invalidateSession(_ sessionID: UUID) {
        state.withLock { branches in
            branches = branches.filter { $0.key.sessionID != sessionID }
        }
    }

    package func invalidateAgent(sessionID: UUID, actorTag: AgentActorTag) {
        state.withLock { branches in
            branches = branches.filter { key, _ in
                !(key.sessionID == sessionID && key.actorTag == actorTag)
            }
        }
    }

    // periphery:ignore
    package func invalidateAll() {
        state.withLock { branches in
            branches.removeAll()
        }
    }

    /// Возвращает накопленные попадания и сэкономленные токены за предыдущий шаг и продвигает счётчик шага ветки.
    package func consumePendingReadMetricsAndAdvanceStep(
        branchKey: AgentBranchCacheKey
    ) -> (hitsCount: Int, savedTokens: Int) {
        state.withLock { branches in
            var branch = branches[branchKey] ?? BranchReadCacheState()
            branch.currentStepIndex += 1
            let hits = branch.pendingHitsCount
            let saved = branch.pendingSavedTokens
            branch.pendingHitsCount = 0
            branch.pendingSavedTokens = 0
            branches[branchKey] = branch
            return (hits, saved)
        }
    }

    package func currentStepIndex(for branchKey: AgentBranchCacheKey) -> Int {
        state.withLock { branches in
            max(1, branches[branchKey]?.currentStepIndex ?? 1)
        }
    }

    package func recordReadCacheHit(branchKey: AgentBranchCacheKey, savedTokens: Int) {
        state.withLock { branches in
            var branch = branches[branchKey] ?? BranchReadCacheState()
            branch.pendingHitsCount += 1
            branch.pendingSavedTokens += max(0, savedTokens)
            branches[branchKey] = branch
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
