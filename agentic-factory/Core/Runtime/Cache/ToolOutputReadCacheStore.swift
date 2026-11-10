//
//  ToolOutputReadCacheStore.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Cache
//  Хранилище детерминированного SHA-256 кеша операций чтения Контура #4: дедупликация read_file и query_context и мгновенная инвалидация при мутациях (SDD AC-4 / con-runtime-agent-caching / Swift 6 Strict Concurrency / Synchronization.Mutex / Zero Magic)
//

import Foundation
import Synchronization
import CryptoKit

// MARK: - Модели ключей и записей дедупликации чтения (Zero Magic / Sendable)

/// Ключ изоляции кеша чтения по сессии, роли агента и когнитивному модулю (`AC-4`).
nonisolated public struct ReadCacheBranchKey: Hashable, Sendable {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let moduleKind: AgentModelModuleKind

    public init(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.moduleKind = moduleKind
    }
}

nonisolated private struct CacheEntryKey: Hashable, Sendable {
    let toolName: String
    let targetKey: String
}

nonisolated private struct CacheEntryValue: Sendable {
    let stepIndex: Int
    let contentSHA256: String
    let shortHash: String
}

nonisolated private struct BranchRuntimeCacheMetricsState: Sendable {
    var currentStepIndex: Int = 0
    var pendingReadCacheHitsCount: Int = 0
    var pendingReadCacheSavedTokens: Int = 0
    var compactedPassportsByToolCallID: [String: String] = [:]
}

// MARK: - Хранилище кеша операций чтения (Контур #4)

