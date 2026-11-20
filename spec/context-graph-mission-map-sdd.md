# SDD Спецификация: Интерактивный граф контекста «Context Graph Mission Map» (`FeatureOrchestration` + `PresentationState` + `DesignSystem` + `Domain` + `AppComposition`)

> **Документ:** Feature & Architecture Specification (SDD)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26+, Swift 6.2+)
> **Базовая архитектура:** [swift6-modular-architecture-sdd.md](swift6-modular-architecture-sdd.md)
> **Референс смежной фичи:** [pipeline-mission-control-sdd.md](pipeline-mission-control-sdd.md)
> **Статус:** `Draft — на ревью спецификации и архитектуры (до составления плана реализации)`
> **Дата:** `2026-11-20`

---

## 1. Резюме и цели (Executive Summary)

Вкладка **Граф** (`FeatureOrchestration/Context`, вкладка `.context`) перерабатывается из плоского вертикального списка плашек в **интерактивный визуальный граф контекста в духе Obsidian («Context Graph Mission Map»)**, способный наглядно и без потери производительности отображать контекст любого проекта — от десятков до тысяч узлов.

В основе UX лежит индустриальный паттерн **Progressive Disclosure (`Hover → Click Popover → Local Focus`)**:
1. **Макроуровень (Канвас графа):** интерактивная force-directed карта на базе готового Swift 6 движка (`Grape` / `ForceSimulation`) с плавным `pan` / `pinch-to-zoom` / перетаскиванием узлов, автоматическим затуханием подписей при отдалении (LOD) и **тремя переключаемыми линзами информативности** (`Architecture`, `Tokens`, `Health & Live`).
2. **Уровень беглого взгляда (`Hover Tooltip`):** при наведении курсора (с дебаунсом `~200 мс`) подсвечиваются узел и его 1-е кольцо соседей, а рядом без перекрытия кружка появляется лёгкий тултип с типом, названием и кратким описанием (`summary`).
3. **Уровень исследования (`Click Popover` — «Паспорт узла»):** клик по узлу подсвечивает его прямые связи (остальной граф приглушается до `~15%` opacity) и открывает над узлом нативный поповер в стиле `DSPopoverContainer` с ключевым контекстом без вываливания всего Markdown: статус валидации, `summary`, чипы границ модуля или `TechStack` (для `INDEX`), раскрываемые секции (`Ошибки`, `Файлы и тесты`, `AST-символы #L`, кликабельные `Связи`) и быстрые действия (`Open in Obsidian`, `Local Focus`, `@Mention` в промпт).
4. **Живой радар и правый нижний контроллер:** во время работы `[MA]` и субагентов граф в реальном времени пульсирует на узлах, читаемых через `query_context`, и сохраняет «тепловой след» за сессию. Все органы управления (линза, поповер фильтров/поиска и скоупа субагентов, `Zoom / Fit`, `Refresh`, индикатор/переключатель `ContextGraphMode`) компактно закреплены в правом нижнем углу по единому визуальному паттерну с контроллерами промпта.

Одновременно спецификация полностью восстанавливает упущенные бизнес-требования из `con-old/` (`con-runtime-context-graph.md` `AC-3`, `AC-5`, `AC-8`, `AC-9`, `AC-11` и проекцию скоупа субагентов).

