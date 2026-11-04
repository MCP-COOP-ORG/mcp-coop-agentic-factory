//
//  HarnessHooksParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Парсер конфигураций hooks.json: фильтрация отключённых групп и эмиссия только активных стадий жизненного цикла с командами (SDD AC-2 / SRP / Zero Magic)
//

import Foundation

nonisolated extension WorkspaceHarnessScanner {
    // MARK: - Парсинг Hooks (hooks.json, только активные события с командами — AC-2)

    struct AccumulatedHookEvent {
        var groupNames: [String] = []
        var commands: [String] = []
        var matchers: [String] = []
        var timeouts: [Int] = []
    }

    func parseHooksFileIfValid(
        at fileURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        guard isRegularReadableFile(at: fileURL, fileManager: fileManager) else {
            return []
        }

        let canonicalPath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard seenCanonicalPaths.insert(canonicalPath).inserted else {
            return []
        }

        guard let data = try? Data(contentsOf: fileURL),
              let rootJSON = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        if isJSONEntryDisabled(rootJSON) {
            return []
        }

        let sourceDisplayPath = formatSourceDisplayPath(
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

    func collectHooksFromRootJSON(
        _ rootJSON: [String: Any],
        defaultGroupName: String,
        into accumulatedByEvent: inout [HarnessHookLifecycleEvent: AccumulatedHookEvent]
    ) {
        // Format A: { "hooks": [ { "id": "...", "title": "...", "enabled": true, "hooks": { "PreToolUse": [...] } } ] }
        if let hooksArray = rootJSON[ParserTokens.jsonKeyHooks] as? [[String: Any]] {
            for groupDict in hooksArray {
                guard !isJSONEntryDisabled(groupDict) else {
                    continue
                }
                let groupName = extractHookGroupName(from: groupDict, fallback: defaultGroupName)
                if let nestedHooksDict = groupDict[ParserTokens.jsonKeyHooks] as? [String: Any] {
                    collectLifecycleEvents(from: nestedHooksDict, groupName: groupName, into: &accumulatedByEvent)
                } else {
                    collectLifecycleEvents(from: groupDict, groupName: groupName, into: &accumulatedByEvent)
                }
            }
            return
        }

        // Format B: { "hooks": { "PreToolUse": [...] } }
        if let hooksDict = rootJSON[ParserTokens.jsonKeyHooks] as? [String: Any] {
            guard !isJSONEntryDisabled(hooksDict) else {
                return
            }
            let groupName = extractHookGroupName(from: rootJSON, fallback: defaultGroupName)
            collectLifecycleEvents(from: hooksDict, groupName: groupName, into: &accumulatedByEvent)
            return
        }

        // Format C: Direct lifecycle keys or named group objects at root (e.g. { "mcp-coop": { "enabled": true, "PreToolUse": [...] } })
        let lifecycleRawValues = Set(HarnessHookLifecycleEvent.allCases.map(\.rawValue))
        let hasDirectLifecycleAtRoot = rootJSON.keys.contains { lifecycleRawValues.contains($0) }
        if hasDirectLifecycleAtRoot {
            let groupName = extractHookGroupName(from: rootJSON, fallback: defaultGroupName)
            collectLifecycleEvents(from: rootJSON, groupName: groupName, into: &accumulatedByEvent)
        }

        for (key, value) in rootJSON.sorted(by: { $0.key < $1.key }) {
            if lifecycleRawValues.contains(key) {
                continue
            }
            guard let groupDict = value as? [String: Any],
                  !isJSONEntryDisabled(groupDict) else {
                continue
            }
            let groupName = extractHookGroupName(from: groupDict, fallback: key)
            if let nestedHooksDict = groupDict[ParserTokens.jsonKeyHooks] as? [String: Any] {
                collectLifecycleEvents(from: nestedHooksDict, groupName: groupName, into: &accumulatedByEvent)
            } else {
                collectLifecycleEvents(from: groupDict, groupName: groupName, into: &accumulatedByEvent)
            }
        }
    }

    func collectLifecycleEvents(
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

    func extractCommandsAndMatchers(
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

        for entry in entries {
            guard !isJSONEntryDisabled(entry) else {
                continue
            }

            let matcher = (entry[ParserTokens.jsonKeyMatcher] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            var entryCommands: [String] = []
            var entryTimeouts: [Int] = []

            if let directCommand = (entry[ParserTokens.jsonKeyCommand] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !directCommand.isEmpty {
                entryCommands.append(directCommand)
            }
            if let directTimeout = parseIntegerValue(entry[ParserTokens.jsonKeyTimeout]) {
                entryTimeouts.append(directTimeout)
            }

            if let nestedHooks = entry[ParserTokens.jsonKeyHooks] as? [[String: Any]] {
                for nestedHook in nestedHooks where !isJSONEntryDisabled(nestedHook) {
                    if let cmd = (nestedHook[ParserTokens.jsonKeyCommand] as? String)?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                       !cmd.isEmpty {
                        entryCommands.append(cmd)
                    }
                    if let timeout = parseIntegerValue(nestedHook[ParserTokens.jsonKeyTimeout]) {
                        entryTimeouts.append(timeout)
                    }
                }
            }

            guard !entryCommands.isEmpty else {
                continue
            }

            var bucket = accumulatedByEvent[event, default: AccumulatedHookEvent()]
            if !groupName.isEmpty, !bucket.groupNames.contains(groupName) {
                bucket.groupNames.append(groupName)
            }
            for command in entryCommands where !bucket.commands.contains(command) {
                bucket.commands.append(command)
            }
            if let matcher, !matcher.isEmpty, !bucket.matchers.contains(matcher) {
                bucket.matchers.append(matcher)
            }
            for timeout in entryTimeouts where !bucket.timeouts.contains(timeout) {
                bucket.timeouts.append(timeout)
            }
            accumulatedByEvent[event] = bucket
        }
    }

    func extractHookGroupName(from dict: [String: Any], fallback: String) -> String {
        for key in [ParserTokens.jsonKeyTitle, ParserTokens.jsonKeyName, ParserTokens.jsonKeyID] {
            if let value = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty {
                return value
            }
        }
        return fallback
    }

}
