# SDD Спецификация: Интерактивный граф контекста «Context Graph Mission Map» (`FeatureOrchestration` + `PresentationState` + `DesignSystem` + `Domain` + `AppComposition`)

> **Документ:** Feature & Architecture Specification (SDD — As-Built SSOT)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26+, Swift 6.2+)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md)
> **Референс смежной фичи:** [pipeline-mission-control-sdd.md](pipeline-mission-control-sdd.md)
> **Контракт `.context/`:** [con-context-graph-mission-map.md](../.context/entities/contracts/con-context-graph-mission-map.md)
> **Статус:** `✅ Implemented — коммит 27ce37f (365/365 тестов, 0 audit issues, .context/ errors=0 | warnings=0)`
> **Дата:** `2026-11-20` (актуализировано `2026-11-21`)

---

## 1. Резюме и цели (Executive Summary)

Вкладка **Граф** (`FeatureOrchestration/Context`, вкладка `.context`) переработана из плоского вертикального списка плашек в **интерактивный визуальный граф контекста в духе Obsidian («Context Graph Mission Map»)** поверх `theme.surfaceContent` (единый фон с `Telemetry` и `Harness`), способный наглядно и без потери производительности отображать контекст любого проекта — от десятков до тысяч узлов.

В основе UX лежит индустриальный паттерн **Progressive Disclosure (`Hover Tooltip → Click Popover → Local Focus`)**:
1. **Макроуровень (Канвас графа):** интерактивная force-directed карта на базе zero-dependency Swift 6.2 движка **`ContextGraphLayoutEngine`** (`SIMD2<Double>` Barnes-Hut + Spring + `CollideForce` по радиусу + `RadialForce` по `treeDepth` + постоянный `Pin/Unpin`, засыпающий на `0%` CPU после сходимости) и нативного SwiftUI `Canvas` (`ContextGraphCanvasRenderer`) с направленными стрелками, плавным `pan` / `pinch-to-zoom` / `drag` / `Fly-to-Node`, автоматическим затуханием подписей (LOD, обрезка `24` символа, скрытие подписи под активным узлом) и **тремя переключаемыми линзами информативности** (`Architecture`, `Tokens`, `Health & Live`).
2. **Уровень беглого взгляда (`Hover Tooltip`):** при наведении курсора (`NSCursor.pointingHand`, дебаунс `~200 мс`) подсвечиваются узел и его 1-е кольцо соседей, а прямо над кружком появляется неинтерактивный Liquid Glass тултип с центрированным хвостиком Безье (`DSBubbleTooltipSurface`) — бейдж типа, название, токены узла (`markdownTokens`) и слайс-токены (`querySliceTokens`).
3. **Уровень исследования (`Click Popover` — «Паспорт узла»):** клик по узлу подсвечивает его прямые связи (остальной граф приглушается до `~15%` opacity) и открывает нативный macOS 26 **`.popover(attachmentAnchor:arrowEdge:)`** (`DSPopoverContainer(surface: .nativeGlass)`) ровно по координатам узла: полный необрезаемый `summaryText`, чипы границ модуля или `TechStack` (для `INDEX`), единую адаптивную прокручиваемую область (`maxBodyScrollHeight = 360pt`, скролл только при переполнении), раскрываемые секции (`Ошибки валидации`, сгруппированные по файлам `Files & Tests` с вложенными AST `#L` символами и `.truncationMode(.middle)`, кликабельные `Связи` с `Fly-to-Node`), `.chromeless` кнопки `Pin` (синяя только при pinned) / `Close` (1-в-1 как в левом сайдбаре) и футер действий (`Open in Obsidian`, `Local Focus`, `@Mention`).
4. **Живой радар и двухуровневое управление:** во время работы `[MA]` и субагентов граф в реальном времени пульсирует на узлах, читаемых через `query_context` (через эфемерный `AgentEventBus.subscribeContextQueryPulses()`, `0` записей в JSONL), и сохраняет «тепловой след» за сессию. Управление разделено на компактную плавающую мини-капсулу камеры (`− / Fit / +`) в правом нижнем углу канваса (`ContextGraphCanvasMiniBarView`) и выровненный по правому краю футер карточки (`ContextGraphFooterControlBarView` в `TabbedCardContainer.bottomBar`): линза (`⌄` с семантическим тоном), фильтр (с точкой по `hasPopoverFiltersActive`), 1-клик тоггл `Issues` (по `projectedContextGraph.hasCriticalErrors`), 1-клик сегмент глубины (`1 2 3 4` и иконка графа `All` в стиле `.ds(.bare)` с дефолтом `1` и мягким dimming более глубоких узлов и рёбер) и единая кнопка `Reset & Refresh` (`↻`), сбрасывающая линзу в `.architecture`, фильтры в `.default`, Local Focus, выделение/пины и камеру (`Fit`) с пересканированием `.context/`. Переключатель `ContextGraphMode` (`Graph: On/Off`) удалён с экрана графа и живёт исключительно в Настройках (`SettingsStore`).
5. **Иерархическая визуализация, плавная камера и тачпад:** в линзе `Architecture` размер узлов определяется строго уровнем вложенности `treeDepth` (`0 > 1 > 2 > 3 > 4+`), независимо от числа связей (`degree`); кружки узлов в `ContextGraphCanvasRenderer+Nodes.swift` рендерятся чистыми матовыми с центрированной ambient-тенью вокруг и тонким контуром строго на `ThemePalette`; кнопки камеры и `Fly-to-Node` плавно интерполируются через `AnimatedContextGraphCanvas: Animatable`, а тачпад-скролл (`2-finger pan`) и `⌘`-scroll / колесо мыши (`zoom`) обрабатываются через `ContextGraphScrollWheelMonitor` строго внутри границ видимого окна графа.

