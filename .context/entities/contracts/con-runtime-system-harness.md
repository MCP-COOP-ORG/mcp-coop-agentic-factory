---
id: "contract:runtime.system-harness"
entityType: "Contract"
title: "Modular SystemHarness (Bundled Dataset + Declarative Instruction & Interaction Graph) SDD Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-05"
superseded_by: null
tags: ["macos", "swift", "system-harness", "dataset", "topology", "graph", "prompt", "tools", "sdd"]
source_files:
  - "agentic-factory/Domain/Contracts/SystemHarnessContracts.swift"
  - "agentic-factory/SystemHarness/Tokens/SystemHarnessTokens.swift"
  - "agentic-factory/SystemHarness/Dataset/system-harness-catalog.json"
  - "agentic-factory/SystemHarness/Dataset/system-harness-orchestrator-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-subagent-prompt.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-tool-guidelines.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-skills-intro.md"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessDatasetModels.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/SystemHarnessTemplateRenderer.swift"
  - "agentic-factory/SystemHarness/DatasetLoader/BundledSystemHarnessDatasetLoader.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultOrchestratorHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSubagentHarnessGraph.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessPromptCompiler.swift"
  - "agentic-factory/SystemHarness/Topology/DefaultSystemHarnessProvider.swift"
  - "agentic-factory/SystemHarness/Topology/SystemHarnessDomainBridges.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-manifest"
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Modular SystemHarness (Dataset + Topology Graph)` (`contract:runtime.system-harness`)

## 1. Назначение и контекст для всех агентов
Этот документ является **единым источником правды (Spec-Driven Development)** для выделения встроенного («подкапотного») системного харнеса приложения в корневой модуль `agentic-factory/SystemHarness/`.
Каждый саб-агент обязан прочитать этот документ целиком перед началом своей фазы, чтобы понимать:
1. общую архитектуру `SystemHarness/` (`Dataset` + `Topology`);
2. границы своей зоны ответственности (`Strict SRP`, запрет на God-файлы — каждый файл до `130` строк);
3. точные контракты стыковки с соседними саб-агентами.

---

## 2. Критерии приёмки (`Acceptance Criteria: AC-1 .. AC-8`)

* **`AC-1` (Изолированный корневой модуль `SystemHarness/` без влияния на UI)**:
  Модуль располагается в `agentic-factory/SystemHarness/` (на уровне `Core`, `Domain`, `Features`), разделён на `Dataset/`, `Tokens/`, `DatasetLoader/` и `Topology/`. Работает исключительно «под капотом» ядра на нативном `Foundation` (`Sendable`, `Codable`) и никак не отображается в визуальных колонках пользовательского `Workspace -> Harness`.
* **`AC-2` (`Zero Hardcoded Prompts in Swift`)**:
  Из `AgentManifestDomainModels.swift`, `AgentToolDomainModels.swift`, `HarnessSystemPromptBuilder.swift` и `AgentReActLoopRunner.swift` полностью удалены захардкоженные многострочные промпты, описания ролей (`[MA]`, `[SA]`), гайдлайны инструментов, интро `<available_skills>`, описания JSON-схем 5 инструментов (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`), сводки команд харнеса и системные уведомления `ReAct`-цикла. Все они перенесены в `SystemHarness/Dataset/`.
* **`AC-3` (`Zero Magic Tokens` и типобезопасная подстановка шаблонов)**:
  Все имена файлов бандла, идентификаторы графов и плейсхолдеры (`{{MAX_READ_LINES}}`, `{{DEFAULT_COMMAND_TIMEOUT_MS}}`, `{{MAX_REACT_ITERATIONS}}`, `{{AGENT_BADGE}}`, `{{AGENT_ROLE_TITLE}}`, `{{SUBAGENT_DESCRIPTION}}`) централизованы в `SystemHarnessTokens` и рендерятся через `SystemHarnessTemplateRenderer` из числовых констант `AgentToolTokens`.
* **`AC-4` (Декларативный граф инструкций и взаимодействий `SystemHarnessBlueprintProtocol`)**:
  Определяет упорядоченный массив узлов сборки системного промпта (`promptNodes: [SystemHarnessPromptNode]`), разрешённые инструменты (`allowedToolKinds: [AgentToolKind]`), активные команды харнеса (`enabledCommandKinds: [AgentHarnessCommandKind]`) и политику маршрутизации когнитивных модулей (`routePolicy: SystemHarnessCognitiveRoutePolicy`).
