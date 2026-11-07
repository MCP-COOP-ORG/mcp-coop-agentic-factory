---
id: "contract:runtime.context-graph"
entityType: "Contract"
title: "In-Memory Context Graph, Swift AST Lexical Validator, Obsidian Graph Bridge, QueryContext Tool & Hierarchical Workspace Context UI SDD Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-07"
updated_at: "2026-11-07"
superseded_by: null
tags: ["macos", "swift", "swiftui", "context-graph", "ast", "obsidian", "tools", "react", "validation", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/ContextGraphDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/ContextGraph/SwiftASTDomainModels.swift"
  - "agentic-factory/Domain/Models/InfoTileDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/Tools/AgentToolDomainModels.swift"
  - "agentic-factory/Domain/Contracts/AgentToolContracts.swift"
  - "agentic-factory/Domain/Contracts/SystemHarnessContracts.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/AST/SwiftASTSymbolScanner.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphNodeParser.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ContextGraphIntegrityValidator.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/ObsidianGraphBridgeService.swift"
  - "agentic-factory/Core/Runtime/ContextGraph/WorkspaceContextGraphScanner.swift"
  - "agentic-factory/Core/Runtime/Tools/Executors/QueryContextToolExecutor.swift"
  - "agentic-factory/Core/Runtime/Tools/AgentToolDispatcher.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessPromptCompiler.swift"
  - "agentic-factory/Core/Runtime/Harness/Prompt/HarnessSystemPromptBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceContextTileTreeBuilder.swift"
  - "agentic-factory/Features/Workspace/Models/WorkspaceSampleTileCatalog.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `In-Memory Context Graph, Swift AST Validator & Hierarchical Workspace Context UI` (`contract:runtime.context-graph`)

## 1. Назначение и правила для всех Саб-Агентов
Этот документ является **единым источником правды (Spec-Driven Development)** для реализации движка контекстного графа в оперативной памяти, лексического `Swift AST`-сканера, 4-точечной валидации, спайки с `Obsidian`, нативного инструмента `query_context` и 3-уровневой колонки `Workspace -> Context`.

**Обязательные инженерные правила для каждого саб-агента:**
1. Прочитать этот контракт целиком перед написанием первой строчки кода.
2. **Strict SRP & Zero God Files**: каждый новый Swift-файл должен содержать не более `130–150` строк кода и отвечать ровно за одну задачу.
3. **Zero Magic Numbers & Strings**: все константы, XML-теги, ключи YAML и идентификаторы берутся из `ContextGraphTokens`, `AgentToolTokens`, `SystemHarnessTokens`, `ThemeDimensions` и `AppSymbols`.
4. **Swift 6 Strict Concurrency**: все доменные структуры и сервисы в `Domain` и `Core/Runtime` размечаются `nonisolated public struct ...: Sendable`.

---

## 2. Критерии приёмки (`Acceptance Criteria: AC-1 .. AC-10`)

* **`AC-1` (Честный рантайм без моков & In-Memory `ContextGraphSnapshot`)**:
  Фейковые плитки `Architecture` и `Session Memory` удалены из `WorkspaceSampleTileCatalog`. В `Scratch`-сессии или в проекте без `.context/` колонка `Context` пустая (`0` плиток). При наличии `.context/` сервис `WorkspaceContextGraphScanner` парсит `index.md` и `entities/{modules,contracts,decisions}/*.md` в `ContextGraphSnapshot` в RAM.
* **`AC-2` (Нативный `Zero-Dependency Swift AST` сканер `< 15 мс`)**:
  `SwiftASTSymbolScanner` извлекает из `.swift` файлов объявления `struct`, `class`, `actor`, `enum`, `protocol`, `extension`, `func` с их конформансами (`: Sendable, Equatable`) и 1-based номерами строк (`#L12`), корректно игнорируя `//`, `/* */`, `"..."` и `"""..."""`.
* **`AC-3` (4-точечная валидация целостности графа)**:
  `ContextGraphIntegrityValidator` выполняет 4 проверки:
  1. `missingSourceFile` (`.error`) — файл из `source_files` узла отсутствует на диске.
  2. `brokenRelation` (`.error`) — цель связи `relations[].target` или `[[wikilink]]` не найдена среди узлов графа.
  3. `untrackedProjectFile` (`.warning` на корневом узле `[INDEX]`) — `.swift`-файл в папке проекта не привязан ни к одному узлу графа.
  4. `indexDrift` (`.warning` на корневом узле `[INDEX]`) — узел из `entities/` не упомянут в `index.md`.
* **`AC-4` (3-уровневая иерархия в `Workspace -> Context` со сдвигом `10pt` без дублей)**:
  `InfoTilePresentable` и `InfoTileEntity` имеют `indentationLevel: Int` (шаг `ThemeDimensions.Tile.hierarchyIndentationStep = 10pt`). `WorkspaceContextTileTreeBuilder` строит дерево без дублей:
  - Уровень `0` (`0pt`, `.pinnedLocked`): `[INDEX] index.md`.
  - Уровень `1` (`10pt`): модули `[MOD]` (отсортированные по `layer.sortOrder`, затем по `title`).
  - Уровень `2` (`20pt`): сразу под каждым `[MOD]` идут его прямые контракты `[CON]` (по рёбрам `IMPLEMENTS` или `EXPOSES`), которые ещё не были добавлены выше.
  - Нижний блок уровня `1` (`10pt`): оставшиеся общие `[CON]` и все `[DEC]` без единого повтора.
* **`AC-5` (Анатомия плитки контекста: 3 чипа, тултип `i` и статус валидации)**:
  - `topAccessory`: `.icon(systemName: AppSymbols.checkmark)` при отсутствии проблем, `.status(.warning)` при наличии warning, `.status(.error)` при наличии error.
  - Нижний ряд для `[MOD]`, `[CON]`, `[DEC]`: `Files (N)` (список файлов + `[MISSING]`), `Relations (N)` (`KIND -> target` + `[BROKEN]`), `Symbols (N)` (список `formattedSignature` из AST).
  - Нижний ряд для `[INDEX]`: `Nodes (N)`, `Files (N)` (включая `[UNTRACKED]` файлы), `Symbols (N)`.
* **`AC-6` (Авто-впрыск `<context_graph_index>` из памяти в `SystemHarnessPromptCompiler`)**:
  Узел `.projectContextGraphIndex` в `SystemHarnessPromptNode` генерирует компактную XML-карту `<context_graph_index>` из `ContextGraphSnapshot` в RAM.
* **`AC-7` (Нативный инструмент `query_context` в `AgentToolDispatcher`)**:
  Инструмент `query_context(node_id, depth, include_ast)` (`QueryContextToolExecutor`) возвращает из памяти XML-срез `<project_context_slice>` с текстом целевого узла, связанными узлами на глубину `depth` (`1..2`), проверенными `source_files` и `AST`-скелетом сигнатур.
* **`AC-8` (Полная спайка с `Obsidian`)**:
  Двусторонний резолвер `URI` (`contract:runtime.system-harness`) $\leftrightarrow$ `[[wikilinks]]` (`con-runtime-system-harness`), авто-обновление `.context/.obsidian/graph.json` (`showArrow: true` + `colorGroups` по путям) и открытие узла по URL `obsidian://open?path=...`.
* **`AC-9` & `AC-10` (Реактивная синхронизация в `WorkspaceRuntimeCoordinator` & Unit-тесты)**.

---

## 3. Точные сигнатуры доменных контрактов (Фаза 1 -> Саб-агенты 1 и 2)

### 3.1. `SwiftASTDomainModels.swift`
```swift
nonisolated public enum SwiftASTDeclarationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case structDecl = "struct"
    case classDecl = "class"
    case actorDecl = "actor"
    case enumDecl = "enum"
    case protocolDecl = "protocol"
    case extensionDecl = "extension"
    case functionDecl = "func"
}

nonisolated public struct SwiftASTSymbolDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { "\(relativeFilePath)#L\(lineNumber):\(kind.rawValue):\(name)" }
    public let kind: SwiftASTDeclarationKind
    public let name: String
    public let inheritanceTypes: [String]
    public let relativeFilePath: String
    public let lineNumber: Int
    public var formattedSignature: String { ... }
}
```

### 3.2. `ContextGraphDomainModels.swift`
```swift
nonisolated public enum ContextEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case index = "GraphIndex"
    case module = "Module"
    case contract = "Contract"
    case decision = "DecisionLog"
    case domainEntity = "DomainEntity"

    public var codeBadge: String { ... } // "[INDEX]", "[MOD]", "[CON]", "[DEC]", "[DOM]"
}

nonisolated public enum ContextArchitectureLayer: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case appShell = "AppShell"
    case core = "Core"
    case domain = "Domain"
    case features = "Features"
    case tests = "Tests"
    case crossCutting = "CrossCutting"

    public var sortOrder: Int { ... }
}

nonisolated public enum ContextRelationKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case dependsOn = "DEPENDS_ON"
    case exposes = "EXPOSES"
    case implements = "IMPLEMENTS"
    case governedBy = "GOVERNED_BY"
    case testedBy = "TESTED_BY"
    case supersedes = "SUPERSEDES"
}

nonisolated public struct ContextRelationEdge: Codable, Sendable, Equatable, Hashable {
    public let kind: ContextRelationKind
    public let rawTarget: String
    public let resolvedNodeID: String?
    public let isBroken: Bool
    public var formattedTooltipLine: String { ... }
}

nonisolated public enum ContextValidationIssueKind: String, Codable, Sendable, Equatable, Hashable {
    case missingSourceFile
    case brokenRelation
    case untrackedProjectFile
    case indexDrift
}

nonisolated public struct ContextValidationIssue: Codable, Sendable, Equatable, Hashable {
    public let kind: ContextValidationIssueKind
    public let severity: InfoTileStatus
    public let message: String
}

nonisolated public struct ContextGraphNodeDescriptor: Codable, Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let fileStem: String
    public let kind: ContextEntityKind
    public let layer: ContextArchitectureLayer
    public let title: String
    public let summaryText: String
    public let markdownBody: String
    public let updatedAt: String
    public let tags: [String]
    public let sourceFiles: [String]
    public let missingSourceFiles: [String]
    public let relations: [ContextRelationEdge]
    public let astSymbols: [SwiftASTSymbolDescriptor]
    public let validationIssues: [ContextValidationIssue]
    public let canonicalFilePath: String
    public let relativeDisplayPath: String
    public var worstValidationStatus: InfoTileStatus? { ... }
}

nonisolated public struct ContextGraphSnapshot: Codable, Sendable, Equatable {
    public static let empty = ContextGraphSnapshot()
    public let rootIndexNode: ContextGraphNodeDescriptor?
    public let nodesByID: [String: ContextGraphNodeDescriptor]
    public let orderedNodes: [ContextGraphNodeDescriptor]
    public let untrackedSwiftRelativePaths: [String]
    public let unindexedNodeIDs: [String]
    public var isEmpty: Bool { rootIndexNode == nil && orderedNodes.isEmpty }
    public var totalASTSymbolCount: Int { ... }
    public func resolveNode(matching query: String) -> ContextGraphNodeDescriptor? { ... }
}

nonisolated public protocol WorkspaceContextGraphScanning: Sendable {
    func scanContextGraph(workspaceAuthority: WorkspaceAuthority?) -> ContextGraphSnapshot
}
```