### Архитектурные принципы SDD (незыблемые правила `AgenticFactoryKit`)
1. **Жёсткая изоляция слоёв (DAG):** `FeatureOrchestration`, `DesignSystem` и `PresentationState` **никогда не импортируют** `Engine*`, `PlatformServices` или соседние `Feature*`. `Open in Obsidian` идёт через `OrchestrationActionPort`, `ContextGraphMode` — напрямую через `@Environment(SettingsStore.self)`, `@Mention` — через `@Environment(PromptComposerStore.self)`.
2. **Нулевые внешние зависимости (задокументированное решение вместо `Grape`):** при проверке в Фазе 0 `li3zhen1/Grape` (`1.1.0` и `main`) не собрался под Xcode 27.2 / macOS 26 SDK (`@inlinable` + макрос `@State` на `private _dragState`), а `ForceSimulation` скрывает координаты под `package var`. Реализован чистый Swift 6.2 `ContextGraphLayoutEngine` без добавления зависимостей в `Package.swift`.
3. **Честная конкурентность Swift 6.2 (`SE-0461`):** чистые алгоритмы фильтрации, `Local Focus`, скоупа субагентов и визуальных весов живут в `nonisolated` таргете `Domain`; реактивное состояние и UI — в `@MainActor` таргетах `PresentationState` / `DesignSystem` / `FeatureOrchestration`; фоновое пересканирование `.context/` — в `@concurrent` хелперах `AppComposition`.
4. **UI как конструктор LEGO (`DesignSystem` + `Zero-Hardcode`):** 100% цветов (`ThemePalette`), метрик (`DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSTypography`, `DSAnimation`), иконок (`AppSymbols`), контролов (`DSIconButton(variant: .chromeless)`, `DSChip`, `DSToggle`, `DSPopoverContainer(surface: .nativeGlass)`, `DSPopoverOptionRow`, `DSBubbleTooltipSurface`, `.pointingHandCursor()`) и переводов (`AppStrings+ContextGraph.swift` + `Localizable.xcstrings`, 100% EN/RU паритет) берутся из `DesignSystem`.
5. **Когезивная модульность (No God Files):** каждый `.swift`-файл строго **`< 500` строк**, содержит 4-строчный заголовок `ABOUTME / ROLE / BOUNDARIES / CONTEXT` на русском языке и `0` `public`-объявлений вне `AppComposition`.

---