### Архитектурные принципы SDD (незыблемые правила `AgenticFactoryKit`)
1. **Жёсткая изоляция слоёв (DAG):** `FeatureOrchestration`, `DesignSystem` и `PresentationState` **никогда не импортируют** `Engine*`, `PlatformServices` или соседние `Feature*`. Переход `Open in Obsidian` идёт через `OrchestrationActionPort`, переключение `ContextGraphMode` — напрямую через `@Environment(SettingsStore.self)`, а вставка `@Mention` — через `@Environment(PromptComposerStore.self)` (нулевое горизонтальное связывание с `FeatureChat`).
2. **Инкапсуляция внешнего SDK (`internal import`):** библиотека **`Grape`** (`ForceSimulation` + `Grape` из `li3zhen1/Grape`) подключается в `Package.swift` строго к одному таргету **`FeatureOrchestration`** и используется исключительно через `internal import` (аналогично `SwiftTerm` в `FeatureTerminal`, `STTextView` в `FeatureSourceControl` и `MCP` в `EngineRuntime`). Ни один тип `Grape` не протекает в `Domain`, `PresentationState` или `DesignSystem`.
3. **Честная конкурентность Swift 6.2 (`SE-0461`):** чистые алгоритмы фильтрации, построения подграфа `Local Focus`, вычисления визуальных весов и скоупа субагентов живут в `nonisolated` таргете `Domain`; реактивное состояние и UI — в `@MainActor` таргетах `PresentationState` / `DesignSystem` / `FeatureOrchestration`; фоновое пересканирование `.context/` — исключительно в `@concurrent` хелперах `AppComposition`.
4. **UI как конструктор LEGO (`DesignSystem` + `Zero-Hardcode`):** 100% цветов (включая цветовую кодировку типов узлов и статусов), типографики, отступов, иконок (`AppSymbols`), поповеров (`DSPopoverContainer`) и переводов (`AppStrings+Orchestration.swift` + `Localizable.xcstrings`, 100% EN/RU паритет) берутся из `DesignSystem`.
5. **Когезивная модульность (No God Files):** каждый `.swift`-файл строго **`< 500` строк**, содержит 4-строчный семантический заголовок `ABOUTME / ROLE / BOUNDARIES / CONTEXT` на русском языке и `0` `public`-объявлений за пределами `AppComposition`.

---

