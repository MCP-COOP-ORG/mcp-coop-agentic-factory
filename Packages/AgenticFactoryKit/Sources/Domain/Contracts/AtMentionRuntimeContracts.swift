// ABOUTME: Domain/Contracts/AtMentionRuntimeContracts.swift
// ROLE: Чистые контракты снимка каталога `@`-меншенов, ранжированного поиска и резолвинга контекста.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, прямое чтение с диска и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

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

    private enum RankingScore {
        static let exactMatch = 1000
        static let boundaryMatch = 700
        static let prefixMatch = 500
        static let tokenPrefixMatch = 300
        static let basenameSubstringMatch = 200
        static let substringMatch = 100
        static let priorityBonus = 50
    }

    private struct ScoredCandidate {
        let candidate: AtMentionCandidateDescriptor
        let score: Int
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

        let pool = candidatePool(for: selectedCategory)
        if cleanedQuery.isEmpty {
            return filterEmptyQueryCandidates(
                pool: pool,
                selectedCategory: selectedCategory,
                maxResults: maxResults
            )
        }

        var scoredItems = pool.compactMap { scoreCandidate($0, cleanedQuery: cleanedQuery) }
        scoredItems.sort(by: Self.compareScoredCandidates)
        return Array(scoredItems.prefix(maxResults).map(\.candidate))
    }

    private func candidatePool(for selectedCategory: AtMentionCategoryKind?) -> [AtMentionCandidateDescriptor] {
        guard let selectedCategory else { return allCandidates }
        return allCandidates.filter { $0.category == selectedCategory }
    }

    private func filterEmptyQueryCandidates(
        pool: [AtMentionCandidateDescriptor],
        selectedCategory: AtMentionCategoryKind?,
        maxResults: Int
    ) -> [AtMentionCandidateDescriptor] {
        guard selectedCategory != nil else {
            return Array(priorityCandidates.prefix(maxResults))
        }
        let sorted = pool.sorted { lhs, rhs in
            if lhs.isPrioritySessionItem != rhs.isPrioritySessionItem {
                return lhs.isPrioritySessionItem && !rhs.isPrioritySessionItem
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
        return Array(sorted.prefix(maxResults))
    }

    private func scoreCandidate(
        _ candidate: AtMentionCandidateDescriptor,
        cleanedQuery: String
    ) -> ScoredCandidate? {
        let fields = LowercasedCandidateFields(
            token: candidate.insertionToken.lowercased(),
            title: candidate.title.lowercased(),
            subtitle: candidate.subtitle?.lowercased() ?? "",
            basename: (candidate.insertionToken.lowercased() as NSString).lastPathComponent
        )

        var score = matchBaseScore(
            candidate: candidate,
            fields: fields,
            cleanedQuery: cleanedQuery
        )
        guard score > 0 else { return nil }
        if candidate.isPrioritySessionItem {
            score += RankingScore.priorityBonus
        }
        return ScoredCandidate(candidate: candidate, score: score)
    }

    private struct LowercasedCandidateFields {
        let token: String
        let title: String
        let subtitle: String
        let basename: String
    }

    private func matchBaseScore(
        candidate: AtMentionCandidateDescriptor,
        fields: LowercasedCandidateFields,
        cleanedQuery: String
    ) -> Int {
        if fields.token == cleanedQuery || fields.title == cleanedQuery || fields.basename == cleanedQuery {
            return RankingScore.exactMatch
        }
        if Self.matchesWordBoundary(in: candidate.title, query: cleanedQuery) ||
            Self.matchesWordBoundary(in: candidate.insertionToken, query: cleanedQuery) {
            return RankingScore.boundaryMatch
        }
        if fields.basename.hasPrefix(cleanedQuery) || fields.title.hasPrefix(cleanedQuery) {
            return RankingScore.prefixMatch
        }
        if fields.token.hasPrefix(cleanedQuery) {
            return RankingScore.tokenPrefixMatch
        }
        if fields.basename.contains(cleanedQuery) || fields.title.contains(cleanedQuery) {
            return RankingScore.basenameSubstringMatch
        }
        if fields.token.contains(cleanedQuery) || fields.subtitle.contains(cleanedQuery) {
            return RankingScore.substringMatch
        }
        return 0
    }

    private static func compareScoredCandidates(_ lhs: ScoredCandidate, _ rhs: ScoredCandidate) -> Bool {
        if lhs.score != rhs.score {
            return lhs.score > rhs.score
        }
        let titleComp = lhs.candidate.title.localizedStandardCompare(rhs.candidate.title)
        if titleComp != .orderedSame {
            return titleComp == .orderedAscending
        }
        return lhs.candidate.id < rhs.candidate.id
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