## 2. Целевая декомпозиция по слоям (`AgenticFactoryKit`)

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        RESB["RuntimeEventStreamBinder\n(Live query_context Pulse & Debounced Auto-Rescan)"]
        LOP["LiveOrchestrationAndInspectorPorts\n(openContextNodeInObsidian, @concurrent Scan)"]
    end

    subgraph FOrch["FeatureOrchestration/Context (@MainActor, 11 SRP files)"]
        CGW["ContextGraphWidget\n(Root Host: Canvas, Native .popover, Status Overlay, EmptyState, viewportResetToken)"]
        CGLE["ContextGraphLayoutEngine\n(SIMD2 Barnes-Hut, Spring, Collide, Radial, Pin, 0% Idle CPU)"]
        CGCR["ContextGraphCanvasRenderer + Nodes\n(Ambient-Shadow Matte Nodes, Edges, 3 Lenses, Turn-0 Ring, Pin, LOD)"]
        CGCV["ContextGraphCanvasView + ScrollWheelMonitor\n(Animatable Camera, Pan/Zoom/Drag, Trackpad/Wheel, Fly-to-Node, Hover, pointingHand)"]
        CGHT["ContextGraphHoverTooltipView\n(DSBubbleTooltipSurface: Type, Title, Tokens + Slice Tokens)"]
        CGNP["ContextGraphNodePopoverView\n(Native Glass Passport: Full Summary, File-Grouped AST, Actions)"]
        CGMB["ContextGraphCanvasMiniBarView\n(Floating Bottom-Right Camera Capsule: Zoom Out / Fit / Zoom In)"]
        CGFC["ContextGraphFooterControlBarView\n(TabbedCardContainer.bottomBar: Lens, Filter, Issues, Depth 1-4/All, Reset & Refresh)"]
        CGFP["ContextGraphFilterPopoverView\n(Search, Entity Types, Subagent Scope)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        OS["OrchestrationStore + OrchestrationStore+ContextGraph\n(Graph Snapshot, Live Radar, Lens/Filter/Focus)"]
        SS["SettingsStore\n(Single Source of Truth: contextGraphMode)"]
        PCS["PromptComposerStore\n(applyAtMentionCandidate)"]
        DS["DesignSystem\n(ThemePalette, DSBubbleTooltipSurface, DSPopoverContainer, DSToggle, DSIconButton)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(ContextGraphMissionMapModels, ContextGraphProjectionEngine)"]
        ENG["EngineContext & EngineRuntime & EngineSandbox & PlatformServices\n(WorkspaceContextGraphScanner, AgentEventBus Pulses, WorkspaceSystemService)"]
    end

    RESB --> OS
    LOP --> OS
    LOP --> ENG

    CGW --> CGCV & CGHT & CGNP & CGMB
    CGCV --> CGLE & CGCR
    CGFC --> CGFP
    CGW & CGCV & CGNP & CGFC & CGFP --> OS
    CGNP --> PCS
    CGW & CGCV & CGCR & CGHT & CGNP & CGMB & CGFC & CGFP --> DS
    OS --> DOM
    ENG --> DOM
```

---

## 3. Архитектурный дизайн по модулям (As-Built)

### 3.1. `Domain` (`nonisolated`, Pure `Foundation`)
- `Domain/ValueObjects/ContextGraphMissionMapModels.swift`: `ContextGraphLensMode` (`.architecture`, `.tokens`, `.healthAndLive`), `ContextGraphFilterCriteria`, `ContextGraphLocalFocus`, `ContextGraphLiveActivityState`, `ContextGraphProjectedNode`, `ContextGraphProjectedEdge`, `ContextGraphProjectedScene`.
- `Domain/ValueObjects/ContextGraphProjectionEngine.swift`: чистый детерминированный движок проекции — фильтрация, `Local Focus` (`1–2` хопа), скоуп субагента (`SubagentWorkingContextSnapshot.scopedContextNodeIDs` + `SystemHarnessAgentRoleSpec`), нормализация радиусов для 3 линз, флаг Turn-0 (`treeDepth <= 2` и eligible), расчёт 1-го кольца соседей `highlightedNeighborIDs(for:)` и порог LOD `shouldFadeLabelsByDefault`.

### 3.2. `EngineSandbox`, `EngineRuntime` и `PlatformServices` (`nonisolated`, `0% SwiftUI`)
- `AgentEventBus.subscribeContextQueryPulses()` — эфемерный `AsyncStream` сигналов чтения `query_context` (`0` записей в `events-*.jsonl`), публикуемый из `AgentToolDispatcher` / `RuntimeTurnOrchestrator` / `SubagentOrchestrationService`.
- `WorkspaceSystemService.openInObsidianOrFinder(canonicalFilePath:)` — переиспользуется без дублирования.

### 3.3. `PresentationState` (`@MainActor`, зависит только от `Domain`)
- `OrchestrationActionPort.openContextNodeInObsidian: @MainActor (_ canonicalFilePath: String) -> Void`.
- `OrchestrationStore+ContextGraph.swift`: реактивное состояние (`contextGraphLens`, `contextGraphFilter`, `contextGraphLocalFocus`, `contextGraphLiveActivity`), `projectedContextGraph`, управление линзами/фильтрами/фокусом/импульсами радара и `makeAtMentionCandidate(for:)`.
- `SettingsStore.setContextGraphMode(_:)` и `PromptComposerStore.applyAtMentionCandidate(_:)` используются напрямую через `@Environment`.

### 3.4. `DesignSystem` (`@MainActor`, `0%` бизнес-логики)
- `ThemePalette`: мапперы `color(for kind: ContextEntityKind)` и `tone(for kind: ContextEntityKind)`.
- `DSFloatingMenuBubbleSurface.swift`: переиспользуемая оболочка `DSBubbleTooltipSurface` с центрированным хвостиком Безье и macOS 26 `.glassEffect(...)`.
- `AppSymbols+Features.swift`, `AppStrings+ContextGraph.swift`, `Localizable.xcstrings` (`805` ключей, 100% EN/RU), `AppAccessibilityIDs+Orchestration.swift`.

### 3.5. `FeatureOrchestration/Context` (`@MainActor`, `11` SRP-файлов `< 500` строк)
1. `ContextGraphWidget.swift` — корневой хост: `DSEmptyState`, `ContextGraphCanvasView` на `theme.surfaceContent`, верхний левый оверлей (кликабельный `Untracked (N)` с `.truncationMode(.middle)`, бюджет `Turn-0 / Total`), `ContextGraphHoverTooltipView`, нативный `.popover(attachmentAnchor: .rect(.rect(anchorRect)), arrowEdge: .top)` с `ContextGraphNodePopoverView`, правая нижняя мини-капсула `ContextGraphCanvasMiniBarView` и реакция на `contextGraphViewportResetToken`.
2. `ContextGraphLayoutEngine.swift` — `SIMD2<Double>` Barnes-Hut + Spring + `CollideForce` + `RadialForce` + постоянный `Pin/Unpin`, `0%` CPU после сходимости.
3. `ContextGraphCanvasRenderer.swift` & `ContextGraphCanvasRenderer+Nodes.swift` — чистые матовые узлы с центрированной ambient-тенью вокруг и тонким rim-контуром строго на `ThemePalette`, направленные стрелки рёбер (с dimming рёбер к приглушённым узлам), 3 линзы, кольца Turn-0/валидации/пульсации, маркер Pin, LOD-подписи (`DSTypography.caption`/`captionMedium`, `24`-символьная обрезка, скрытие под активным узлом).
4. `ContextGraphCanvasView.swift` & `ContextGraphScrollWheelMonitor.swift` — `AnimatedContextGraphCanvas` (`Animatable` плавная камера для `+`/`−`/`Fit`/`Fly-to-Node`), `pan`, `pinch-to-zoom`, `drag`, локальный AppKit-монитор тачпада (`2-finger pan`) и `⌘`-scroll / колеса мыши (`zoom`) строго в видимых границах окна графа, дебаунс ховера (`200 мс`) и `NSCursor.pointingHand`.
5. `ContextGraphHoverTooltipView.swift` — `DSBubbleTooltipSurface` с бейджем типа, заголовком, `markdownTokens` и `querySliceTokens`.
6. `ContextGraphNodePopoverView.swift` — `DSPopoverContainer(surface: .nativeGlass)` с `.chromeless` `Pin`/`Close` (1-в-1 как в левом сайдбаре), полным `summaryText`, адаптивным `ScrollView` (`maxBodyScrollHeight = 360pt`), сгруппированными по файлам `Files & Tests` + AST `#L` символами (`.truncationMode(.middle)`), кликабельными связями с `.pointingHandCursor()` и футером `Obsidian` / `Local Focus` / `@Mention`.
7. `ContextGraphCanvasMiniBarView.swift` — плавающая мини-капсула в правом нижнем углу канваса только для управления камерой (`Zoom Out`, `Fit`, `Zoom In`).
8. `ContextGraphFooterControlBarView.swift` — футер в `TabbedCardContainer.bottomBar` для вкладки `.context`: Линза (`DSPopoverOptionRow` с семантическими тонами), Фильтр (с точкой `hasPopoverFiltersActive`), 1-клик тоггл `Issues` (по `projectedContextGraph.hasCriticalErrors`), сегмент глубины `1 2 3 4` + иконка `All` в стиле `.ds(.bare)` и единая кнопка `Reset & Refresh`.
9. `ContextGraphFilterPopoverView.swift` — `DSPopoverContainer(surface: .nativeGlass)`, `DSTextField`, чипы типов и скоуп субагента.

### 3.6. `AppComposition` (`@MainActor` + `@concurrent`)
- `LiveOrchestrationAndInspectorPorts.swift`: проводка `openContextNodeInObsidian` -> `WorkspaceSystemService.openInObsidianOrFinder`.
- `RuntimeEventStreamBinder.swift`: подписка на `AgentEventBus.subscribeContextQueryPulses()` с авто-сбросом активного импульса и дебаунсированный `@concurrent` авто-рескан `.context/` при мутациях (`con-old AC-9`).

---

## 4. Сводная матрица Acceptance Criteria (`AC-1` .. `AC-10`)

| ID | Критерий приёмки | Статус | Верификация |
| :--- | :--- | :---: | :--- |
| **AC-1** | **Интерактивный канвас (`SIMD2` Barnes-Hut + Spring + Collide + Radial + Pin) и `0%` CPU в покое** | ✅ | `ContextGraphLayoutEngine`, `ContextGraphCanvasView`, `FeaturesTests` |
| **AC-2** | **Умный `Hover Tooltip` (`DSBubbleTooltipSurface` с хвостиком Безье, токенами и `pointingHand`)** | ✅ | Ручная проверка + `FeaturesTests` |
| **AC-3** | **Нативный `.popover` «Паспорт узла» (полный `summary`, сгруппированные по файлам AST `#L`, кликабельные связи, `.chromeless` `Pin`/`Close`)** | ✅ | Ручная проверка + `FeaturesTests` |
| **AC-4** | **Действия из поповера (`Open in Obsidian`, `Local Focus` + `Exit Focus`, `@Mention`, `Fly-to-Node`)** | ✅ | `OrchestrationStoreContextGraphTests`, `ContextGraphMissionMapIntegrationTests` |
| **AC-5** | **Правый нижний контроллер (линзы через `DSPopoverOptionRow`, фильтры с `DSToggle`, `.chromeless` камера/refresh, `ContextGraphMode`)** | ✅ | Ручная проверка + `FeaturesTests` |
| **AC-6** | **3 линзы (`Architecture` / `Tokens` + Turn-0 / `Health & Live`)** | ✅ | `ContextGraphProjectionEngineTests` |
| **AC-7** | **Живой радар `query_context` (`0` записей в JSONL) + тепловой след** | ✅ | `ContextGraphMissionMapIntegrationTests` |
| **AC-8** | **Скоуп субагентов (`[MA]` / `[SA-*]`)** | ✅ | `ContextGraphProjectionEngineTests`, `OrchestrationStoreContextGraphTests` |
| **AC-9** | **Реактивный дебаунсированный `@concurrent` авто-рескан (`con-old AC-9`)** | ✅ | `ContextGraphMissionMapIntegrationTests` |
| **AC-10** | **`DSEmptyState`, `DesignSystem`, EN/RU паритет, `.context/` и `make verify`** | ✅ | `03-context-check.py --strict` (`0/0`) + `make verify` (`365/365` PASS) |