## 2. Целевая декомпозиция по слоям (`AgenticFactoryKit`)

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        RESB["RuntimeEventStreamBinder\n(Live query_context Pulse & Debounced Auto-Rescan)"]
        LOP["LiveOrchestrationAndInspectorPorts\n(openContextNodeInObsidian, @concurrent Scan)"]
    end

    subgraph FOrch["FeatureOrchestration/Context (@MainActor + internal import Grape)"]
        CGW["ContextGraphWidget\n(Root Host: Canvas + Floating Overlays + EmptyState)"]
        CGCV["ContextGraphCanvasView\n(Grape ForceDirectedGraph, Pan/Zoom, LOD, Lenses, Live Pulse)"]
        CGHT["ContextGraphHoverTooltipView\n(Debounced Smart-Positioned Glance Tooltip)"]
        CGNP["ContextGraphNodePopoverView\n(Node Passport Popover: Summary, Chips, Errors, Files, AST, Relations, Actions)"]
        CGBC["ContextGraphBottomControlBarView\n(Bottom-Right Floating Toolbar: Lens, Filters, Zoom/Fit, Refresh, Mode)"]
        CGFP["ContextGraphFilterPopoverView\n(Search, Entity Types, Errors Only, Depth, Subagent Scope)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        OS["OrchestrationStore + OrchestrationStore+ContextGraph\n(Graph Snapshot, Live Radar State, Lens/Filter/Focus State)"]
        SS["SettingsStore\n(Single Source of Truth: contextGraphMode)"]
        PCS["PromptComposerStore\n(applyAtMentionCandidate / addMention)"]
        DS["DesignSystem\n(ThemePalette, DSPopoverContainer, DSBadge, DSChip, DSButton, DSEmptyState)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(ContextGraphProjectionEngine, ContextGraphLensMode,\nContextGraphFilterCriteria, ContextGraphLiveActivityState)"]
        ENG["EngineContext & EngineRuntime & PlatformServices\n(WorkspaceContextGraphScanner, AgentEventBus, WorkspaceSystemService)"]
    end

    RESB --> OS
    LOP --> OS
    LOP --> ENG

    CGW --> CGCV & CGHT & CGNP & CGBC
    CGBC --> CGFP
    CGW & CGCV & CGNP & CGBC & CGFP --> OS
    CGBC --> SS
    CGNP --> PCS
    CGW & CGCV & CGHT & CGNP & CGBC & CGFP --> DS
    OS --> DOM
    ENG --> DOM
```

---

## 3. Архитектурный дизайн по модулям

### 3.1. `Domain` (`nonisolated`, Pure `Foundation`)

Максимально переиспользуются уже существующие доменные сущности (`ContextGraphSnapshot`, `ContextGraphNodeDescriptor`, `ContextRelationEdge`, `ContextValidationIssue`, `SwiftASTSymbolDescriptor`, `TechStackItemDescriptor`, `SubagentWorkingContextSnapshot`, `AgentContextGraphMode`, `AtMentionCandidateDescriptor`) без дублирования моделей.

Добавляется один когезивный файл `Domain/ValueObjects/ContextGraphMissionMapModels.swift` (чистые `Sendable, Equatable` типы и детерминированный движок проекции):

1. **Линза информативности (`ContextGraphLensMode: String, Sendable, CaseIterable`):**
   - `.architecture` — цвет по типу сущности (`INDEX`, `SYS`, `MOD`, `CON`, `FLOW`, `DEC`), размер кружка пропорционален степени связанности (количеству входящих и исходящих рёбер).
   - `.tokens` — размер и визуальная насыщенность пропорциональны `markdownTokens`, узлы Turn-0 (`treeDepth <= 2` и eligible для `<context_graph_index>`) получают явное внешнее кольцо; в сводке отображается бюджет `systemPromptIndexTokens` vs `totalMarkdownTokens`.
   - `.healthAndLive` — нейтральный фон для здоровых узлов и высокий контраст для узлов с `.error`/`.warning` валидации, `untracked`-индикатора на `INDEX` и живых/посещённых агентом узлов.
2. **Критерии фильтрации и фокуса (`ContextGraphFilterCriteria`, `ContextGraphLocalFocus`):**
   - `searchQuery: String` (поиск по `title`, `id`, `fileStem`, `tags`, `summaryText`);
   - `includedKinds: Set<ContextEntityKind>` (по умолчанию все 6 типов);
   - `onlyWithIssues: Bool`;
   - `maxTreeDepth: Int?` (ограничение глубины `treeDepth` для разгрузки гигантских графов);
   - `scopedActorTag: AgentActorTag?` (`nil` = весь граф, `.mainAgent` = контур `[MA]`, `.subagent(N)` = рабочий срез конкретного субагента);
   - `localFocus: ContextGraphLocalFocus?` (`centerNodeID: String`, `hops: Int` — `1` или `2`).
3. **Модель живого радара (`ContextGraphLiveActivityState: Sendable, Equatable`):**
   - `activeNodeIDs: Set<String>` — узлы, к которым агент обращается прямо сейчас (`query_context` в процессе или свежий импульс);
   - `activeEdgeKeys: Set<String>` — активные рёбра перехода;
   - `visitedNodeHitCounts: [String: Int]` — накопленный «тепловой след» обращений за активную сессию (чистый in-memory счётчик, `0` записей в JSONL);
   - `lastAccessedByActor: [String: AgentActorTag]` — какой агент последним читал узел.
4. **Чистый движок проекции (`ContextGraphProjectionEngine`):**
   - Принимает `ContextGraphSnapshot`, `ContextGraphFilterCriteria`, `ContextGraphLocalFocus?`, `SubagentWorkingContextSnapshot?` и `ContextGraphLiveActivityState`.
   - Возвращает детерминированный `ContextGraphProjectedScene`:
     - `visibleNodes: [ContextGraphProjectedNode]` (с вычисленным нормализованным радиусом, флагом `isTurnZeroIncluded`, `isInActorScope`, `isDimmed`, `heatLevel`, `isPulsing`);
     - `visibleEdges: [ContextGraphProjectedEdge]` (разделение `Tier A: CONTAINS` и `Tier B: IMPLEMENTS / USES / ROUTES_TO / SUPERSEDES`, флаг `isBroken`, `isHighlighted`);
     - `highlightedNeighborIDs(for selectedNodeID: String) -> Set<String>` — мгновенный расчёт 1-го кольца соседей для Hover/Click;
     - `turnZeroTokenBudget` и `totalTokenBudget` для сводки в линзе `Tokens`.
   - Полностью тестируется в `DomainTests` на малых (10 узлов), средних (66 узлов) и крупных синтетических графах (1000+ узлов), включая `Local Focus` 1–2 хопа и скоуп субагентов.

---

### 3.2. `EngineContext`, `EngineRuntime` и `PlatformServices` (`nonisolated`, `0% SwiftUI`)

Существующий бэкенд уже содержит почти всё необходимое (`WorkspaceContextGraphScanner`, `SwiftASTSymbolScanner`, `WorkspaceTechStackScanner`, `ObsidianGraphBridgeService`, `WorkspaceSystemService.openInObsidianOrFinder`). Изменения здесь минимальны и не ломают текущие контракты:

1. **Сигнал живого чтения `query_context` (`EngineRuntime`):**
   - `QueryContextToolExecutor` при выполнении вызова `query_context(node_id, depth, include_ast)` уже работает в контуре `AgentKernel` / `AgentEventBus`. Если событие инструмента уже содержит имя `query_context` и аргумент `node_id` (или через лёгкий runtime-сигнал шины), `RuntimeEventStreamBinder` извлекает целевой `node_id` и его `actorTag` без записи дополнительного мусора в `events-*.jsonl`.
2. **Открытие в Obsidian / Finder (`PlatformServices`):**
   - Переиспользуется существующий метод `WorkspaceSystemService.openInObsidianOrFinder(canonicalFilePath:)` — никакой дублирующей платформенной логики не создаётся.
3. **Декларативные права скоупа субагентов (`SystemHarness`):**
   - Переиспользуются `SubagentWorkingContextSnapshot.scopedContextNodeIDs` и `SystemHarnessAgentRoleSpec` (уже пробрасываемые в `OrchestrationStore`).

---

### 3.3. `PresentationState` (`@MainActor`, зависит только от `Domain`)

1. **Расширение `OrchestrationActionPort` (`Struct Witness`):**
   - `openContextNodeInObsidian: @MainActor (_ canonicalFilePath: String) -> Void` — открывает `.md`-файл узла в Obsidian (или в Finder при отсутствии Obsidian). Дефолт в `.noop` и `.previewMock` — пустое замыкание.
2. **Расширение `OrchestrationStore` в отдельном файле `OrchestrationStore+ContextGraph.swift` (соблюдение потолка `< 500` строк):**
   - Реактивное состояние графа:
     - `contextGraphLens: ContextGraphLensMode = .architecture`
     - `contextGraphFilter: ContextGraphFilterCriteria = .default`
     - `contextGraphLocalFocus: ContextGraphLocalFocus? = nil`
     - `contextGraphLiveActivity: ContextGraphLiveActivityState = .idle`
   - Вычисляемая проекция `projectedContextGraph: ContextGraphProjectedScene` (через `ContextGraphProjectionEngine` с учётом активного `subagentContexts` и `roleSpecsByTag`).
   - Методы управления из UI и биндера:
     - `setContextGraphLens(_:)`
     - `updateContextGraphFilter(_:)` / `resetContextGraphFilters()`
     - `focusContextGraphLocally(on nodeID: String, hops: Int = 1)` / `exitContextGraphLocalFocus()`
     - `openContextNodeInObsidian(_ node: ContextGraphNodeDescriptor)`
     - `recordContextGraphNodeAccess(nodeID: String, actorTag: AgentActorTag)` / `clearActiveContextGraphPulse(nodeID: String)` / `resetContextGraphLiveActivity()`
3. **Единые источники правды без дублирования сторов:**
   - Переключение `ContextGraphMode` (`.enabled` / `.disabled`) в правом нижнем контроллере вызывает существующий `SettingsStore.setContextGraphMode(_:)` через `@Environment(SettingsStore.self)`.
   - Кнопка `@Mention` в поповере узла собирает `AtMentionCandidateDescriptor` для выбранного `ContextGraphNodeDescriptor` и передаёт его в существующий `PromptComposerStore.applyAtMentionCandidate(_:)` через `@Environment(PromptComposerStore.self)` — без создания новых кросс-модульных портов.

---

### 3.4. `DesignSystem` (`@MainActor`, `0%` бизнес-логики)

Все элементы UI строятся строго поверх существующих токенов и примитивов без хардкода:

1. **Переиспользование существующих примитивов (`DRY`):**
   - `DSPopoverContainer` и `DSPopoverOptionRow` — единый стиль поповеров «Паспорт узла» и «Фильтры и поиск» (визуально идентично `Local Permissions` и `Context & Mentions`).
   - `DSBadge`, `DSChip`, `DSButton`, `DSIconButton`, `DSSegmentedControl`, `DSDivider`, `DSEmptyState`, `DSTextField`.
2. **Цветовая кодировка слоёв графа в `ThemePalette`:**
   - Маппинг 6 типов узлов (`INDEX`, `SYS`, `MOD`, `CON`, `FLOW`, `DEC`), статусов валидации (`.error` / `.warning`), рёбер (`Tier A` / `Tier B` / broken) и пульсации живого радара выполняется строго через семантические слоты `ThemePalette` (Light / Warm Graphite) без сырых hex-литералов в `FeatureOrchestration`.
3. **Локализация и Accessibility:**
   - Все новые строки (названия 3 линз, контролы фильтрации, `Local Focus` / `Exit Focus`, секции «Паспорта узла»: `Errors`, `Files & Tests`, `AST Symbols`, `Relations`, `Tech Stack`, действия `Open in Obsidian` / `Mention in Chat`, сводка `Turn-0 / Total`, статусы `ContextGraphMode`) добавляются в `AppStrings+Orchestration.swift` и `Localizable.xcstrings` со 100% EN/RU паритетом.
   - Новые стабильные `AppAccessibilityIDs.Orchestration.*` для канваса, узлов, поповера паспорта, тултипа и правого нижнего контроллера.

---

### 3.5. `FeatureOrchestration/Context` (`@MainActor`, `internal import Grape`, каждый файл `< 500` строк)

Текущий `ContextGraphWidget.swift` заменяется на **6 когезивных SRP-файлов**:

1. **`ContextGraphWidget.swift`** — корневой хост-композитор:
   - Если `orchestrationStore.contextGraph == nil || isEmpty` — рендерит чистый `DSEmptyState` с кнопкой `Refresh`.
   - Иначе — `ZStack` на всю область вкладки (прозрачный/чистый фон канваса):
     - Базовый слой: `ContextGraphCanvasView` на `100%` ширины и высоты.
     - Верхний левый компактный оверлей (только при необходимости): плашка `Exit Focus (node · N hops)` при активном `Local Focus` и компактный чип-предупреждение `Untracked (N)` (кликабельный — открывает список неотслеживаемых файлов) или сводка бюджета `Turn-0 / Total` в линзе `Tokens`.
     - Плавающий слой `ContextGraphHoverTooltipView` (при наведении на кружок, non-interactive `allowsHitTesting(false)`).
     - Нативный поповер `ContextGraphNodePopoverView`, привязанный к экранной позиции выбранного узла (закрывается по `Esc` или клику по пустому канвасу).
     - Правый нижний угол: `ContextGraphBottomControlBarView`.
2. **`ContextGraphCanvasView.swift`** — обёртка над `internal import Grape`:
   - Инкапсулирует `ForceDirectedGraph` (`ForceSimulation` + `Grape`), настраивает физику пружин (отталкивание `manyBody`, пружины `link`, коллизии `collide`, мягкое центрирование) и **останавливает тик симуляции после стабилизации** (`0%` CPU в покое).
   - Поддерживает `pan`, `pinch-to-zoom`, перетаскивание узлов, программные `Zoom + / - / Fit to Screen` с плавной анимацией `~250 мс`.
   - Реализует **LOD (Level of Detail)**: при отдалении текстовые подписи узлов плавно исчезают, оставляя читаемую силуэтную карту; при приближении или наведении подписи проявляются.
   - Отрисовывает активную линзу (`Architecture` / `Tokens` / `Health & Live`), внешнее кольцо Turn-0, ореолы ошибок, приглушение несвязанных узлов (`~15%` opacity) при выборе узла и живую пульсацию `query_context`.
3. **`ContextGraphHoverTooltipView.swift`** — лёгкий тултип наведения (`AC-2`):
   - Появляется с дебаунсом `~200 мс` при наведении на узел и мгновенно исчезает при уходе курсора или открытии клик-поповера.
   - Показывает бейдж типа (`MOD`, `CON`, `SYS` и т.д.), название узла и краткую суть (`summaryText`, до 2 строк) с умным смещением от краёв viewport без перекрытия самого узла.
4. **`ContextGraphNodePopoverView.swift`** — «Паспорт узла» по клику (`AC-3`, `AC-4`):
   - Оформлен в `DSPopoverContainer` (макс. ширина `~340pt`, адаптивная высота с внутренним скроллом, без вываливания `markdownBody`):
     - **Шапка:** бейдж типа, заголовок, статус валидации, относительный путь и вес токенов (`markdownTokens` / `querySliceTokens`).
     - **Суть:** `summaryText` (до 3 строк) + горизонтальные чипы границ модуля (`unit`, `execution`, `visibility`, `constraints`) или `TechStack` (для узла `INDEX`).
     - **Раскрываемые компактные секции (`DisclosureGroup` / сворачиваемые блоки, свёрнуты по умолчанию кроме `Ошибок`, если они есть):**
       - `Ошибки валидации (N)` — конкретные причины проблем (`missingSourceFile`, `brokenRelation`, `untracked`, нарушения схемы).
       - `Файлы и тесты (N)` — список `sourceFiles` / `testFiles` с пометкой отсутствующих.
       - `AST-символы (N)` — список извлечённых деклараций с `#L<line>` якорями.
       - `Связи (N)` — `relations` с бейджем типа ребра (`CONTAINS`, `USES`, `IMPLEMENTS`, `ROUTES_TO`), подсветкой битых и **переходом к целевому узлу по клику**.
     - **Строка быстрых действий (футер поповера):** `Open in Obsidian`, `Local Focus` (1–2 хопа) и `@Mention` (вставка в промпт).
5. **`ContextGraphBottomControlBarView.swift`** — правый нижний контроллер (`AC-5`):
   - Компактная плавающая капсула/панель в правом нижнем углу (визуально выдержана в стиле нижней строки контроллеров композера промпта):
     - Селектор линзы (`Architecture` / `Tokens` / `Health & Live`) — компактная кнопка с поповером или сегмент.
     - Кнопка `Фильтры и поиск` (с точкой-индикатором, если фильтры активны) → открывает `ContextGraphFilterPopoverView`.
     - Группа камеры: `Zoom -`, `Fit`, `Zoom +`.
     - Кнопка `Refresh` (с индикатором загрузки).
     - Компактный переключатель/статус `ContextGraphMode` (`Graph: On / Off` → `SettingsStore`).
6. **`ContextGraphFilterPopoverView.swift`** — поповер фильтров и поиска (`AC-5`, `AC-8`):
   - Внутри `DSPopoverContainer`: поле поиска (`DSTextField`), чипы типов сущностей (`INDEX`, `SYS`, `MOD`, `CON`, `FLOW`, `DEC`), тумблер `Только с ошибками`, выбор глубины `treeDepth`, выбор скоупа агента (`Все`, `[MA]`, `[SA-*]`) и кнопка `Сбросить фильтры`.

---

### 3.6. `AppComposition` (`@MainActor` + `@concurrent`)

1. **`LiveOrchestrationAndInspectorPorts.swift`:**
   - В фабрику `OrchestrationActionPort` добавляется обработчик `openContextNodeInObsidian`, делегирующий в `services.workspaceSystemService.openInObsidianOrFinder(canonicalFilePath:)`.
2. **`RuntimeEventStreamBinder.swift`:**
   - **Живой радар `query_context`:** при поступлении события вызова инструмента `query_context` для активной сессии извлекается `node_id` и `actorTag`, вызывается `workbench.orchestration.recordContextGraphNodeAccess(nodeID:actorTag:)` и запускается отменяемый таймер авто-снятия активной пульсации (`~1.5s`), оставляя узел в `visitedNodeHitCounts`. При завершении/отмене хода или смене сессии активные пульсации гарантированно сбрасываются.
   - **Реактивное авто-пересканирование (`con-old AC-9`):** добавляется дебаунсированный (`~600 мс`) фоновый рескан `scheduleDebouncedContextGraphRefresh()` внутри `@concurrent` хелпера при:
     - событиях `.fileChanged` в `RuntimeEventStreamBinder`;
     - откатах/ревертах файлов (`revertFile`, `revertAllFiles`, `rollbackToTurn`) в `LiveSourceControlPorts` / `LiveChatAndComposerPorts`;
     - промоушене `Scratch → Project` в `LiveProjectsAndSettingsPorts`;
     - завершении/активности команд в интегрированном терминале (с debounce).

---

## 4. Ключевые пользовательские сценарии (Use Cases)

- **`UC-1` (Быстрый обзор архитектуры):** Пользователь открывает вкладку «Граф», сразу видит топологию проекта без скролла плашек, цвета слоёв, масштаб и проблемные зоны; управляет камерой трекпадом или кнопками `Zoom / Fit`.
- **`UC-2` (Мгновенное чтение сути при наведении):** Наведение курсора на узел мягко подсвечивает узел и его ближайшие связи и показывает лёгкий тултип с типом, названием и `summary`.
- **`UC-3` (Инспекция «Паспорта узла» по клику):** Клик по узлу приглушает остальной граф, подсвечивает связи и открывает поповер с `summary`, границами/`TechStack`, раскрываемыми ошибками, файлами, AST-символами и кликабельными связями.
- **`UC-4` (Навигация по большому графу через `Local Focus` и фильтры):** На графе из сотен узлов пользователь сужает область через поиск, фильтр глубины/типов или кнопку `Local Focus` (`1–2` хопа) и возвращается назад кнопкой `Exit Focus`.
- **`UC-5` (Живой радар и скоуп субагентов):** Во время хода видно, какие узлы прямо сейчас читают `[MA]` и субагенты (`query_context`), а фильтр скоупа позволяет увидеть точную границу контекста конкретного субагента.
- **`UC-6` (Аудит токенов и здоровья графа):** Переключение в линзу `Tokens` показывает самые тяжёлые узлы и контур Turn-0 (`treeDepth <= 2`), а линза `Health & Live` мгновенно выделяет ошибки валидации и `untracked`-файлы.
- **`UC-7` (Интеграция с рабочим процессом):** Из поповера узла пользователь открывает файл в Obsidian/Finder, переходит по связям или вставляет `@узел` в промпт, а в правом нижнем контроллере видит и переключает `ContextGraphMode`.

---

## 5. Сводная матрица Acceptance Criteria (`AC-1` .. `AC-10`)

| ID | Критерий приёмки | Участвующие модули | Способ верификации |
| :--- | :--- | :--- | :--- |
| **AC-1** | **Интерактивный канвас на `Grape` и масштабируемость:** плавный pan, pinch-to-zoom, drag узлов, LOD-затухание подписей при отдалении, `0%` CPU после стабилизации; `Grape` изолирован через `internal import` только в `FeatureOrchestration`. | `Package.swift`, `FeatureOrchestration` | Проверка сборки Swift 6.2 + тест/превью на 66 и 1000+ синтетических узлах |
| **AC-2** | **Умный `Hover Tooltip`:** дебаунс `~200 мс`, подсветка узла и 1-го кольца соседей, показ типа, названия и `summary` (до 2 строк) без перекрытия узла. | `Domain`, `FeatureOrchestration`, `DesignSystem` | Preview + интерактивная проверка в `MCP COOP.app` |
| **AC-3** | **Поповер «Паспорт узла» по клику:** подсветка прямых связей + затемнение остального графа (`~15%`), нативный `DSPopoverContainer` (закрытие по `Esc` / клику вне), `summary` (до 3 строк), чипы границ/`TechStack`, раскрываемые `Ошибки`, `Файлы/Тесты`, `AST (#L)`, кликабельные `Связи`. | `Domain`, `PresentationState`, `FeatureOrchestration`, `DesignSystem` | Unit-тесты проекции + проверка поповера в Light/Dark |
| **AC-4** | **Действия из поповера узла:** `Open in Obsidian` (с fallback в Finder, `con-old AC-8`), `Local Focus` (`1–2` хопа + плашка `Exit Focus`), `@Mention` (передача в `PromptComposerStore`). | `PresentationState`, `FeatureOrchestration`, `AppComposition` | Unit-тесты портов и `PromptComposerStore` + ручная проверка |
| **AC-5** | **Правый нижний контроллер:** плавающая панель в стиле промпта с выбором 3 линз, поповером `Фильтры и поиск`, `Zoom - / Fit / +`, `Refresh` и статусом/переключателем `ContextGraphMode`. | `PresentationState`, `FeatureOrchestration`, `DesignSystem` | Preview + `FeaturesTests` + проверка `SettingsStore.contextGraphMode` |
| **AC-6** | **3 линзы информативности кружков:** `Architecture` (типы и степень связанности), `Tokens` (вес токенов, кольцо Turn-0 `treeDepth <= 2`, бюджет `Turn-0 / Total`), `Health & Live` (ошибки валидации, `untracked`, живая активность). | `Domain`, `PresentationState`, `FeatureOrchestration`, `DesignSystem` | Unit-тесты `ContextGraphProjectionEngine` в `DomainTests` |
| **AC-7** | **Живой радар обращений агента:** пульсация узлов и рёбер при вызове `query_context` со стороны `[MA]`/`[SA]` + «тепловой след» за сессию, авто-сброс активного импульса без записи шума в JSONL. | `Domain`, `EngineRuntime`, `PresentationState`, `AppComposition`, `FeatureOrchestration` | Unit-тесты `OrchestrationStore` + `RuntimeEventStreamBinder` |
| **AC-8** | **Скоуп субагентов:** выбор `[MA]` или `[SA-*]` в фильтре подсвечивает доступный агенту контекстный срез и затемняет недоступные узлы. | `Domain`, `PresentationState`, `FeatureOrchestration` | Unit-тесты `ContextGraphProjectionEngine` + `PresentationStateTests` |
| **AC-9** | **Реактивная авто-синхронизация (`con-old AC-9`):** дебаунсированное фоновое `@concurrent` пересканирование при правках файлов агентом, `Revert`/`Undo`, промоушене `Scratch → Project` и активности в терминале. | `AppComposition`, `PresentationState` | Интеграционные тесты в `AppCompositionTests` |
| **AC-10** | **Честный `Empty State`, `DesignSystem` и верификация:** `DSEmptyState` без мок-узлов при отсутствии `.context/`, `100%` токены/символы/локализация `EN/RU`, `< 500` строк на файл, `0` нарушений DAG, зелёный `make verify` и синхронизация `.context/` (`01 -> 02 -> 03`). | Все затронутые таргеты + `.context/` | `make verify` + `python3 scripts/03-context-check.py --strict` (`errors=0 \| warnings=0`) |

---

## 6. Архитектурные ограничения, масштабируемость и риски (Guardrails)

- **Валидация `Grape` на входе (первый проверочный шаг плана):** перед написанием UI-кода проверяется совместимость конкретной версии `li3zhen1/Grape` со строгими флагами Swift 6.2 (`ExistentialAny`, `InternalImportsByDefault`, `NonisolatedNonsendingByDefault`, `.defaultIsolation(MainActor.self)`). Если `Grape` порождает несовместимые ворнинги/ошибки компилятора в UI-слое, используется запасной архитектурный путь: подключение только его headless-ядра `ForceSimulation` (или собственный Barnes-Hut layout) поверх нативного SwiftUI `Canvas` без изменения контрактов `Domain` и `PresentationState`.
- **Защита производительности на больших графах (500–2000+ узлов):**
  - В `ContextGraphProjectionEngine` при количестве узлов свыше порога по умолчанию автоматически включается мягкий LOD (скрытие текстовых меток на макро-зуме и приоритет рёбер `CONTAINS`), а симуляция `ForceSimulation` автоматически засыпает после сходимости энергий (`0%` CPU в покое).
  - Реактивный авто-рескан в `RuntimeEventStreamBinder` строго дебаунсируется (`~600 мс`) и выполняется в `@concurrent`, чтобы серия быстрых правок файлов агентом не перегружала диск и `@MainActor`.
- **Запрет редактирования legacy:** `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и `con-old/` остаются строго `read-only`.
- **Отсутствие залипших индикаторов:** при завершении/отмене хода или переключении сессии активные импульсы `query_context` и локальное состояние `Local Focus` детерминированно сбрасываются.
- **Обязательная синхронизация `.context/` после реализации:** прогон `01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict` (`errors=0 | warnings=0`) с обновлением `mod-feature-orchestration.md`, `mod-presentation-state.md`, `mod-domain-value-objects.md`, `mod-app-composition.md`, `flow-context-progressive-retrieval.md` и `con-context-graph-v3.md`.
