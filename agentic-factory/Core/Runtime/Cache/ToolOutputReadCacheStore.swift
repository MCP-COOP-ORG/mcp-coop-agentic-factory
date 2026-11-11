//
//  ToolOutputReadCacheStore.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Cache
//  Хранилище детерминированного SHA-256 кеша операций чтения Контура #4: дедупликация read_file и query_context и мгновенная инвалидация при мутациях (SDD AC-4 / con-runtime-agent-caching / Swift 6 Strict Concurrency / Synchronization.Mutex / SRP / Zero Magic / 100% DRY)
//

import Foundation
import Synchronization

// MARK: - Внутренние модели записей и метрик дедупликации чтения (Zero Magic / Sendable)

nonisolated private struct CacheEntryKey: Hashable, Sendable {
    let toolName: String
    let targetKey: String
}

nonisolated private struct CacheEntryValue: Sendable {
    let stepIndex: Int
    let contentSHA256: String
    let shortHash: String
}

nonisolated private struct BranchReadCacheState: Sendable {
    var entries: [CacheEntryKey: CacheEntryValue] = [:]
    var currentStepIndex: Int = 0
    var pendingHitsCount: Int = 0
    var pendingSavedTokens: Int = 0
}

// MARK: - Хранилище кеша операций чтения (Контур #4)

