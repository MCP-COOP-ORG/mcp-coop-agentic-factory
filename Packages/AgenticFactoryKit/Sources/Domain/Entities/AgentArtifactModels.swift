// ABOUTME: Domain/Entities/AgentArtifactModels.swift
// ROLE: Доменные сущности артефактов агента (AgentArtifactItem, AgentArtifactKind, AgentArtifactCategoryGroup).
// BOUNDARIES: Запрещены ошибки безопасности карантина (вынесены в Domain/Errors) и UI-компоненты.
// CONTEXT: Моделирует элементы артефактов сессии и категории файлов для инспектора и передачи в контекст промпта.

package import Foundation

/// Режим прикрепления контекста через кнопку добавления контекста в композере.
package enum PromptContextAttachmentMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case files
    case images
    case connectors

    package var id: String {
        rawValue
    }
}

/// Синтаксические правила и токены классификации файлов-артефактов по категориям.
package enum AgentArtifactClassificationTokens: Sendable {
    package static let markdownExtensions: Set<String> = ["md", "markdown"]
    package static let imageExtensions: Set<String> = [
        "png",
        "jpg",
        "jpeg",
        "webp",
        "gif",
        "heic",
        "heif",
        "tiff",
        "bmp"
    ]
    package static let canonicalPlanFileNames: Set<String> = [
        "implementation_plan.md",
        "plan.md",
        "plans.md"
    ]
    package static let planStemKeywords: [String] = [
        "plan",
        "spec",
        "roadmap",
        "blueprint"
    ]
    package static let canonicalWalkthroughFileNames: Set<String> = [
        "walkthrough.md",
        "verification_report.md",
        "verification.md"
    ]
    package static let walkthroughStemKeywords: [String] = [
        "walkthrough",
        "verification",
        "report",
        "audit"
    ]
    package static let synthesizedPlanDefaultFileName = "implementation_plan.md"
    package static let synthesizedWalkthroughDefaultFileName = "walkthrough.md"
    package static let markdownPlanHeadings: [String] = [
        "# implementation plan",
        "## implementation plan",
        "# план реализации",
        "## план реализации",
        "# architectural plan",
        "## architectural plan"
    ]
    package static let markdownWalkthroughHeadings: [String] = [
        "# walkthrough",
        "## walkthrough",
        "# verification report",
        "## verification report",
        "# отчёт о проверке",
        "# отчет о проверке"
    ]
}

/// Категория артефакта, сгенерированного или прикреплённого в ходе работы ИИ-агента.
package enum AgentArtifactKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case plan
    case walkthrough
    case handoff
    case image
    case attachment

    package var id: String {
        rawValue
    }

    /// Детерминированно определяет категорию артефакта по имени файла и расширению.
    package static func classifyFileName(
        _ rawFileName: String,
        forUserAttachment: Bool = false
    ) -> AgentArtifactKind {
        let normalized = InspectorFileSyntaxTokens.normalizeFileName(rawFileName).lowercased()
        let ext = (normalized as NSString).pathExtension
        let stem = (normalized as NSString).deletingPathExtension

        if AgentArtifactClassificationTokens.imageExtensions.contains(ext) {
            return .image
        }

        if !forUserAttachment, AgentArtifactClassificationTokens.markdownExtensions.contains(ext) {
            if AgentArtifactClassificationTokens.canonicalWalkthroughFileNames.contains(normalized) ||
                AgentArtifactClassificationTokens.walkthroughStemKeywords.contains(where: { stem.contains($0) }) {
                return .walkthrough
            }
            if AgentArtifactClassificationTokens.canonicalPlanFileNames.contains(normalized) ||
                AgentArtifactClassificationTokens.planStemKeywords.contains(where: { stem.contains($0) }) {
                return .plan
            }
        }

        return .attachment
    }
}

/// Неизменяемая доменная модель одного файла-артефакта внутри категории инспектора.
package struct AgentArtifactItem: InspectorRuntimeSyncableItem, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let fileName: String
    package let kind: AgentArtifactKind
    package let timestamp: Date
    package let actorTag: AgentActorTag
    package let artifactFilePath: String?
    package let byteCount: Int
    package let sha256Hex: String?

    package var criterion: AgentArtifactKind {
        kind
    }

    package var runtimeIdentityKey: String {
        Self.runtimeIdentityKey(kind: kind, fileName: fileName)
    }

    /// Формирует ключ идентичности рантайма для пары (категория, имя файла).
    package static func runtimeIdentityKey(kind: AgentArtifactKind, fileName: String) -> String {
        let normalizedName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        return "\(kind.rawValue)\(InspectorFileSyntaxTokens.pathSeparatorCharacter)\(normalizedName.lowercased())"
    }

    package init(
        id: UUID = UUID(),
        fileName: String,
        kind: AgentArtifactKind,
        timestamp: Date = Date(),
        actorTag: AgentInstanceID = .defaultRoot,
        artifactFilePath: String? = nil,
        byteCount: Int = 0,
        sha256Hex: String? = nil
    ) {
        self.id = id
        self.fileName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        self.kind = kind
        self.timestamp = timestamp
        self.actorTag = actorTag
        self.artifactFilePath = artifactFilePath
        self.byteCount = max(0, byteCount)
        self.sha256Hex = sha256Hex
    }

    /// Возвращает копию записи с обновлённым состоянием рантайма, сохраняя стабильный id.
    package func mergingRuntimeState(from updated: AgentArtifactItem) -> AgentArtifactItem {
        AgentArtifactItem(
            id: id,
            fileName: updated.fileName,
            kind: updated.kind,
            timestamp: updated.timestamp,
            actorTag: updated.actorTag,
            artifactFilePath: updated.artifactFilePath ?? artifactFilePath,
            byteCount: updated.byteCount > 0 ? updated.byteCount : byteCount,
            sha256Hex: updated.sha256Hex ?? sha256Hex
        )
    }

    /// Детерминированно сортирует массив артефактов: сначала по порядку категорий, затем по алфавиту имени.
    package static func sortDeterministically(_ items: [AgentArtifactItem]) -> [AgentArtifactItem] {
        let kindOrder = Dictionary(
            uniqueKeysWithValues: AgentArtifactKind.allCases.enumerated().map { ($0.element, $0.offset) }
        )
        return items.sorted { lhs, rhs in
            let lhsRank = kindOrder[lhs.kind] ?? 0
            let rhsRank = kindOrder[rhs.kind] ?? 0
            if lhsRank != rhsRank {
                return lhsRank < rhsRank
            }
            let nameCompare = lhs.fileName.localizedStandardCompare(rhs.fileName)
            if nameCompare != .orderedSame {
                return nameCompare == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}

/// Группа файлов-артефактов, объединённых общей категорией сортировки.
package struct AgentArtifactCategoryGroup: Identifiable, Sendable, Equatable, Hashable, Codable {
    package var id: AgentArtifactKind {
        kind
    }

    package let kind: AgentArtifactKind
    package let items: [AgentArtifactItem]

    package var criterion: AgentArtifactKind {
        kind
    }

    package init(
        kind: AgentArtifactKind,
        items: [AgentArtifactItem]
    ) {
        self.kind = kind
        self.items = items
    }
}
