//
//  AgentArtifactModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели артефактов ИИ-агента (AgentArtifacts) и прикрепления контекста (+ Add Context): категории артефактов, классификация файлов, предупреждения безопасности карантина и группы категорий без зависимости от SwiftUI (Clean Architecture / SOLID / DRY / AC-1..AC-9)
//

import Foundation

/// Режим прикрепления входного контекста через кнопку `+` (`Add Context`) в нижней панели `PromptComposerView` (`AC-5`).
/// Спроектирован как `CaseIterable` для соответствия принципу Open-Closed (`OCP`) при будущем расширении (`Folder`, `@ Mentions`, `Actions`, `Browser`, `Connectors`).
nonisolated public enum PromptContextAttachmentMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Выбор произвольных файлов и документов (`.json`, `.md`, `.patch`, `.txt`, `.png` и др. — автоматически классифицируются в `.image` или `.attachment`).
    case files
    /// Выбор только изображений и скриншотов (`.png`, `.jpg`, `.jpeg`, `.webp`, `.gif`, `.heic`).
    case images
    /// Выбор и карантинное прикрепление внешних ресурсов из подключённых MCP-серверов (`Connectors` — `AC-12`).
    case connectors

    public var id: String { rawValue }
}

/// Типизированное предупреждение безопасности при попытке прикрепить или инжестить файл в карантин `SessionArtifactStore` (`AC-4`).
nonisolated public enum AgentArtifactSecurityWarning: Error, Sendable, Equatable, Hashable, Codable {
    /// Отклонена символическая ссылка (`lstat` / `isSymbolicLink == true`) для защиты от `Symlink Escape` (`CVE-2026-48124`).
    case symlinkRejected(path: String)
    /// Заблокирована попытка прикрепить файл секретов или защищённый системный путь (`.env*`, `.ssh`, `*.pem`, `*.key`, `.git/config`).
    case protectedOrSecretFileBlocked(path: String)
    /// Файл превышает максимальный допустимый размер вложения (`10 MB`).
    case fileTooLarge(path: String, byteCount: Int, maxBytes: Int)
    /// Объект не является обычным файлом (директория, сокет, FIFO или пустое имя).
    case invalidFileType(path: String)
}

