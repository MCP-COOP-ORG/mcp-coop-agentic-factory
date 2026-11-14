// ABOUTME: Domain/Contracts/AtMentionRuntimeContracts.swift
// ROLE: Чистые контракты снимка каталога `@`-меншенов, ранжированного поиска и резолвинга контекста.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, прямое чтение с диска и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

// MARK: - Псевдоним спецификации роли системного харнеса

/// Канонический псевдоним типа спецификации агента отряда из `SubagentOrchestrationModels`.
package typealias SystemHarnessAgentSpec = SystemHarnessAgentRoleSpec

// MARK: - Иммутабельный снимок каталога меншенов

/// Иммутабельный снимок доступных `@`-кандидатов всех 7 контуров с быстрым чистым ранжированием.
package struct AtMentionCatalogSnapshot: Sendable, Equatable {
    /// Доступные в текущем режиме сессии категории.
    package let categories: [AtMentionCategoryKind]
    /// Приоритетные элементы сессии (активные изменения из `Changes`, свежие артефакты).
    package let priorityCandidates: [AtMentionCandidateDescriptor]
    /// Полный список кандидатов всех активных контуров.
    package let allCandidates: [AtMentionCandidateDescriptor]

    package init(
        categories: [AtMentionCategoryKind] = [],
        priorityCandidates: [AtMentionCandidateDescriptor] = [],
        allCandidates: [AtMentionCandidateDescriptor] = []
    ) {
        self.categories = categories
        self.priorityCandidates = priorityCandidates
        self.allCandidates = allCandidates
    }

    package static let empty = AtMentionCatalogSnapshot()

    package var availableCategories: [AtMentionCategoryKind] {
        categories
    }

    /// Количество кандидатов в разрезе категорий для отображения счётчиков.
    package var candidateCountsByCategory: [AtMentionCategoryKind: Int] {
        var counts: [AtMentionCategoryKind: Int] = [:]
        for candidate in allCandidates {
            counts[candidate.category, default: 0] += 1
        }
        return counts
    }

    private enum RankingScore {
        static let exactMatch = 1000
        static let boundaryMatch = 700
        static let prefixMatch = 500
        static let tokenPrefixMatch = 300
        static let basenameSubstringMatch = 200
        static let substringMatch = 100
        static let priorityBonus = 50
    }

    /// Проверяет совпадение поискового запроса на границе разделителей или camelCase.
    private static func matchesWordBoundary(in text: String, query: String) -> Bool {
        guard !text.isEmpty, !query.isEmpty, query.count <= text.count else { return false }
        let lowerQuery = query.lowercased()

        let separators: [Character] = ["/", "-", "_", ".", "#", ":"]
        var searchFrom = text.startIndex
        while searchFrom < text.endIndex {
            if let separatorIndex = text[searchFrom...].firstIndex(where: { separators.contains($0) }) {
                let afterSeparator = text.index(after: separatorIndex)
                if afterSeparator < text.endIndex {
                    let candidateSlice = text[afterSeparator...].lowercased()
                    if candidateSlice.hasPrefix(lowerQuery) {
                        return true
                    }
                }
                searchFrom = text.index(after: separatorIndex)
            } else {
                break
            }
        }

        var current = text.startIndex
        while current < text.endIndex {
            if text[current].isUppercase {
                let candidateSlice = text[current...].lowercased()
                if candidateSlice.hasPrefix(lowerQuery) {
                    return true
                }
            }
            current = text.index(after: current)
        }

        return false
    }

    /// Выполняет ранжированную фильтрацию кандидатов по запросу и выбранной категории.
    package func filterCandidates(
        query: String,
        selectedCategory: AtMentionCategoryKind? = nil,
        maxResults: Int = AtMentionTokens.maxFuzzyResults
    ) -> [AtMentionCandidateDescriptor] {
        let cleanedQuery = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let pool: [AtMentionCandidateDescriptor]
        if let selectedCategory {
            pool = allCandidates.filter { $0.category == selectedCategory }
        } else {
            pool = allCandidates
        }

        if cleanedQuery.isEmpty {
            if selectedCategory != nil {
                let sorted = pool.sorted { lhs, rhs in
                    if lhs.isPrioritySessionItem != rhs.isPrioritySessionItem {
                        return lhs.isPrioritySessionItem && !rhs.isPrioritySessionItem
                    }
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
                return Array(sorted.prefix(maxResults))
            } else {
                return Array(priorityCandidates.prefix(maxResults))
            }
        }

        struct ScoredCandidate {
            let candidate: AtMentionCandidateDescriptor
            let score: Int
        }

        var scoredItems: [ScoredCandidate] = []

        for candidate in pool {
            let tokenLower = candidate.insertionToken.lowercased()
            let titleLower = candidate.title.lowercased()
            let subtitleLower = candidate.subtitle?.lowercased() ?? ""
            let basenameLower = (tokenLower as NSString).lastPathComponent

            var score = 0

            if tokenLower == cleanedQuery || titleLower == cleanedQuery || basenameLower == cleanedQuery {
                score = RankingScore.exactMatch
            } else if Self.matchesWordBoundary(in: candidate.title, query: cleanedQuery) ||
                        Self.matchesWordBoundary(in: candidate.insertionToken, query: cleanedQuery) {
                score = RankingScore.boundaryMatch
            } else if basenameLower.hasPrefix(cleanedQuery) || titleLower.hasPrefix(cleanedQuery) {
                score = RankingScore.prefixMatch
            } else if tokenLower.hasPrefix(cleanedQuery) {
                score = RankingScore.tokenPrefixMatch
            } else if basenameLower.contains(cleanedQuery) || titleLower.contains(cleanedQuery) {
                score = RankingScore.basenameSubstringMatch
            } else if tokenLower.contains(cleanedQuery) || subtitleLower.contains(cleanedQuery) {
                score = RankingScore.substringMatch
            }

            if score > 0 {
                if candidate.isPrioritySessionItem {
                    score += RankingScore.priorityBonus
                }
                scoredItems.append(ScoredCandidate(candidate: candidate, score: score))
            }
        }

        scoredItems.sort { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            let titleComp = lhs.candidate.title.localizedStandardCompare(rhs.candidate.title)
            if titleComp != .orderedSame {
                return titleComp == .orderedAscending
            }
            return lhs.candidate.id < rhs.candidate.id
        }

        return Array(scoredItems.prefix(maxResults).map(\.candidate))
    }

    /// Ищет кандидата по точному совпадению строкового токена.
    package func findCandidate(matchingExactToken token: String) -> AtMentionCandidateDescriptor? {
        var cleaned = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix(AtMentionTokens.leadingAt) {
            cleaned.removeFirst()
        }
        guard !cleaned.isEmpty else { return nil }

        return allCandidates.first { candidate in
            candidate.insertionToken.caseInsensitiveCompare(cleaned) == .orderedSame ||
            candidate.title.caseInsensitiveCompare(cleaned) == .orderedSame
        }
    }
}

// MARK: - Входные данные для сборки каталога меншенов

/// Входной снимок состояния рабочих областей и инспекторов для генерации каталога `@`-меншенов.
package struct AtMentionCatalogInput: Sendable {
    package let workspaceAuthority: WorkspaceAuthority?
    package let contextGraphMode: AgentContextGraphMode
    package let contextGraphSnapshot: ContextGraphSnapshot
    package let changedFiles: [AgentChangedFileItem]
    package let unpushedCommits: [AgentUnpushedCommitItem]
    package let sessionArtifacts: [AgentArtifactItem]
    package let mcpResources: [MCPDiscoveredResourceDescriptor]
    package let squadSpecs: [SystemHarnessAgentRoleSpec]

    package init(
        workspaceAuthority: WorkspaceAuthority?,
        contextGraphMode: AgentContextGraphMode = .enabled,
        contextGraphSnapshot: ContextGraphSnapshot = .empty,
        changedFiles: [AgentChangedFileItem] = [],
        unpushedCommits: [AgentUnpushedCommitItem] = [],
        sessionArtifacts: [AgentArtifactItem] = [],
        mcpResources: [MCPDiscoveredResourceDescriptor] = [],
        squadSpecs: [SystemHarnessAgentRoleSpec] = []
    ) {
        self.workspaceAuthority = workspaceAuthority
        self.contextGraphMode = contextGraphMode
        self.contextGraphSnapshot = contextGraphSnapshot
        self.changedFiles = changedFiles
        self.unpushedCommits = unpushedCommits
        self.sessionArtifacts = sessionArtifacts
        self.mcpResources = mcpResources
        self.squadSpecs = squadSpecs
    }
}

// MARK: - Контракт поставщика каталога меншенов

/// Контракт сервиса индексации и поставки каталога `@`-меншенов по 7 контурам рантайма.
package protocol AtMentionCatalogProviding: Sendable {
    func buildCatalogSnapshot(input: AtMentionCatalogInput) -> AtMentionCatalogSnapshot

    func filterCandidates(
        in snapshot: AtMentionCatalogSnapshot,
        query: String,
        selectedCategory: AtMentionCategoryKind?,
        maxResults: Int
    ) -> [AtMentionCandidateDescriptor]
}

// MARK: - Запрос на резолвинг контекста меншенов

/// Пакет входных параметров для резолвинга всех явных и строковых `@`-меншенов пользовательского ввода.
package struct AtMentionResolutionRequest: Sendable {
    package let promptText: String
    package let explicitAttachments: [AtMentionAttachment]
    package let catalogSnapshot: AtMentionCatalogSnapshot
    package let workspaceAuthority: WorkspaceAuthority?
    package let sessionID: UUID?
    package let actorTag: AgentActorTag
    package let contextGraphMode: AgentContextGraphMode
    package let contextGraphSnapshot: ContextGraphSnapshot
    package let blocksMutatingToolsInTurn: Bool

    package init(
        promptText: String,
        explicitAttachments: [AtMentionAttachment],
        catalogSnapshot: AtMentionCatalogSnapshot,
        workspaceAuthority: WorkspaceAuthority?,
        sessionID: UUID?,
        actorTag: AgentActorTag,
        contextGraphMode: AgentContextGraphMode,
        contextGraphSnapshot: ContextGraphSnapshot,
        blocksMutatingToolsInTurn: Bool
    ) {
        self.promptText = promptText
        self.explicitAttachments = explicitAttachments
        self.catalogSnapshot = catalogSnapshot
        self.workspaceAuthority = workspaceAuthority
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.contextGraphMode = contextGraphMode
        self.contextGraphSnapshot = contextGraphSnapshot
        self.blocksMutatingToolsInTurn = blocksMutatingToolsInTurn
    }
}

// MARK: - Контракт резолвера контекста меншенов

/// Абстракция резолвера контекста `@`-меншенов.
package protocol AtMentionContextResolving: Sendable {
    func resolve(_ request: AtMentionResolutionRequest) async -> AtMentionResolutionOutcome
}