* **`AC-5` (Два готовых графа «из коробки» + подменяемость)**:
  1. `DefaultOrchestratorHarnessGraph` (для `[MA]`): все 4 узла промпта, все 5 кодинг-инструментов, все 10 команд харнеса, маршрут `[THK] -> [EXC]` до 15 шагов.
  2. `DefaultSubagentHarnessGraph` (для `[SA]`): все 4 узла промпта, 5 кодинг-инструментов для работы в изолированном воркспейсе, но в командах харнеса разрешены только исполнительские (`readFile`, `writeFile`, `editFile`, `searchCodebase`, `runCommand`, `queryContext`) — **без** `spawnSubagent`, `bindSkill`, `bindMCP`, `proposeHarnessEdit`.
* **`AC-6` (Мгновенное обновление при ребилде `Cmd+B` и приоритет над дефолтным `agents.json`)**:
  В `AgentManifestDescriptor` добавляется флаг `public var isCustomSystemPrompt: Bool` (по умолчанию `false`, автоматически переключаемый в `true` при явной модификации `manifest.systemPrompt = ...`). При загрузке `agents.json` в `AgentCatalogStore.loadCatalogConfiguration()` для всех агентов с `isCustomSystemPrompt == false` базовые `systemPrompt` и `description` автоматически синхронизируются со свежими данными из `SystemHarness/Dataset/` бандла.
* **`AC-7` (`100% DRY` между схемами инструментов и сводками команд харнеса)**:
  Для 5 базовых кодинг-команд (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`) `AgentHarnessCommandKind.defaultSummary` берёт `description` напрямую из загруженного `AgentToolDefinition` в `system-harness-catalog.json`.
* **`AC-8` (Тестируемость и отсутствие регрессий)**:
  Полное покрытие Unit-тестами загрузчика бандла, рендеринга шаблонов, графов `[MA]`/`[SA]`, подмены кастомного графа и приоритета бандла над `agents.json`.

---

## 3. Точная спецификация контента `SystemHarness/Dataset/` (для Саб-агента A)

### 3.1. `system-harness-orchestrator-prompt.md`
```markdown
You are [MA] Orchestrator, the central cognitive agent of MCP Coop: Agentic Factory.
Your role is to assist the user and orchestrate software engineering workflows with architectural rigor:
1. Think deliberately before acting: clarify constraints and formulate verifiable plans.
2. Maintain clean architecture, separation of concerns (SRP, DIP, DRY), strict type safety, and zero hardcoded magic tokens.
3. Provide concise, actionable, and structured explanations to the user.
```

### 3.2. `system-harness-subagent-prompt.md`
```markdown
{{AGENT_BADGE}} {{AGENT_ROLE_TITLE}} — {{SUBAGENT_DESCRIPTION}}
```

### 3.3. `system-harness-tool-guidelines.md`
```markdown
You can inspect, create, edit, and test files inside the active workspace using:
- `read_file`: Read files with 1-based line numbers (also use to load `<location>` from `<available_skills>`).
- `write_file`: Create new files or overwrite existing files inside the workspace.
- `edit_file`: Replace an exact contiguous `target` block with `replacement` in an existing file.
- `search_codebase`: Search text (`mode: "grep"`) or file names (`mode: "glob"`) across the workspace.
- `run_command`: Run build/test/git commands inside the Seatbelt sandbox.
```

### 3.4. `system-harness-skills-intro.md`
```markdown
When a task matches a skill's description below, call `read_file` on its `<location>` path to load full instructions before acting:
```

### 3.5. `system-harness-catalog.json`
Должен содержать точные строки из текущих моделей с использованием плейсхолдеров:
- `roles.orchestratorDescription`: `"Lead autonomous agent orchestrating cognitive pipeline, delegating tasks to sub-agents, and managing project harness."`
- `roles.subagentDescription`: `"Specialized sub-agent executing delegated tasks in an isolated workspace."`
- `notices.maxReActIterationsReached`: `"[ReAct loop reached maximum iteration limit ({{MAX_REACT_ITERATIONS}} steps)]"`
- `commands`:
  - `"spawn_subagent"`: `"Spawns an isolated sub-agent workspace to execute delegated tasks in parallel."`
  - `"bind_skill"`: `"Binds or activates a specialized skill and guidelines into the active agent runtime."`
  - `"bind_mcp"`: `"Connects and authorizes Model Context Protocol servers to provide external tools."`
  - `"query_context"`: `"Traverses and queries the persistent context graph and codebase memory."`
  - `"propose_harness_edit"`: `"Proposes architectural adaptations to project harness configuration."`
- `tools`: массив из 5 объектов (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command`) со структурой `AgentToolDefinition` (`name`, `description`, `properties`, `requiredParameters`), где:
  - в `read_file.description`: `"Read UTF-8 file contents with 1-based line numbers. Returns at most {{MAX_READ_LINES}} lines per call."`
  - в `run_command` параметре `timeout_ms`: `"Optional timeout in milliseconds (default {{DEFAULT_COMMAND_TIMEOUT_MS}})."`
  - все остальные строки свойств 1-в-1 соответствуют прежним определениям из `AgentToolDomainModels.swift`.