/// Канонические синтаксические правила классификации файлов-артефактов по 4 категориям (`Plans`, `Walkthroughs`, `Images`, `Attached Files` — `Zero Magic Strings`).
nonisolated public enum AgentArtifactClassificationTokens: Sendable {
    public static let markdownExtensions: Set<String> = ["md", "markdown"]
    public static let imageExtensions: Set<String> = [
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
    public static let canonicalPlanFileNames: Set<String> = [
        "implementation_plan.md",
        "plan.md",
        "plans.md"
    ]
    public static let planStemKeywords: [String] = [
        "plan",
        "spec",
        "roadmap",
        "blueprint"
    ]
    public static let canonicalWalkthroughFileNames: Set<String> = [
        "walkthrough.md",
        "verification_report.md",
        "verification.md"
    ]
    public static let walkthroughStemKeywords: [String] = [
        "walkthrough",
        "verification",
        "report",
        "audit"
    ]
    public static let synthesizedPlanDefaultFileName = "implementation_plan.md"
    public static let synthesizedWalkthroughDefaultFileName = "walkthrough.md"
    public static let markdownPlanHeadings: [String] = [
        "# implementation plan",
        "## implementation plan",
        "# план реализации",
        "## план реализации",
        "# architectural plan",
        "## architectural plan"
    ]
    public static let markdownWalkthroughHeadings: [String] = [
        "# walkthrough",
        "## walkthrough",
        "# verification report",
        "## verification report",
        "# отчёт о проверке",
        "# отчет о проверке"
    ]
}

/// Категория артефакта, сгенерированного или прикреплённого в ходе работы ИИ-агента (Clean Architecture Domain Layer).
/// Порядок кейсов задаёт канонический порядок кнопок в капсуле сортировки после кнопки «Все» (`All`)
/// и порядок групп в списке: `Plans` -> `Walkthroughs` -> `Images` -> `Attached Files`.
nonisolated public enum AgentArtifactKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Архитектурный план реализации (`implementation_plan.md` и др.).
    case plan
    /// Отчёт о проделанной работе и верификации (`walkthrough.md` и др.).
    case walkthrough
    /// Сгенерированное или прикреплённое изображение, скриншот или UI-мокап (`.png`, `.webp` и др.).
    case image
    /// Прочий прикреплённый или экспортированный файл (`.json`, `.txt`, `.patch` и др.).
    case attachment

    public var id: String { rawValue }

    /// Детерминированно определяет категорию артефакта по имени файла (`AC-5`, `AC-7`).
    /// Если передан `preferredMode == .images`, изображения получают `.image`, а для `.files` или авто-сканера:
    /// - расширения из `imageExtensions` -> `.image`,
    /// - markdown-файлы с ключевыми словами плана/спецификации (`*plan*.md`, `*spec*.md`, `PLANS.md`) -> `.plan`,
    /// - markdown-файлы с ключевыми словами отчёта (`*walkthrough*.md`, `*report*.md`, `*verification*.md`) -> `.walkthrough`,
    /// - все остальные файлы -> `.attachment`.
    public static func classifyFileName(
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

/// Неизменяемая доменная модель одного файла-артефакта внутри категории (`Features/AgentArtifacts` — `AC-1`, `AC-2`, `AC-6`).
/// Реализует `InspectorRuntimeSyncableItem` для универсальной фильтрации через `InspectorTabFeatureViewModel`,
/// сохранения `UUID` при синхронизации с рантаймом и единого выделения расширения `.ext` (`100% DRY` с `AgentChangedFileItem`).
nonisolated public struct AgentArtifactItem: InspectorRuntimeSyncableItem, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    /// Имя файла артефакта с расширением (например, `implementation_plan.md`).
    public let fileName: String
    /// Категория артефакта (`.plan`, `.walkthrough`, `.image`, `.attachment`).
    public let kind: AgentArtifactKind
    /// Временная метка создания/прикрепления артефакта.
    public let timestamp: Date
    /// Агент, к которому относится артефакт (`[MA]`, `[SA-1..3]`).
    public let actorTag: AgentActorTag
    /// Канонический путь к файлу артефакта в сессионном карантине `~/.mcp-coop/sessions/<id>/artifacts/<kind>/` или рабочей папке (`AC-2`, `AC-3`).
    public let artifactFilePath: String?
    /// Размер файла в байтах (`>= 0`).
    public let byteCount: Int
    /// Криптографический `SHA-256` дайджест содержимого файла (в нижнем регистре), если рассчитан.
    public let sha256Hex: String?

    /// Соответствие `InspectorCriterionAssociable`: критерием фильтрации файла выступает его категория `kind`.
    public var criterion: AgentArtifactKind { kind }

    /// Соответствие `InspectorRuntimeSyncableItem`: уникальный ключ пары `(kind, fileName)` для сохранения `UUID` при обновлениях (`100% DRY`).
    public var runtimeIdentityKey: String {
        Self.runtimeIdentityKey(kind: kind, fileName: fileName)
    }

    /// Формирует канонический ключ идентичности рантайма для пары `(kind, fileName)` (`100% DRY`).
    public static func runtimeIdentityKey(kind: AgentArtifactKind, fileName: String) -> String {
        let normalizedName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        return "\(kind.rawValue)\(InspectorFileSyntaxTokens.pathSeparatorCharacter)\(normalizedName.lowercased())"
    }

    public init(
        id: UUID = UUID(),
        fileName: String,
        kind: AgentArtifactKind,
        timestamp: Date = Date(),
        actorTag: AgentActorTag = .mainAgent,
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

    /// Возвращает обновлённую копию записи артефакта, сохраняя стабильный `id` для `EquatableView` (`100% DRY`).
    public func mergingRuntimeState(from updated: AgentArtifactItem) -> AgentArtifactItem {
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

    /// Детерминированно сортирует массив артефактов: сначала по порядку категорий `AgentArtifactKind`, затем по алфавиту (`A -> Z`) имени файла (`AC-1`).
    public static func sortDeterministically(_ items: [AgentArtifactItem]) -> [AgentArtifactItem] {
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

/// Группа файлов-артефактов, объединённых общей категорией сортировки (`kind`).
/// Используется для рендеринга раскрывающихся секций во вкладке `Artifacts`.
nonisolated public struct AgentArtifactCategoryGroup: InspectorCriterionAssociable, Sendable, Equatable, Hashable, Codable {
    /// Стабильный идентификатор группы, совпадающий с категорией артефакта (`kind`).
    public var id: AgentArtifactKind { kind }
    /// Категория артефактов, отображаемая в шапке группы (та же иконка и заголовок, что и в капсуле сортировки).
    public let kind: AgentArtifactKind
    /// Упорядоченный список файлов-артефактов внутри данной категории.
    public let items: [AgentArtifactItem]

    /// Соответствие `InspectorCriterionAssociable` для фильтрации групп по активному критерию сортировки.
    public var criterion: AgentArtifactKind { kind }

    public init(
        kind: AgentArtifactKind,
        items: [AgentArtifactItem]
    ) {
        self.kind = kind
        self.items = items
    }
}