/// Потокобезопасное хранилище детерминированного `SHA-256` кеша операций чтения на базе единого `Synchronization.Mutex` (`SDD AC-4`).
///
/// **Why & How:**
/// В ходе многошаговых рассуждений кодинг-агент часто повторно вызывает `read_file` для одного и того же исходного файла
/// или `query_context` для того же узла графа. Передача полного содержимого файла на каждом шаге раздувает контекст
/// и приводит к квадратичному росту потребления токенов.
///
/// Контур #4 решает эту проблему:
/// 1. При повторном чтении неизменного файла (совпадение `SHA-256` с шагом `#N` в этой же ветке) возвращает компактную заглушку:
///    `[Cached unchanged (sha256: <shortHash>) — identical content already in context from step #<N>]`
/// 2. При любых мутациях (`write_file`, `edit_file`) моментально вычищает затронутый путь и связанные узлы AST.
/// 3. При вызовах `run_command` (потенциальные скрытые модификации файловой системы через компиляторы/скрипты)
///    или после компакции Контуром #5 — очищает кеш чтений ветки, гарантируя возможность перечитать файл заново.
nonisolated public final class ToolOutputReadCacheStore: Sendable {
    private let state: Mutex<[AgentBranchCacheKey: BranchReadCacheState]>

    public init() {
        self.state = Mutex([:])
    }

    /// Проверяет, можно ли заменить вывод инструмента чтения на компактную заглушку ранее прочитанного содержимого.
    public func deduplicateIfUnchanged(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        stepIndex: Int,
        toolName: String,
        targetKey: String,
        freshOutput: String,
        fileModificationGuardSHA256: String? = nil
    ) -> (output: String, wasCacheHit: Bool, savedTokens: Int) {
        let contentSHA256: String
        if let guardSHA = fileModificationGuardSHA256, !guardSHA.isEmpty {
            if guardSHA.count == AgentCacheTokens.sha256HexLength && guardSHA.allSatisfy(\.isHexDigit) {
                contentSHA256 = guardSHA.lowercased()
            } else {
                contentSHA256 = LLMPromptCacheWirePolicy.sha256Hex(guardSHA)
            }
        } else {
            contentSHA256 = LLMPromptCacheWirePolicy.sha256Hex(freshOutput)
        }
        let shortHash = String(contentSHA256.prefix(AgentCacheTokens.shortHashPrefixLength))

        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)

        return state.withLock { branches in
            var branch = branches[branchKey] ?? BranchReadCacheState()

            if let cached = branch.entries[entryKey],
               cached.contentSHA256 == contentSHA256,
               cached.stepIndex <= stepIndex {
                let stub = AgentCacheTokens.makeReadCacheStub(shortHash: shortHash, stepIndex: cached.stepIndex)
                let originalTokens = HarnessRuleParser.estimateTokens(for: freshOutput)
                let stubTokens = HarnessRuleParser.estimateTokens(for: stub)
                if originalTokens > stubTokens {
                    let saved = originalTokens - stubTokens
                    return (output: stub, wasCacheHit: true, savedTokens: saved)
                } else {
                    return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
                }
            }

            // Новая запись или содержимое изменилось: сохраняем свежий дайджест
            branch.entries[entryKey] = CacheEntryValue(stepIndex: stepIndex, contentSHA256: contentSHA256, shortHash: shortHash)
            branches[branchKey] = branch
            return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
        }
    }

    /// Предварительно прогревает детерминированный SHA-256 кэш операций чтения для инжектированных At-Mentions (Контур #4 — AC-4).
    /// Записывает свежий дайджест содержимого без инкремента `pendingHitsCount`, чтобы последующие вызовы `read_file`
    /// или `query_context` в указанных ветках получали мгновенный компактный кэш-стаб.
    public func seedPreloadedRead(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKinds: [AgentModelModuleKind] = AgentModelModuleKind.allCases,
        toolName: String,
        targetKey: String,
        content: String,
        fileModificationGuardSHA256: String? = nil
    ) {
        let contentSHA256: String
        if let guardSHA = fileModificationGuardSHA256, !guardSHA.isEmpty {
            if guardSHA.count == AgentCacheTokens.sha256HexLength && guardSHA.allSatisfy(\.isHexDigit) {
                contentSHA256 = guardSHA.lowercased()
            } else {
                contentSHA256 = LLMPromptCacheWirePolicy.sha256Hex(guardSHA)
            }
        } else {
            contentSHA256 = LLMPromptCacheWirePolicy.sha256Hex(content)
        }
        let shortHash = String(contentSHA256.prefix(AgentCacheTokens.shortHashPrefixLength))
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)

        state.withLock { branches in
            for moduleKind in moduleKinds {
                let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
                var branch = branches[branchKey] ?? BranchReadCacheState()
                let stepIndex = max(1, branch.currentStepIndex)
                branch.entries[entryKey] = CacheEntryValue(stepIndex: stepIndex, contentSHA256: contentSHA256, shortHash: shortHash)
                branches[branchKey] = branch
            }
        }
    }

    /// Инвалидирует записи `read_file` для указанного файла и все записи `query_context` (так как AST мог измениться).
    public func invalidateFile(sessionID: UUID, relativePath: String) {
        let normalized = Self.normalizeRelativePath(relativePath)
        state.withLock { branches in
            for (branchKey, var branch) in branches where branchKey.sessionID == sessionID {
                for (entryKey, _) in branch.entries {
                    if entryKey.toolName == AgentToolTokens.readFileToolName {
                        let entryPath = entryKey.targetKey
                            .components(separatedBy: AgentCacheTokens.hashFragmentSeparator)
                            .first ?? entryKey.targetKey
                        if Self.normalizeRelativePath(entryPath) == normalized {
                            branch.entries.removeValue(forKey: entryKey)
                        }
                    } else if entryKey.toolName == AgentToolTokens.queryContextToolName {
                        branch.entries.removeValue(forKey: entryKey)
                    }
                }
                branches[branchKey] = branch
            }
        }
    }

    /// Очищает кеш чтений ветки при выполнении терминальной команды `run_command` или после маскирования Контуром #5, сохраняя счётчик шагов.
    public func invalidateBranchOnCommandOrCompaction(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        state.withLock { branches in
            guard var branch = branches[branchKey] else { return }
            branch.entries.removeAll()
            branches[branchKey] = branch
        }
    }

    /// Инвалидирует все записи и метрики сессии (при откате Undo или `git revert`).
    public func invalidateSession(_ sessionID: UUID) {
        state.withLock { branches in
            branches = branches.filter { $0.key.sessionID != sessionID }
        }
    }

    /// Инвалидирует все записи и счётчики шагов конкретного агента в рамках сессии (при `reset_context: true` или ручном `Sleep` саб-агента — `AC-6`, `AC-11`).
    public func invalidateAgent(sessionID: UUID, actorTag: AgentActorTag) {
        state.withLock { branches in
            branches = branches.filter { key, _ in
                !(key.sessionID == sessionID && key.actorTag == actorTag)
            }
        }
    }

    /// Полная очистка всех записей дедупликации чтения.
    public func invalidateAll() {
        state.withLock { branches in
            branches.removeAll()
        }
    }

    // MARK: - Координация метрик шагов Контура #4 для раннеров (DRY)

    /// Возвращает накопленные попадания и сэкономленные токены Контура #4 за предыдущий шаг и продвигает счётчик шага ветки.
    public func consumePendingReadMetricsAndAdvanceStep(branchKey: AgentBranchCacheKey) -> (hitsCount: Int, savedTokens: Int) {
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

    /// Возвращает текущий номер шага ветки (не менее `1`).
    public func currentStepIndex(for branchKey: AgentBranchCacheKey) -> Int {
        state.withLock { branches in
            max(1, branches[branchKey]?.currentStepIndex ?? 1)
        }
    }

    /// Аккумулирует попадание в `SHA-256` Read Cache до следующего шага LLM.
    public func recordReadCacheHit(branchKey: AgentBranchCacheKey, savedTokens: Int) {
        state.withLock { branches in
            var branch = branches[branchKey] ?? BranchReadCacheState()
            branch.pendingHitsCount += 1
            branch.pendingSavedTokens += max(0, savedTokens)
            branches[branchKey] = branch
        }
    }

    // MARK: - Канонические генераторы ключей (DRY / Zero Magic)

    /// Формирует канонический ключ выборки для `read_file` (`path#startLine-endLine`).
    public static func makeReadFileTargetKey(path: String, startLine: Int? = nil, endLine: Int? = nil) -> String {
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
    public static func makeQueryContextTargetKey(query: String, depth: Int? = nil, includeAST: Bool? = nil) -> String {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDepth = depth ?? AgentCacheTokens.defaultQueryDepth
        let resolvedAST = includeAST ?? AgentCacheTokens.defaultIncludeAST
        let sep = AgentCacheTokens.hashFragmentSeparator
        return "\(normalizedQuery)\(sep)\(resolvedDepth)\(sep)\(resolvedAST)"
    }

    // MARK: - Вспомогательные утилиты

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