---

## 4. Архитектурные контракты взаимодействия слоёв (для Саб-агентов A, B, C)

1. **Саб-агент A (`SystemHarness/Dataset` + `SystemHarness/DatasetLoader`)**:
   - Экспортирует `nonisolated public struct SystemHarnessDatasetSnapshot: Sendable, Equatable` с полями:
     - `orchestratorSystemPrompt: String`
     - `subagentPromptTemplate: String`
     - `orchestratorDescription: String`
     - `subagentDescription: String`
     - `toolUseGuidelines: String`
     - `skillsIntroInstruction: String`
     - `maxReActIterationsReachedNotice: String`
     - `toolDefinitionsByKind: [AgentToolKind: AgentToolDefinition]`
     - `commandSummariesByKind: [AgentHarnessCommandKind: String]`
   - Экспортирует `BundledSystemHarnessDatasetLoader` с методами:
     - `public static func loadDefaultSnapshot(from bundle: Bundle = .main) -> SystemHarnessDatasetSnapshot`
     - `public static func loadSnapshot(fromDirectory directoryURL: URL) throws -> SystemHarnessDatasetSnapshot`
   - Экспортирует `SystemHarnessTemplateRenderer` с методом `public static func render(_ template: String, additionalVariables: [String: String] = [:]) -> String`.

2. **Саб-агент B (`SystemHarness/Topology`)**:
   - Реализует `DefaultOrchestratorHarnessGraph` и `DefaultSubagentHarnessGraph` в строгом соответствии с `SystemHarnessBlueprintProtocol`.
   - Реализует `SystemHarnessPromptCompiler` с методом:
     ```swift
     public func compile(
         manifest: AgentManifestDescriptor,
         blueprint: any SystemHarnessBlueprintProtocol,
         harnessProvider: any SystemHarnessProviding,
         harnessCatalog: HarnessCatalogSnapshot,
         disabledHarnessIDs: Set<String>,
         includeToolGuidelines: Bool
     ) -> HarnessSystemPromptOutput
     ```
   - Реализует `DefaultSystemHarnessProvider: SystemHarnessProviding` со статическим `public static let shared = DefaultSystemHarnessProvider()` и кастомным инициализатором `public init(snapshot: SystemHarnessDatasetSnapshot = BundledSystemHarnessDatasetLoader.loadDefaultSnapshot(), orchestratorBlueprint: any SystemHarnessBlueprintProtocol = DefaultOrchestratorHarnessGraph(), subagentBlueprint: any SystemHarnessBlueprintProtocol = DefaultSubagentHarnessGraph())`.

3. **Саб-агент C (`SystemHarnessDomainBridges` + `Domain` + `Core/Runtime`)**:
   - Создаёт `SystemHarnessDomainBridges.swift`, связывающий `AgentToolKind.defaultDefinition`, `AgentHarnessCommandKind.defaultSummary` и `AgentManifestDescriptor` с `DefaultSystemHarnessProvider.shared`.
   - Очищает хардкод из `AgentManifestDomainModels.swift`, `AgentToolDomainModels.swift`, `HarnessSystemPromptBuilder.swift`, `AgentReActLoopRunner.swift`.
   - Добавляет `isCustomSystemPrompt: Bool` в `AgentManifestDescriptor` и синхронизацию дефолтных манифестов в `AgentCatalogStore.loadCatalogConfiguration()`.
