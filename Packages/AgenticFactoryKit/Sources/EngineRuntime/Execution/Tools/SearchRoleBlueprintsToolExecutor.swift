// ABOUTME: EngineRuntime/Execution/Tools/SearchRoleBlueprintsToolExecutor.swift
// ROLE: Исполнитель инструмента search_role_blueprints для мгновенного (< 1 мс) поиска чертежей ролей в памяти без дискового I/O.
// BOUNDARIES: Nonisolated-структура; запрещены файловый/сетевой I/O, утечка системных промптов или скиллов ролей и зависимости от UI.
// CONTEXT: Возвращает однострочные паспорта RoleBlueprintSearchResult из SystemHarnessProviding для выбора роли перед делегированием.

package import Domain
import Foundation
import SystemHarness

/// Исполнитель инструмента `search_role_blueprints` для синхронного поиска ролей в каталоге `SystemHarness` без I/O.
struct SearchRoleBlueprintsToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let minSearchLimit = 1
        static let invalidDepartmentPrefix = "Invalid department filter '"
        static let invalidDepartmentInfix = "'. Allowed values: "
        static let invalidLimitError = "Parameter 'limit' must be a positive integer."
        static let emptyResultsPrefix = "No role blueprints matched query '"
        static let emptyResultsDepartmentInfix = "' in department '"
        static let emptyResultsSuffix = "'. Available departments: "
        static let headerPrefix = "Matched role blueprints ("
        static let headerSuffix = "):"
        static let linePrefix = "- "
        static let displayOpen = " ("
        static let displayClose = ") [dept: "
        static let accessSeparator = " | "
        static let accessClose = "]: "
    }

    package let kind: AgentToolKind = .searchRoleBlueprints
    private let systemHarnessProvider: any SystemHarnessProviding

    package init(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .searchRoleBlueprints)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context _: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            let rawQuery = try AgentToolArgumentDecoder.requireString(
                AgentToolTokens.queryParam,
                in: args,
                allowEmpty: true
            )
            let trimmedQuery = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            let department = try Self.parseOptionalDepartment(in: args)
            let limit = try Self.parseOptionalLimit(in: args)

            let matches = systemHarnessProvider.searchRoleBlueprints(
                query: trimmedQuery,
                department: department,
                limit: limit
            )
            let formatted = Self.formatSearchResults(
                matches,
                query: trimmedQuery,
                department: department
            )
            return successResult(callID: callID, content: formatted)
        }
    }

    // MARK: - Валидация фильтров и форматирование однострочных паспортов ролей

    private static func parseOptionalDepartment(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> AgentDepartmentKind? {
        guard let rawDepartment = AgentToolArgumentDecoder.optionalString(
                  AgentToolTokens.departmentParam,
                  in: args
              )?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawDepartment.isEmpty else {
            return nil
        }
        guard let resolved = AgentDepartmentKind(rawValue: rawDepartment.lowercased()) else {
            let allowed = AgentDepartmentKind.allCases.map(\.rawValue)
                .joined(separator: HarnessTokens.commaSeparator)
            throw AgentToolValidationError(
                "\(Tokens.invalidDepartmentPrefix)\(rawDepartment)\(Tokens.invalidDepartmentInfix)\(allowed)"
            )
        }
        return resolved
    }

    private static func parseOptionalLimit(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> Int {
        guard args[AgentToolTokens.limitParam] != nil,
              !(args[AgentToolTokens.limitParam] is NSNull) else {
            return AgentToolTokens.defaultRoleSearchLimit
        }
        guard let rawLimit = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.limitParam, in: args),
              rawLimit >= Tokens.minSearchLimit else {
            throw AgentToolValidationError(Tokens.invalidLimitError)
        }
        return min(SquadOrchestrationTokens.maxRoleSearchLimit, rawLimit)
    }

    private static func formatSearchResults(
        _ matches: [RoleBlueprintSearchResult],
        query: String,
        department: AgentDepartmentKind?
    ) -> String {
        guard !matches.isEmpty else {
            let departmentsList = AgentDepartmentKind.allCases.map(\.rawValue)
                .joined(separator: HarnessTokens.commaSeparator)
            if let department {
                return "\(Tokens.emptyResultsPrefix)\(query)\(Tokens.emptyResultsDepartmentInfix)\(department.rawValue)\(Tokens.emptyResultsSuffix)\(departmentsList)"
            }
            return "\(Tokens.emptyResultsPrefix)\(query)\(Tokens.emptyResultsSuffix)\(departmentsList)"
        }

        var lines = ["\(Tokens.headerPrefix)\(matches.count)\(Tokens.headerSuffix)"]
        lines.reserveCapacity(matches.count + 1)
        for item in matches {
            let line = "\(Tokens.linePrefix)\(item.roleSlug)\(Tokens.displayOpen)\(item.displayName)"
                + "\(Tokens.displayClose)\(item.department.rawValue)\(Tokens.accessSeparator)"
                + "\(item.accessSummary)\(Tokens.accessClose)\(item.summary)"
            lines.append(line)
        }
        return lines.joined(separator: AgentToolTokens.newlineString)
    }
}