/// Потокобезопасное хранилище детерминированного `SHA-256` кеша операций чтения на базе `Synchronization.Mutex` (`SDD AC-4`).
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
    private let state: Mutex<[ReadCacheBranchKey: [CacheEntryKey: CacheEntryValue]]>
    private let runtimeMetricsState: Mutex<[ReadCacheBranchKey: BranchRuntimeCacheMetricsState]>

    public init() {
        self.state = Mutex([:])
        self.runtimeMetricsState = Mutex([:])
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
            if guardSHA.count == 64 && guardSHA.allSatisfy({ $0.isHexDigit }) {
                contentSHA256 = guardSHA.lowercased()
            } else {
                contentSHA256 = Self.computeSHA256Hex(for: guardSHA)
            }
        } else {
            contentSHA256 = Self.computeSHA256Hex(for: freshOutput)
        }
        let shortHash = String(contentSHA256.prefix(AgentCacheTokens.shortHashPrefixLength))

        let branchKey = ReadCacheBranchKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        let entryKey = CacheEntryKey(toolName: toolName, targetKey: targetKey)

        return state.withLock { branches in
            var branchEntries = branches[branchKey] ?? [:]

            if let cached = branchEntries[entryKey],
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
            branchEntries[entryKey] = CacheEntryValue(stepIndex: stepIndex, contentSHA256: contentSHA256, shortHash: shortHash)
            branches[branchKey] = branchEntries
            return (output: freshOutput, wasCacheHit: false, savedTokens: 0)
        }
    }

    /// Инвалидирует записи `read_file` для указанного файла и все записи `query_context` (так как AST мог измениться).
    public func invalidateFile(sessionID: UUID, relativePath: String) {
        let normalized = Self.normalizeRelativePath(relativePath)
        state.withLock { branches in
            for (branchKey, entries) in branches where branchKey.sessionID == sessionID {
                var updatedEntries = entries
                for (entryKey, _) in entries {
                    if entryKey.toolName == AgentToolTokens.readFileToolName {
                        let entryPath = entryKey.targetKey.components(separatedBy: "#").first ?? entryKey.targetKey
                        if Self.normalizeRelativePath(entryPath) == normalized {
                            updatedEntries.removeValue(forKey: entryKey)
                        }
                    } else if entryKey.toolName == AgentToolTokens.queryContextToolName {
                        // Срез AST и связи графа контекста могли измениться при изменении файла
                        updatedEntries.removeValue(forKey: entryKey)
                    }
                }
                branches[branchKey] = updatedEntries
            }
        }
    }

    /// Очищает кеш чтений ветки при выполнении терминальной команды `run_command` или после маскирования Контуром #5.
    public func invalidateBranchOnCommandOrCompaction(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        let branchKey = ReadCacheBranchKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        state.withLock { branches in
            branches.removeValue(forKey: branchKey)
        }
    }

    /// Инвалидирует все записи сессии (при откате Undo или `git revert`).
    public func invalidateSession(_ sessionID: UUID) {
        state.withLock { branches in
            branches = branches.filter { $0.key.sessionID != sessionID }
        }
        runtimeMetricsState.withLock { map in
            map = map.filter { $0.key.sessionID != sessionID }
        }
    }

    /// Полная очистка всех записей дедупликации чтения.
    public func invalidateAll() {
        state.withLock { branches in
            branches.removeAll()
        }
        runtimeMetricsState.withLock { map in
            map.removeAll()
        }
    }

    // MARK: - Координация метрик шагов и паспортов компакции для раннеров (DRY)

    /// Возвращает накопленные попадания/сэкономленные токены Контура #4 за предыдущий шаг и продвигает счётчик шага ветки.
    public func consumePendingReadMetricsAndAdvanceStep(branchKey: ReadCacheBranchKey) -> (hitsCount: Int, savedTokens: Int) {
        runtimeMetricsState.withLock { map in
            var entry = map[branchKey] ?? BranchRuntimeCacheMetricsState()
            entry.currentStepIndex += 1
            let hits = entry.pendingReadCacheHitsCount
            let saved = entry.pendingReadCacheSavedTokens
            entry.pendingReadCacheHitsCount = 0
            entry.pendingReadCacheSavedTokens = 0
            map[branchKey] = entry
            return (hits, saved)
        }
    }

    /// Возвращает текущий номер шага ветки (не менее `1`).
    public func currentStepIndex(for branchKey: ReadCacheBranchKey) -> Int {
        runtimeMetricsState.withLock { map in
            max(1, map[branchKey]?.currentStepIndex ?? 1)
        }
    }

    /// Аккумулирует попадание в `SHA-256` Read Cache до следующего шага LLM.
    public func recordReadCacheHit(branchKey: ReadCacheBranchKey, savedTokens: Int) {
        runtimeMetricsState.withLock { map in
            var entry = map[branchKey] ?? BranchRuntimeCacheMetricsState()
            entry.pendingReadCacheHitsCount += 1
            entry.pendingReadCacheSavedTokens += max(0, savedTokens)
            map[branchKey] = entry
        }
    }

    /// Применяет ранее замаскированные паспорта Контура #5 к массиву сообщений ветки (сохраняя стабильный префикс).
    public func applyExistingCompactedPassports(
        to messages: [LLMChatMessage],
        branchKey: ReadCacheBranchKey
    ) -> [LLMChatMessage] {
        let passports = runtimeMetricsState.withLock { map in
            map[branchKey]?.compactedPassportsByToolCallID ?? [:]
        }
        guard !passports.isEmpty else { return messages }
        return messages.map { msg in
            guard let callID = msg.toolCallID, let passport = passports[callID] else {
                return msg
            }
            return LLMChatMessage(
                role: msg.role,
                content: passport,
                imageAttachments: msg.imageAttachments,
                toolCalls: msg.toolCalls,
                toolCallID: msg.toolCallID,
                toolName: msg.toolName,
                isToolError: msg.isToolError
            )
        }
    }

    /// Запоминает сгенерированные Контуром #5 паспорта сжатия для указанной ветки.
    public func rememberCompactedPassports(
        from compactedMessages: [LLMChatMessage],
        branchKey: ReadCacheBranchKey
    ) {
        runtimeMetricsState.withLock { map in
            var entry = map[branchKey] ?? BranchRuntimeCacheMetricsState()
            for msg in compactedMessages {
                if let callID = msg.toolCallID, msg.content.hasPrefix(AgentCacheTokens.compactedPrefix) {
                    entry.compactedPassportsByToolCallID[callID] = msg.content
                }
            }
            map[branchKey] = entry
        }
    }

    // MARK: - Канонические генераторы ключей (DRY / Zero Magic)

    /// Формирует канонический ключ выборки для `read_file` (`path#startLine-endLine`).
    public static func makeReadFileTargetKey(path: String, startLine: Int? = nil, endLine: Int? = nil) -> String {
        let normalizedPath = normalizeRelativePath(path)
        if let start = startLine, let end = endLine {
            return "\(normalizedPath)#\(start)-\(end)"
        } else if let start = startLine {
            return "\(normalizedPath)#\(start)-"
        } else {
            return normalizedPath
        }
    }

    /// Формирует канонический ключ выборки для `query_context` (`query#depth#includeAST`).
    public static func makeQueryContextTargetKey(query: String, depth: Int? = nil, includeAST: Bool? = nil) -> String {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDepth = depth ?? 1
        let resolvedAST = includeAST ?? true
        return "\(normalizedQuery)#\(resolvedDepth)#\(resolvedAST)"
    }

    // MARK: - Вспомогательные утилиты

    private static func normalizeRelativePath(_ path: String) -> String {
        var trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasPrefix("/") || trimmed.hasPrefix("./") {
            if trimmed.hasPrefix("./") {
                trimmed = String(trimmed.dropFirst(2))
            } else if trimmed.hasPrefix("/") {
                trimmed = String(trimmed.dropFirst(1))
            }
        }
        return trimmed
    }

    private static func computeSHA256Hex(for string: String) -> String {
        let digest = SHA256.hash(data: Data(string.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
