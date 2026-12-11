// ABOUTME: Domain/ValueObjects/ContextSteeringScope.swift
// ROLE: Политика контекстного скоупа миссии (writable, readOnly, frozen) и её детерминированное разрешение.
// BOUNDARIES: Чистые Sendable-модели без UI, файлового I/O и зависимостей от Engine-слоя.
// CONTEXT: Задаёт границы чтения и записи файлов и узлов графа контекста на время хода агента и его саб-агентов.

import Foundation

/// Режим доступа к узлу графа `.context/` и его файлам в рамках контекстного скоупа миссии.
package enum ContextNodeAccessMode: String, Sendable, Equatable, Hashable, Codable {
    case writable
    case readOnly
    case frozen
}

private struct ResolvedSteeringNodeSets {
    let writable: Set<String>
    let readOnly: Set<String>
    let frozen: Set<String>
}

/// Декларативный скоуп миссии, ограничивающий доступ инструментов к узлам `.context/` и файлам рабочей области.
package struct ContextSteeringScope: Sendable, Equatable, Hashable, Codable {
    private enum Tokens {
        static let slash = "/"
        static let slashCharacter: Character = "/"
        static let backslash = "\\"
        static let currentDirectorySegment = "."
        static let parentDirectorySegment = ".."
        static let newline = "\n"
        static let xmlOpenTag = "<mission_steering_scope>"
        static let xmlCloseTag = "</mission_steering_scope>"
        static let xmlNodePrefix = "  <node id=\""
        static let xmlAccessAttr = "\" access=\""
        static let xmlWritableFilePrefix = "  <writable_file path=\""
        static let xmlNoWritableFiles = "  <write_policy mode=\"no_writable_files\" />"
        static let xmlSelfClose = "\" />"
        static let accessReadOnlyXML = "read_only"
    }

    package var nodePolicies: [String: ContextNodeAccessMode]

    package init(nodePolicies: [String: ContextNodeAccessMode] = [:]) {
        self.nodePolicies = nodePolicies
    }

    package static let empty = ContextSteeringScope()

    package var isEmpty: Bool {
        nodePolicies.isEmpty
    }

    package func policy(for nodeID: String) -> ContextNodeAccessMode? {
        nodePolicies[nodeID]
    }

    package func withPolicy(_ mode: ContextNodeAccessMode?, for nodeID: String) -> ContextSteeringScope {
        var updated = nodePolicies
        updated[nodeID] = mode
        return ContextSteeringScope(nodePolicies: updated)
    }

    /// Возвращает каноническую карту политик узлов с учётом приоритета `frozen > readOnly > writable`.
    package func resolvedNodePolicies(in snapshot: ContextGraphSnapshot) -> [String: ContextNodeAccessMode] {
        guard !isEmpty else { return [:] }
        let sets = resolveNodeSets(in: snapshot)
        var resolved: [String: ContextNodeAccessMode] = [:]
        resolved.reserveCapacity(sets.writable.count + sets.readOnly.count + sets.frozen.count)
        for id in sets.writable {
            resolved[id] = .writable
        }
        for id in sets.readOnly {
            resolved[id] = .readOnly
        }
        for id in sets.frozen {
            resolved[id] = .frozen
        }
        return resolved
    }

    /// Возвращает канонические идентификаторы узлов `.frozen` с учётом приоритета `frozen > readOnly > writable`.
    package func resolvedFrozenNodeIDs(in snapshot: ContextGraphSnapshot) -> Set<String> {
        resolveNodeSets(in: snapshot).frozen
    }

    /// Возвращает разрешённое подмножество узлов графа `.context/` или `nil`, если политика пуста.
    package func resolvedScopedContextNodeIDs(in snapshot: ContextGraphSnapshot) -> Set<String>? {
        let sets = resolveNodeSets(in: snapshot)
        let included = sets.writable.union(sets.readOnly)
        if included.isEmpty, sets.frozen.isEmpty {
            return nil
        }
        if !included.isEmpty {
            return included.subtracting(sets.frozen)
        }
        var allNodeIDs = Set(snapshot.nodesByID.keys)
        allNodeIDs.formUnion(snapshot.orderedNodes.map(\.id))
        if let rootID = snapshot.rootIndexNode?.id {
            allNodeIDs.insert(rootID)
        }
        return allNodeIDs.subtracting(sets.frozen)
    }

    /// Возвращает разрешённые для записи относительные пути, либо `nil`, если `.writable`-узлы не заданы.
    package func resolvedWriteAllowedRelativePaths(in snapshot: ContextGraphSnapshot) -> Set<String>? {
        let sets = resolveNodeSets(in: snapshot)
        guard !sets.writable.isEmpty else {
            return nil
        }
        var allowed = relativeFilePaths(forNodeIDs: sets.writable, in: snapshot)
        let blocked = relativeFilePaths(forNodeIDs: sets.frozen.union(sets.readOnly), in: snapshot)
        allowed.subtract(blocked)
        return allowed
    }

    /// Возвращает канонические относительные пути файлов из `.frozen`-узлов.
    package func resolvedFrozenRelativePaths(in snapshot: ContextGraphSnapshot) -> Set<String> {
        let sets = resolveNodeSets(in: snapshot)
        return relativeFilePaths(forNodeIDs: sets.frozen, in: snapshot)
    }

    /// Возвращает канонические относительные пути файлов из `.readOnly`-узлов за вычетом `.frozen`.
    package func resolvedReadOnlyRelativePaths(in snapshot: ContextGraphSnapshot) -> Set<String> {
        let sets = resolveNodeSets(in: snapshot)
        var readOnlyPaths = relativeFilePaths(forNodeIDs: sets.readOnly, in: snapshot)
        readOnlyPaths.subtract(relativeFilePaths(forNodeIDs: sets.frozen, in: snapshot))
        return readOnlyPaths
    }

    /// Проверяет, разрешено ли чтение файла с указанным относительным путём в текущем скоупе.
    package func isReadAllowed(relativePath: String, in snapshot: ContextGraphSnapshot) -> Bool {
        let canonical = Self.canonicalRelativePath(relativePath)
        return !resolvedFrozenRelativePaths(in: snapshot).contains(canonical)
    }

    /// Проверяет, разрешена ли запись или редактирование файла с указанным относительным путём.
    package func isWriteAllowed(relativePath: String, in snapshot: ContextGraphSnapshot) -> Bool {
        let canonical = Self.canonicalRelativePath(relativePath)
        if resolvedFrozenRelativePaths(in: snapshot).contains(canonical) {
            return false
        }
        if resolvedReadOnlyRelativePaths(in: snapshot).contains(canonical) {
            return false
        }
        if let writablePaths = resolvedWriteAllowedRelativePaths(in: snapshot) {
            return writablePaths.contains(canonical)
        }
        return true
    }

    /// Рендерит компактный XML-блок `<mission_steering_scope>` для хвоста пользовательского хода без мутации system
    /// prompt.
    package func renderTailXML(in snapshot: ContextGraphSnapshot) -> String? {
        guard !isEmpty else {
            return nil
        }
        let sets = resolveNodeSets(in: snapshot)
        var lines = [Tokens.xmlOpenTag]
        appendNodeLines(ids: sets.writable, accessLabel: ContextNodeAccessMode.writable.rawValue, into: &lines)
        appendNodeLines(ids: sets.readOnly, accessLabel: Tokens.accessReadOnlyXML, into: &lines)
        appendNodeLines(ids: sets.frozen, accessLabel: ContextNodeAccessMode.frozen.rawValue, into: &lines)
        if let writablePaths = resolvedWriteAllowedRelativePaths(in: snapshot) {
            if writablePaths.isEmpty {
                lines.append(Tokens.xmlNoWritableFiles)
            } else {
                for path in writablePaths.sorted() {
                    lines
                        .append("\(Tokens.xmlWritableFilePrefix)\(HarnessTokens.escapeXML(path))\(Tokens.xmlSelfClose)")
                }
            }
        }
        lines.append(Tokens.xmlCloseTag)
        return lines.joined(separator: Tokens.newline)
    }

    /// Нормализует относительный путь рабочей области для детерминированного сопоставления политик.
    package static func canonicalRelativePath(_ rawPath: String) -> String {
        let normalizedSlashes = rawPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: Tokens.backslash, with: Tokens.slash)
        var components: [String] = []
        for segment in normalizedSlashes.split(separator: Tokens.slashCharacter, omittingEmptySubsequences: true) {
            if segment == Tokens.currentDirectorySegment {
                continue
            }
            if segment == Tokens.parentDirectorySegment {
                if !components.isEmpty {
                    components.removeLast()
                }
                continue
            }
            components.append(String(segment))
        }
        return components.joined(separator: Tokens.slash)
    }

    /// Нормализует, дедуплицирует и сортирует непустые относительные пути рабочей области.
    package static func canonicalUniquePaths(from rawPaths: [String]) -> [String] {
        var unique: Set<String> = []
        unique.reserveCapacity(rawPaths.count)
        for rawPath in rawPaths {
            let canonical = canonicalRelativePath(rawPath)
            if !canonical.isEmpty {
                unique.insert(canonical)
            }
        }
        return unique.sorted()
    }

    private func resolveNodeSets(in snapshot: ContextGraphSnapshot) -> ResolvedSteeringNodeSets {
        var writable: Set<String> = []
        var readOnly: Set<String> = []
        var frozen: Set<String> = []
        for (rawID, mode) in nodePolicies {
            let canonicalID = snapshot.resolveNode(matching: rawID)?.id ?? rawID
            switch mode {
            case .writable:
                writable.insert(canonicalID)
            case .readOnly:
                readOnly.insert(canonicalID)
            case .frozen:
                frozen.insert(canonicalID)
            }
        }
        readOnly.subtract(frozen)
        writable.subtract(frozen)
        writable.subtract(readOnly)
        return ResolvedSteeringNodeSets(writable: writable, readOnly: readOnly, frozen: frozen)
    }

    private func relativeFilePaths(forNodeIDs nodeIDs: Set<String>, in snapshot: ContextGraphSnapshot) -> Set<String> {
        var paths: Set<String> = []
        for nodeID in nodeIDs {
            guard let node = snapshot.resolveNode(matching: nodeID) else {
                continue
            }
            for rawPath in node.sourceFiles + node.testFiles {
                let canonical = Self.canonicalRelativePath(rawPath)
                if !canonical.isEmpty {
                    paths.insert(canonical)
                }
            }
        }
        return paths
    }

    private func appendNodeLines(ids: Set<String>, accessLabel: String, into lines: inout [String]) {
        for nodeID in ids.sorted() {
            let escapedID = HarnessTokens.escapeXML(nodeID)
            lines
                .append(
                    "\(Tokens.xmlNodePrefix)\(escapedID)\(Tokens.xmlAccessAttr)\(accessLabel)\(Tokens.xmlSelfClose)"
                )
        }
    }
}
