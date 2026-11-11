//
//  AtMentionRuntimeContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистые доменные контракты подсистемы `@`-меншенов (At-Mentions): снимок каталога сущностей, ранжированный поиск, контракты сборки каталога и резолвинга прогрессивного контекста (SDD AC-1..AC-8 / Clean Architecture / DIP / Sendable / Zero Magic)
//

import Foundation

// MARK: - Псевдоним спецификации роли системного харнеса (100% DRY)

/// Канонический псевдоним типа спецификации агента отряда из `SubagentOrchestrationModels`.
public typealias SystemHarnessAgentSpec = SystemHarnessAgentRoleSpec

// MARK: - Иммутабельный снимок каталога меншенов (AtMentionCatalogSnapshot — AC-1, AC-2)

/// Иммутабельный снимок доступных `@`-кандидатов всех 7 контуров с быстрым чистым ранжированием.
nonisolated public struct AtMentionCatalogSnapshot: Sendable, Equatable {
    /// Доступные в текущем режиме сессии категории (`AC-1`).
    public let categories: [AtMentionCategoryKind]
    /// Приоритетные элементы сессии (активные изменения из `Changes`, свежие артефакты).
    public let priorityCandidates: [AtMentionCandidateDescriptor]
    /// Полный список кандидатов всех активных контуров.
    public let allCandidates: [AtMentionCandidateDescriptor]

    public init(
        categories: [AtMentionCategoryKind] = [],
        priorityCandidates: [AtMentionCandidateDescriptor] = [],
        allCandidates: [AtMentionCandidateDescriptor] = []
    ) {
        self.categories = categories
        self.priorityCandidates = priorityCandidates
        self.allCandidates = allCandidates
    }

    public static let empty = AtMentionCatalogSnapshot()

    /// Доступные в текущем снимке категории (псевдоним для удобства AC-1, AC-2).
    public var availableCategories: [AtMentionCategoryKind] {
        categories
    }

    /// Количество кандидатов в разрезе категорий для отображения счетчиков в строках категорий (AC-2).
    public var candidateCountsByCategory: [AtMentionCategoryKind: Int] {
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

    /// Проверяет, совпадает ли запрос с началом слова на границе разделителей (`/`, `-`, `_`, `.`, `#`, `:`) или camelCase.
    private static func matchesWordBoundary(in text: String, query: String) -> Bool {
        guard !text.isEmpty, !query.isEmpty, query.count <= text.count else { return false }
        let lowerQuery = query.lowercased()

        // 1. Проверка совпадения после типичных разделителей путей и идентификаторов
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

        // 2. Проверка camelCase границ (например, "ker" в "AgentKernel")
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

    /// Выполняет ранжированную фильтрацию кандидатов по поисковому запросу и выбранной категории (`AC-2`).
    /// Ranking tiers: Exact match > boundary/camelCase match > prefix match on basename/slug/title > token prefix > substring match,
    /// с детерминированным повышением для приоритетных элементов сессии.
    public func filterCandidates(
        query: String,
        selectedCategory: AtMentionCategoryKind? = nil,
        maxResults: Int = AtMentionTokens.maxFuzzyResults
    ) -> [AtMentionCandidateDescriptor] {
        let cleanedQuery = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        // 1. Фильтрация по категории, если выбрана
        let pool: [AtMentionCandidateDescriptor]
        if let selectedCategory {
            pool = allCandidates.filter { $0.category == selectedCategory }
        } else {
            pool = allCandidates
        }

        // Если запрос пустой: возвращаем приоритетные элементы или полный список выбранной категории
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

        // 2. Ранжированный поиск по весовым категориям (Zero Magic Numbers)
        struct ScoredCandidate {
            let candidate: AtMentionCandidateDescriptor
            let score: Int
        }

        var scoredItems: [ScoredCandidate] = []

        for candidate in pool {
            let tokenLower = candidate.insertionToken.lowercased()
            let titleLower = candidate.title.lowercased()
            let subtitleLower = candidate.subtitle?.lowercased() ?? ""

            // Базовое имя файла / slug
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
                // Приоритетные элементы сессии получают детерминированный бонус
                if candidate.isPrioritySessionItem {
                    score += RankingScore.priorityBonus
                }
                scoredItems.append(ScoredCandidate(candidate: candidate, score: score))
            }
        }

        // Сортировка по очкам релевантности, затем по алфавиту и стабильному id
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

    /// Ищет кандидата по точному совпадению строкового токена (с ведущим `@` или без него).
    public func findCandidate(matchingExactToken token: String) -> AtMentionCandidateDescriptor? {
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

// MARK: - Входные данные для сборки каталога меншенов (AtMentionCatalogInput — AC-1)

/// Входной снимок состояния рабочих областей и инспекторов для генерации каталога `@`-меншенов.
nonisolated public struct AtMentionCatalogInput: Sendable {
    public let workspaceAuthority: WorkspaceAuthority?
    public let contextGraphMode: AgentContextGraphMode
    public let contextGraphSnapshot: ContextGraphSnapshot
    public let changedFiles: [AgentChangedFileItem]
    public let unpushedCommits: [AgentUnpushedCommitItem]
    public let sessionArtifacts: [AgentArtifactItem]
    public let mcpResources: [MCPDiscoveredResourceDescriptor]
    public let squadSpecs: [SystemHarnessAgentRoleSpec]

    public init(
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

// MARK: - Контракт поставщика каталога меншенов (AtMentionCatalogProviding — DIP / AC-1, AC-2)

/// Контракт сервиса индексации и поставки каталога `@`-меншенов по 7 контурам рантайма.
nonisolated public protocol AtMentionCatalogProviding: Sendable {
    /// Формирует актуальный иммутабельный снимок каталога на основе текущего состояния инспекторов и рабочей области (`AC-1`).
    func buildCatalogSnapshot(input: AtMentionCatalogInput) -> AtMentionCatalogSnapshot

    /// Фильтрует кандидатов по запросу и категории (`AC-2`).
    func filterCandidates(
        in snapshot: AtMentionCatalogSnapshot,
        query: String,
        selectedCategory: AtMentionCategoryKind?,
        maxResults: Int
    ) -> [AtMentionCandidateDescriptor]
}

// MARK: - Запрос на резолвинг контекста меншенов (AtMentionResolutionRequest — AC-4..AC-7)

/// Пакет входных параметров для резолвинга всех явных и строковых `@`-меншенов пользовательского ввода.
nonisolated public struct AtMentionResolutionRequest: Sendable {
    public let promptText: String
    public let explicitAttachments: [AtMentionAttachment]
    public let catalogSnapshot: AtMentionCatalogSnapshot
    public let workspaceAuthority: WorkspaceAuthority?
    public let sessionID: UUID?
    public let actorTag: AgentActorTag
    public let contextGraphMode: AgentContextGraphMode
    public let contextGraphSnapshot: ContextGraphSnapshot
    public let blocksMutatingToolsInTurn: Bool

    public init(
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

// MARK: - Контракт резолвера контекста меншенов (AtMentionContextResolving — DIP / AC-4..AC-7)

/// Абстракция резолвера контекста `@`-меншенов: валидирует границы Zero-Trust, считывает файлы/диффы/символы,
/// формирует XML-блок `<mentioned_context>`, прогревает Contour #4 Read Cache и собирает директивы саб-агентов.
nonisolated public protocol AtMentionContextResolving: Sendable {
    func resolve(_ request: AtMentionResolutionRequest) async -> AtMentionResolutionOutcome
}
