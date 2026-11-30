// ABOUTME: EngineRuntime/Harness/HarnessHooksParser.swift
// ROLE: Мультиформатный парсер конфигураций hooks.json с фильтрацией отключённых групп и эмиссией только активных событий с командами.
// BOUNDARIES: Чистый nonisolated-парсер; запрещены запуск внешних скриптов, проверка SHA-256 и UI-зависимости.
// CONTEXT: Используется WorkspaceHarnessScanner при сборке каталога харнеса для последующей маршрутизации хуков через HookPipelineDispatcher.

package import Domain
package import Foundation

/// Парсер файлов `hooks.json`, поддерживающий массивы групп, вложенный словарь `hooks` и корневые ключи стадий
/// жизненного цикла.
package enum HarnessHooksParser: Sendable {
    private struct AccumulatedHookEvent {
        var groupNames: [String] = []
        var commands: [String] = []
        var matchers: [String] = []
        var timeouts: [Int] = []
    }

    /// Парсит файл `hooks.json` и возвращает дескрипторы только тех стадий `HarnessHookLifecycleEvent`, для которых
    /// есть активные команды.
    package static func parseHooksFileIfValid(
        at fileURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        assembler: inout WorkspaceHarnessCatalogAssembler,
        fileManager: FileManager = .default
    ) -> [HarnessEntityDescriptor] {
        guard let canonicalPath = assembler.claimUniqueReadableFile(
                  at: fileURL,
                  kind: .hookEvent,
                  fileManager: fileManager
              ),
              let data = try? Data(contentsOf: fileURL),
              let rootJSON = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(rootJSON) else {
            return []
        }

        let sourceDisplayPath = WorkspaceHarnessCatalogAssembler.formatSourceDisplayPath(
            for: fileURL,
            baseURL: displayBaseURL,
            prefix: displayPrefix
        )
        let defaultGroupName = pluginName ?? fileURL.deletingLastPathComponent().lastPathComponent
        var accumulatedByEvent: [HarnessHookLifecycleEvent: AccumulatedHookEvent] = [:]

        collectHooksFromRootJSON(
            rootJSON,
            defaultGroupName: defaultGroupName,
            into: &accumulatedByEvent
        )

        var descriptors: [HarnessEntityDescriptor] = []
        for event in HarnessHookLifecycleEvent.allCases {
            guard let accumulated = accumulatedByEvent[event],
                  !accumulated.commands.isEmpty else {
                continue
            }

            let resolvedGroupName = accumulated.groupNames.first ?? defaultGroupName
            let uniqueKey = "\(sourceDisplayPath)\(HarnessTokens.idComponentSeparator)\(event.rawValue)"
            let id = HarnessEntityDescriptor.makeDeterministicID(
                scope: scope,
                kind: .hookEvent,
                uniqueKey: uniqueKey
            )

            descriptors.append(
                HarnessEntityDescriptor(
                    id: id,
                    kind: .hookEvent,
                    scope: scope,
                    pluginName: pluginName,
                    title: event.rawValue,
                    sourceDisplayPath: sourceDisplayPath,
                    canonicalFilePath: canonicalPath,
                    payload: .hookEvent(
                        event: event,
                        groupName: resolvedGroupName,
                        commands: accumulated.commands,
                        matchers: accumulated.matchers,
                        timeouts: accumulated.timeouts
                    )
                )
            )
        }

        return descriptors
    }

    // MARK: - Поддержка форматов A (массив групп), B (вложенный объект hooks) и C (корневые стадии/именованные группы)

    private static func collectHooksFromRootJSON(
        _ rootJSON: [String: Any],
        defaultGroupName: String,
        into accumulatedByEvent: inout [HarnessHookLifecycleEvent: AccumulatedHookEvent]
    ) {
        if let hooksArray = rootJSON[HarnessParserTokens.jsonKeyHooks] as? [[String: Any]] {
            for groupDict in hooksArray where !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(groupDict) {
                let groupName = extractHookGroupName(from: groupDict, fallback: defaultGroupName)
                if let nestedHooksDict = groupDict[HarnessParserTokens.jsonKeyHooks] as? [String: Any] {
                    collectLifecycleEvents(from: nestedHooksDict, groupName: groupName, into: &accumulatedByEvent)
                } else {
                    collectLifecycleEvents(from: groupDict, groupName: groupName, into: &accumulatedByEvent)
                }
            }
            return
        }

        if let hooksDict = rootJSON[HarnessParserTokens.jsonKeyHooks] as? [String: Any] {
            guard !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(hooksDict) else {
                return
            }
            let groupName = extractHookGroupName(from: rootJSON, fallback: defaultGroupName)
            collectLifecycleEvents(from: hooksDict, groupName: groupName, into: &accumulatedByEvent)
            return
        }

        let lifecycleRawValues = Set(HarnessHookLifecycleEvent.allCases.map(\.rawValue))
        let hasDirectLifecycleAtRoot = rootJSON.keys.contains { lifecycleRawValues.contains($0) }
        if hasDirectLifecycleAtRoot {
            let groupName = extractHookGroupName(from: rootJSON, fallback: defaultGroupName)
            collectLifecycleEvents(from: rootJSON, groupName: groupName, into: &accumulatedByEvent)
        }

        for (key, value) in rootJSON.sorted(by: { $0.key < $1.key }) where !lifecycleRawValues.contains(key) {
            guard let groupDict = value as? [String: Any],
                  !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(groupDict) else {
                continue
            }
            let groupName = extractHookGroupName(from: groupDict, fallback: key)
            if let nestedHooksDict = groupDict[HarnessParserTokens.jsonKeyHooks] as? [String: Any] {
                collectLifecycleEvents(from: nestedHooksDict, groupName: groupName, into: &accumulatedByEvent)
            } else {
                collectLifecycleEvents(from: groupDict, groupName: groupName, into: &accumulatedByEvent)
            }
        }
    }

    private static func collectLifecycleEvents(
        from dictionary: [String: Any],
        groupName: String,
        into accumulatedByEvent: inout [HarnessHookLifecycleEvent: AccumulatedHookEvent]
    ) {
        for event in HarnessHookLifecycleEvent.allCases {
            guard let rawEventValue = dictionary[event.rawValue] else {
                continue
            }
            extractCommandsAndMatchers(
                from: rawEventValue,
                groupName: groupName,
                for: event,
                into: &accumulatedByEvent
            )
        }
    }

    private static func extractCommandsAndMatchers(
        from rawEventValue: Any,
        groupName: String,
        for event: HarnessHookLifecycleEvent,
        into accumulatedByEvent: inout [HarnessHookLifecycleEvent: AccumulatedHookEvent]
    ) {
        let entries: [[String: Any]]
        if let array = rawEventValue as? [[String: Any]] {
            entries = array
        } else if let singleDict = rawEventValue as? [String: Any] {
            entries = [singleDict]
        } else {
            return
        }

        for entry in entries where !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(entry) {
            let (entryCommands, entryTimeouts) = extractCommandsAndTimeouts(from: entry)
            guard !entryCommands.isEmpty else {
                continue
            }

            let matcher = (entry[HarnessParserTokens.jsonKeyMatcher] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var bucket = accumulatedByEvent[event, default: AccumulatedHookEvent()]
            if !groupName.isEmpty, !bucket.groupNames.contains(groupName) {
                bucket.groupNames.append(groupName)
            }
            appendUnique(entryCommands, to: &bucket.commands)
            if let matcher, !matcher.isEmpty, !bucket.matchers.contains(matcher) {
                bucket.matchers.append(matcher)
            }
            appendUnique(entryTimeouts, to: &bucket.timeouts)
            accumulatedByEvent[event] = bucket
        }
    }

    private static func extractCommandsAndTimeouts(from entry: [String: Any]) -> ([String], [Int]) {
        var entryCommands: [String] = []
        var entryTimeouts: [Int] = []
        appendCommandAndTimeout(from: entry, commands: &entryCommands, timeouts: &entryTimeouts)

        if let nestedHooks = entry[HarnessParserTokens.jsonKeyHooks] as? [[String: Any]] {
            for nestedHook in nestedHooks where !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(nestedHook) {
                appendCommandAndTimeout(from: nestedHook, commands: &entryCommands, timeouts: &entryTimeouts)
            }
        }
        return (entryCommands, entryTimeouts)
    }

    private static func appendCommandAndTimeout(
        from dict: [String: Any],
        commands: inout [String],
        timeouts: inout [Int]
    ) {
        if let command = (dict[HarnessParserTokens.jsonKeyCommand] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !command.isEmpty {
            commands.append(command)
        }
        if let timeout = WorkspaceHarnessCatalogAssembler.parseIntegerValue(
            dict[HarnessParserTokens.jsonKeyTimeout]
        ) {
            timeouts.append(timeout)
        }
    }

    private static func appendUnique<T: Equatable>(_ items: [T], to target: inout [T]) {
        for item in items where !target.contains(item) {
            target.append(item)
        }
    }

    private static func extractHookGroupName(from dict: [String: Any], fallback: String) -> String {
        for key in [
            HarnessParserTokens.jsonKeyTitle,
            HarnessParserTokens.jsonKeyName,
            HarnessParserTokens.jsonKeyID
        ] {
            if let value = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty {
                return value
            }
        }
        return fallback
    }
}
