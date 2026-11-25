# SDD Спецификация: Интерактивная карта-пульт «Pipeline» (`FeatureOrchestration` + `PresentationState` + `DesignSystem` + `Domain`)

> **Документ:** Feature & Architecture Specification (SDD)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26+, Swift 6.2+)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md)
> **Статус:** `Draft — на ревью спецификации и архитектуры (до составления плана реализации)`
> **Дата:** `2026-11-20`

---

## 1. Резюме и цели (Executive Summary)

Вкладка **Pipeline** (`FeatureOrchestration/Pipeline`) преобразуется в **единый оперативный пульт управления и живую карту выполнения (Mission Control)**, на которой пользователь в реальном времени наблюдает за работой главного оркестратора `[MA]`, всей команды субагентов, активного харнесса (`Skills`, `Rules`, `Hooks`, `MCP`) и когнитивных моделей (`[THK]`, `[DEC]`, `[EXC]`).

Экран строится как **фиксированная трёхуровневая панель**:
1. **Верхний уровень (закреплён во всю ширину):** карточка главного оркестратора **`[MA] Orchestrator`** с живым индикатором активности, счётчиком работающих субагентов, быстрым переключателем режима (`Loop` / `Graph`), контекстной кнопкой каскадной остановки и 4 интерактивными сводными чипами харнесса с поповерами.
2. **Центральный уровень (независимо прокручиваемый):** адаптивная **3-колоночная сетка-таблица субагентов** (масштабируемая от текущих 4 до ~40 агентов) с минималистичными ячейками, поддержкой закрепления (`Pin`), переупорядочивания (`Drag & Drop`), быстрых ховер-действий и компактного поповера-инспектора по клику.
3. **Нижний уровень (закреплён в один ряд):** три когнитивных модуля **`[THK]`**, **`[DEC]`**, **`[EXC]`**, динамически подсвечиваемые при работе `[MA]` или любого субагента, с умным поповером выбора моделей, управлением приоритетом фолбэков, строгой изоляцией `[DEC]` и честным режимом `Models (0)`.

### Разделение ответственности и архитектурные принципы SDD
1. **Чёткая граница `Pipeline` vs `Harness` vs `Chat`:** `Pipeline` — это общий оперативный пульт и карта живого процесса. Персонализация отдельных субагентов (индивидуальные модели, включение/отключение элементов харнесса по ролям) остаётся за вкладкой `Harness`; единая групповая лента диалога остаётся в `FeatureChat` без переключения чатов на субагентов.
2. **Жёсткая изоляция слоёв (DAG):** `FeatureOrchestration` и `DesignSystem` **не импортируют** `Engine*`, `PlatformServices` или соседние `Feature*`. Все мутации (сохранение раскладки `Pin`/`Drag & Drop`, перестановка фолбэков, каскадный `Stop`, сброс памяти субагента) проходят строго через `Sendable` struct-witness порт `OrchestrationActionPort` с фоновым `@concurrent` исполнением в `AppComposition`.
3. **Честная конкурентность Swift 6.2 (`SE-0461`):** чистые алгоритмы раскладки сетки, сортировки моделей и вычисления состояния слотов живут в `nonisolated` таргете `Domain`; реактивное состояние и UI — в `@MainActor` таргетах `PresentationState`, `DesignSystem`, `FeatureOrchestration`; файловый I/O `manifest.json` и вызовы `AgentKernel` — в `@concurrent` хелперах `AppComposition`.
4. **UI как конструктор LEGO (`DesignSystem` + `Zero-Hardcode`):** 100% цветов (`ThemePalette`), метрик (`DSSpacing`, `DSRadius`, `DSStroke`, `DSTypography`), иконок (`AppSymbols`), примитивов (`DSInfoTile`, `DSChip`, `DSBadge`, `DSButton`, `DSPopoverContainer`) и EN/RU-строк (`AppStrings+Orchestration.swift`, `Localizable.xcstrings`) берутся строго из `DesignSystem`.
5. **Когезивная модульность (No God Files):** каждый `.swift`-файл строго **`< 500` строк**, содержит 4-строчный заголовок `ABOUTME/ROLE/BOUNDARIES/CONTEXT` на русском языке и `0` `public`-объявлений за пределами `AppComposition`.

---

## 2. Целевая декомпозиция по слоям (`AgenticFactoryKit`)

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        RESB["RuntimeEventStreamBinder\n(Live Activity: [MA], [THK]/[DEC]/[EXC], Hooks/MCP, Subagents)"]
        LOP["LiveOrchestrationAndInspectorPorts\n(Persist Grid Pin/DnD, Slot Chains, Cascade Stop, @concurrent I/O)"]
    end

    subgraph FOrch["FeatureOrchestration/Pipeline (@MainActor)"]
        PSW["PipelineStageWidget\n(Fixed 3-Tier Host: Top [MA] + Scrollable Center + Bottom Models)"]
        PMOC["PipelineMainOrchestratorCardView\n([MA] Full-Width, Loop/Graph, Cascade Stop, 4 Harness Chips + Popovers)"]
        PSGV["PipelineSubagentsGridView\n(3-Col LazyVGrid up to ~40, Pin, Drag&Drop, Hover Stop/Sleep)"]
        PSIP["PipelineSubagentInspectorPopoverView\n(Brief, Files, Role Permissions, Scoped Context, Warm Memory, Controls)"]
        PCMR["PipelineCognitiveModelsRowView\n(3-in-Row [THK]/[DEC]/[EXC], Live Glow, Smart Popover, Fallback Order)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        OS["OrchestrationStore + OrchestrationStore+Pipeline\n(LiveActivity, Ordered Subagents, Slot Summaries, Harness Projections)"]
        SS["SettingsStore\n(Models Catalog, EngineeringMode Loop/Graph)"]
        DS["DesignSystem\n(DSInfoTile, DSChip, DSBadge, DSActivityRing, DSPopoverContainer, DSScrollEdgeFade)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(PipelineSubagentGridOrderEngine, PipelineLiveActivityState,\nPipelineSlotResolutionSummary, LLMModelCatalogConfiguration, SessionTileListSnapshot)"]
        ENG["EngineRuntime & EngineSandbox\n(AgentEventBus Live Events, Cascade Stop, SessionWorkspaceSnapshot JSON)"]
    end

    RESB --> OS
    LOP --> OS
    LOP --> ENG

    PSW --> PMOC & PSGV & PCMR
    PSGV --> PSIP
    PMOC & PSGV & PSIP & PCMR --> OS
    PMOC & PCMR --> SS
    PMOC & PSGV & PSIP & PCMR --> DS
    OS --> DOM
    ENG --> DOM
```

---

## 3. Архитектурный дизайн по модулям

### 3.1. `Domain` (`nonisolated`, Pure `Foundation`)

Максимально переиспользуются уже существующие доменные сущности (`SessionTileListSnapshot`, `SessionWorkspaceSnapshot`, `LLMModelCatalogConfiguration`, `SystemHarnessAgentRoleSpec`, `SubagentWorkingContextSnapshot`, `AgentEngineeringMode`) без дублирования моделей:

1. **Чистый движок раскладки и `Pin` / `Drag & Drop` (`PipelineSubagentGridOrderEngine`):**
   - Выделяется чистая `nonisolated` структура в `Domain/ValueObjects/PipelineMissionControlModels.swift`.
   - Принимает список доступных субагентов `[AgentActorTag]` и сохранённый `SessionTileListSnapshot` (`orderedIDs`, `pinnedIDs`).
   - Детерминированно строит упорядоченный список: сначала все закреплённые (`Pinned`) в их пользовательском порядке, затем незакреплённые (`Unpinned`) в их пользовательском порядке, а новые/ранее не встречавшиеся субагенты добавляются в конец `Unpinned` в порядке декларации `SystemHarness`.
   - Предоставляет чистые операции:
     - `togglePin(_ actorTag:, in snapshot:, catalog:) -> SessionTileListSnapshot`
     - `reorder(_ sourceTag:, before targetTag:, in snapshot:, catalog:) -> SessionTileListSnapshot` — перемещает элемент строго внутри его группы (`Pinned` или `Unpinned`), гарантируя инвариант «закреплённые всегда в начале сетки».
   - Полная детерминированность позволяет мгновенно тестировать граничные случаи (`0`, `4`, `40` агентов, добавление новых ролей, открепление) в `DomainTests`.
2. **Модель живой активности пульта (`PipelineLiveActivityState`):**
   - Типизированная `Sendable, Equatable` структура:
     - `isMainAgentWorking: Bool`
     - `activeCognitiveModules: Set<AgentModelModuleKind>` — какие из модулей (`[THK]`, `[DEC]`, `[EXC]`) выполняют запрос в текущий момент (будь то от `[MA]` или от работающего субагента).
     - `activeHarnessCategories: Set<PipelineHarnessActivityCategory>` (`.skills`, `.rules`, `.hooks`, `.mcp`) + опциональные `activeHookLabel: String?`, `activeMCPServerID: String?`.
3. **Чистая проекция состояния когнитивного слота (`PipelineSlotResolutionSummary`):**
   - Вычисляется на базе `LLMModelCatalogConfiguration` (переиспользуя `defaultAutomaticModelIDs(for:)` и `sortedModelsForModulePopover(for:module:)`):
     - `resolvedModelIDs: [UUID]` — актуальная цепочка (или `[]` при честном отключении всех моделей).
     - `isSessionOverride: Bool` — отличается ли цепочка от глобального профиля каталога.
     - `showsDefaultFallbackBadge: Bool` — `true` только для `[THK]` / `[EXC]` при отсутствии профильных моделей; для `[DEC]` всегда `false` (строгая изоляция System One Decisions API).
     - `degradationHint: PipelineSlotDegradationKind?` — семантический маркер поведения при `Models (0)` с учётом `AgentEngineeringMode` (например, `.decisionSkipped`, `.executionHandledByThinking`, `.thinkingDisconnected`).

---

### 3.2. `EngineRuntime` и `EngineSandbox` (`nonisolated`, `0% SwiftUI`)

1. **Поток живых событий активности в `AgentEventBus`:**
   - При переключении активного когнитивного узла (`[THK]` / `[DEC]` / `[EXC]`), старте/завершении хода `[MA]`, запуске хука (`Hooks`) или вызове инструмента `MCP` рантайм публикует легковесные события в `AgentEventBus` (обратно совместимые `Codable` при сериализации или эфемерные runtime-сигналы).
   - При завершении или отмене хода активные флаги гарантированно сбрасываются, исключая «залипшие» спиннеры на карте Pipeline.
2. **Каскадная и точечная остановка:**
   - `AgentKernel` поддерживает два явных сценария:
     - Точечный `stopAgent(SA-N)` — отменяет `Task` только выбранного субагента и возвращает `[Subagent stopped by user]` в `[MA]` без срыва родительского хода.
     - Каскадный `stopAgent(MA)` — синхронно отменяет `[MA]` и все дочерние `.working`-задачи субагентов.
   - `putSubagentToSleep(SA-N)` очищает окно памяти и KV-ветку субагента и переводит его в `.sleeping`.
3. **Сессионная персистентность в `manifest.json`:**
   - Используются уже существующие поля `SessionWorkspaceSnapshot`: `agentListSnapshot` (для `Pin` и `Drag & Drop` порядка субагентов) и `moduleChainsByAgent` (для цепочек моделей с сохранением порядка фолбэков и явного пустого массива `[]` для честного `Models (0)`).

---

### 3.3. `PresentationState` (`@MainActor`, зависит только от `Domain`)

1. **Расширение `OrchestrationSnapshot`:**
   - `subagentGridSnapshot: SessionTileListSnapshot?` — сохранённые `Pin` и порядок сетки субагентов для активной сессии.
   - `sessionOverriddenSlots: Set<AgentModelModuleKind>` — какие слоты переопределены локально в `manifest.json` текущей сессии.
   - `roleSpecsByTag: [AgentActorTag: SystemHarnessAgentRoleSpec]` — декларативные права ролей из `SystemHarness` (разрешённые инструменты, `filesystemWriteAllowed`, `mcpAccessPolicy`, лимит глубины контекста) для честного отображения в инспекторе субагента.
2. **Расширение `OrchestrationActionPort` (`Struct Witness`):**
   - `setSlotModelChain: @MainActor (_ sessionID: UUID?, _ actorTag: AgentActorTag, _ slot: AgentModelModuleKind, _ modelIDs: [UUID]) async throws -> Void` — единый метод для включения/отключения, перестановки приоритета фолбэков и явного `[]`.
   - `resetSlotToGlobalDefault: @MainActor (_ sessionID: UUID?, _ actorTag: AgentActorTag, _ slot: AgentModelModuleKind) async throws -> Void` — снимает сессионное переопределение слота.
   - `saveSubagentGridSnapshot: @MainActor (_ sessionID: UUID?, _ snapshot: SessionTileListSnapshot) async throws -> Void` — сохраняет `Pin` и порядок сетки субагентов.
   - `stopMainAgentCascade: @MainActor (_ sessionID: UUID?) async throws -> Void` — каскадная остановка `[MA]` и всех работающих субагентов.
3. **Расширение `OrchestrationStore` (в отдельном файле `OrchestrationStore+Pipeline.swift` для соблюдения потолка `< 500` строк):**
   - Реактивное поле `liveActivity: PipelineLiveActivityState` и методы его обновления из `RuntimeEventStreamBinder`.
   - Вычисляемые проекции:
     - `orderedSubagentEntries: [PipelineSubagentGridEntry]` (через `PipelineSubagentGridOrderEngine`, объединяет `actorTag`, `isPinned`, `lifecycleState`, `roleSpec`, `workingContext`).
     - `activeWorkingSubagentCount: Int` — живой счётчик для `DSActivityRing` карточки `[MA]`.
     - `harnessSummary(for category: PipelineHarnessActivityCategory)` — отфильтрованный список реально активных элементов (`!disabledHarnessIDs.contains(...)`) с `HarnessScope` (`.local` / `.global`) и исходным путём.
     - `slotSummary(for slot: AgentModelModuleKind, catalog: [LLMModelDescriptor], engineeringMode: AgentEngineeringMode) -> PipelineSlotResolutionSummary`.
   - Операции UI: `toggleSubagentPin(_:)`, `moveSubagent(_:before:)`, `moveModelInSlot(slot:fromIndex:toIndex:)`, `toggleModelInSlot(slot:modelID:)`, `resetSlotOverride(slot:)`, `requestCascadeStop()`.
4. **Единый источник правды для `engineeringMode`:**
   - Переключение `Loop` ↔ `Graph` в карточке `[MA]` вызывает существующий `SettingsStore` (`@Environment(SettingsStore.self)`), не создавая дублирующего стейта в `OrchestrationStore`.

---

### 3.4. `DesignSystem` (`@MainActor`, 0% бизнес-логики)

Все элементы строятся строго поверх `ThemePalette`, `DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSTypography`, `DSAnimation`, `AppSymbols`, `AppStrings`, `AppAccessibilityIDs`:

1. **Переиспользование существующих примитивов (`DRY`):**
   - `DSSurfaceCard`, `DSInfoTile`, `DSChip`, `DSBadge`, `DSButton`, `DSIconButton`, `DSSegmentedControl`, `DSDivider`, `DSPopoverContainer`, `DSPopoverOptionRow`, `DSScrollEdgeFadeModifier`.
2. **Точечные универсальные дополнения примитивов:**
   - **`DSActivityRing`** — выделение вращающегося индикатора активности (уже используемого внутри `DSInfoTile`) в самостоятельный переиспользуемый примитив с опциональным `count: Int?` для единообразного отображения живой работы на карточке `[MA]`, ячейках субагентов и карточках модулей `[THK]`/`[DEC]`/`[EXC]`.
   - **Компактный режим и Zero-Jump ховер-слот:** для ячеек 3-колоночной сетки обеспечивается фиксированная геометрия ховер-кнопки действия (`Stop` / `Sleep`), чтобы при наведении курсора верстка сетки не смещалась ни на пиксель.
3. **Локализация и Accessibility:**
   - Все новые строки (режим `Loop`/`Graph`, каскадная остановка, 4 категории харнесса, пустые/деградированные состояния слотов, бейдж сессионного переопределения, сброс к глобальным, права ролей, объём тёплой памяти, подсказки `Pin`/`Drag`) добавляются в `AppStrings+Orchestration.swift` и `Localizable.xcstrings` со 100% паритетом `en`/`ru`.
   - Новые стабильные `AppAccessibilityIDs.Orchestration.*` для всех интерактивных контролов 3-уровневого пульта.

---

### 3.5. `FeatureOrchestration/Pipeline` (`@MainActor`, каждый файл `< 500` строк)

Монолитный `PipelineStageWidget.swift` заменяется на `5` когезивных SRP-файлов:

1. **`PipelineStageWidget.swift`** — корневой хост фиксированной 3-уровневой композиции (`AC-1`):
   - `VStack(spacing: 0)` на всю доступную высоту:
     - **Верх (фиксированный):** `PipelineMainOrchestratorCardView()`
     - `DSDivider()`
     - **Центр (гибкий, `maxHeight: .infinity`):** независимо прокручиваемый `PipelineSubagentsGridView()` с мягким затуханием краёв (`DSScrollEdgeFadeModifier`)
     - `DSDivider()`
     - **Низ (фиксированный):** `PipelineCognitiveModelsRowView()`
2. **`PipelineMainOrchestratorCardView.swift`** — верхний блок `[MA] Orchestrator` во всю ширину (`AC-2`, `AC-3`):
   - **Верхняя строка:** бейдж `[MA]`, заголовок `Orchestrator`, живой `DSActivityRing(isActive:, count: activeWorkingSubagentCount)`, компактный переключатель режима `Loop / Graph` (`DSSegmentedControl`) и контекстная кнопка каскадного `Stop` (отображается только при активности `[MA]` или наличии `.working` субагентов).
   - **Нижняя строка:** 4 интерактивных сводных чипа `Skills (N)`, `Rules (N)`, `Hooks (N)`, `MCP (N)` (`DSChip`). При активном срабатывании хука или MCP-вызова соответствующий чип подсвечивается акцентным тоном и индикатором активности. Клик по чипу открывает `DSPopoverContainer` со списком активных элементов этой категории, ведущим бейджем `Local` / `Global` и путём к источнику.
3. **`PipelineSubagentsGridView.swift`** — центральная 3-колоночная сетка субагентов (`AC-1`, `AC-4`, `AC-5`, `AC-6`):
   - `ScrollView` + `LazyVGrid(columns: 3 × .flexible(), spacing: DSSpacing.sm)` — стабильно масштабируется от 4 до ~40 субагентов.
   - Каждая компактная ячейка отображает: кнопку закрепления `Pin` (и визуальную хватку перетаскивания), кодовый бейдж `[SA-N]`, название роли, статус жизненного цикла (`sleeping`, `working`, `standby`, `stopped`), `DSActivityRing` при `.working` и Zero-Jump ховер-кнопку (`Stop` только в `.working`, `Sleep` только в `.standby`/`.stopped`).
   - Нативный `Drag & Drop` (`.draggable` / `.dropDestination`) с чёткой визуальной подсветкой цели вставки; перетаскивание переупорядочивает ячейки строго внутри `Pinned` или `Unpinned` и сохраняет порядок через `orchestrationStore.moveSubagent(_:before:)`.
   - Клик по ячейке открывает `PipelineSubagentInspectorPopoverView` с привязкой к этой ячейке.
4. **`PipelineSubagentInspectorPopoverView.swift`** — компактный поповер-инспектор субагента (`AC-6`):
   - Внутри `DSPopoverContainer`: шапка (`[SA-N]`, роль, статус), текущий бриф (`activeBrief`), список затронутых файлов (`Read` / `Modified`), блок декларативных прав роли из `SystemHarnessAgentRoleSpec` (разрешённые инструменты, `Read-Only` vs запись в ФС, политика MCP), привязанные узлы `.context/`, сводка «тёплой» памяти / KV-кэша (токены окна) и контекстные кнопки управления (`Stop` только при `.working`; `Sleep (Reset Memory)` только при `.standby`/`.stopped`).
5. **`PipelineCognitiveModelsRowView.swift`** — нижний ряд из 3 когнитивных модулей (`AC-7`, `AC-8`, `AC-9`):
   - Горизонтальный ряд из 3 равноширинных карточек: `[THK]`, `[DEC]`, `[EXC]`.
   - Каждая карточка показывает: код модуля, название, живую подсветку и `DSActivityRing` при попадании слота в `liveActivity.activeCognitiveModules`, основную модель (или `Not Connected`), число фолбэков, индикатор сессионного переопределения (`Session`) и лаконичную подсказку деградации при `Models (0)` (например, пропуск `[DEC]` или слияние `[EXC]` в `[THK]`).
   - Клик по карточке открывает `DSPopoverContainer` слота:
     - Список моделей, отсортированный через `LLMModelCatalogConfiguration.sortedModelsForModulePopover`: сначала активные в порядке цепочки (с контролами изменения приоритета вверх/вниз), затем профильные для слота, затем остальные.
     - Для `[DEC]` фильтруются/изолируются генеративные модели, `Default` никогда не подставляется; для `[THK]`/`[EXC]` бейдж `Default` виден только при отсутствии профильных моделей.
     - Снятие галочек со всех моделей честно сохраняет пустой массив `[]` (`Models (0)`).
     - В футере поповера: кнопка сброса сессионного переопределения (если слот переопределён) и кнопка перехода в `Settings -> Models`.

---

### 3.6. `AppComposition` (`@MainActor` + `@concurrent`)

1. **`LiveOrchestrationAndInspectorPorts.swift` + `LivePorts+BackgroundExecution.swift`:**
   - При загрузке сессии (`loadOrchestration`) из `AgentSessionManifest.workspaceSnapshot` гидратируются `subagentGridSnapshot`, `moduleChainsByAgent`, `sessionOverriddenSlots`, а из `SystemHarnessProviding.declaredSquadSpecs` — `roleSpecsByTag`.
   - Новые обработчики `saveSubagentGridSnapshot`, `setSlotModelChain`, `resetSlotToGlobalDefault` обновляют `manifest.json` строго внутри `@concurrent` хелперов без блокировки `@MainActor`.
   - `stopMainAgentCascade` делегирует каскадную остановку в `services.agentKernel`.
2. **`RuntimeEventStreamBinder.swift`:**
   - Расширяется `applyEventSideEffectsToActiveStores(_:)` для трансляции в `workbench.orchestration` живых событий: старт/завершение работы `[MA]`, переключение активного когнитивного модуля (`[THK]` / `[DEC]` / `[EXC]`), срабатывание хуков (`Hooks`) и вызовов `MCP`, а также обновление `SubagentWorkingContextSnapshot`.

---

## 4. Ключевые пользовательские сценарии (Use Cases)

- **UC-1 (Живой мониторинг прогона):** Во время выполнения задачи на пульте одновременно видно работу `[MA]`, количество и состав активных субагентов в сетке, срабатывающие чипы `Hooks`/`MCP` и динамически подсвечиваемый модуль `[THK]` / `[DEC]` / `[EXC]` в нижнем ряду.
- **UC-2 (Инспекция активного харнесса):** Клик по чипу `Skills (N)` / `Rules (N)` / `Hooks (N)` / `MCP (N)` на `[MA]` открывает поповер со списком подключённых к прогону элементов, их областью (`Local`/`Global`) и источником.
- **UC-3 (Организация сетки до ~40 агентов):** Пользователь закрепляет нужных субагентов (`Pin`) в начало сетки и перетаскиванием (`Drag & Drop`) расставляет их в удобном порядке; раскладка сохраняется в текущей сессии и не ломает другие чаты.
- **UC-4 (Быстрое управление и инспекция субагента):** По ховеру на ячейке доступна контекстная кнопка `Stop` (в `.working`) или `Sleep` (в `.standby`/`.stopped`); по клику открывается поповер с брифом, файлами, правами роли, контекстом и тёплой памятью.
- **UC-5 (Управление режимом и каскадная остановка):** В шапке `[MA]` переключается `Loop / Graph`, а при активности доступна кнопка каскадного `Stop`, останавливающая оркестратор и всех работающих субагентов.
- **UC-6 (Управление моделями и фолбэками):** В поповере любого нижнего модуля пользователь включает/отключает модели, меняет приоритет фолбэков, видит честный `Models (0)` или сбрасывает сессионное переопределение к глобальному профилю.

---

## 5. Сводная матрица Acceptance Criteria (`AC-1` .. `AC-10`)

| ID | Критерий приёмки | Участвующие модули | Способ верификации |
| :--- | :--- | :--- | :--- |
| **AC-1** | **Фиксированный 3-уровневый каркас до ~40 субагентов:** `[MA]` закреплён сверху во всю ширину, 3 модуля моделей закреплены в один ряд снизу, центральная 3-колоночная сетка субагентов скроллится независимо. | `DesignSystem`, `FeatureOrchestration` | Preview / визуальная проверка на 4 и 40 субагентах в Light/Dark темах |
| **AC-2** | **Карточка `[MA]` — режим `Loop / Graph` и каскадный `Stop`:** живой `DSActivityRing` со счётчиком активных субагентов, переключатель `Loop / Graph`, контекстный каскадный `Stop` только при активности. | `PresentationState`, `FeatureOrchestration`, `AppComposition` | Unit-тесты `OrchestrationStore` + сквозная проверка остановки |
| **AC-3** | **4 живых чипа харнесса на `[MA]` с поповерами:** `Skills (N)`, `Rules (N)`, `Hooks (N)`, `MCP (N)` с реальными счётчиками, подсветкой при срабатывании хука/MCP и поповерами со списком и бейджами `Local`/`Global`. | `Domain`, `PresentationState`, `FeatureOrchestration`, `AppComposition` | Unit-тесты проекций харнесса + проверка поповеров |
| **AC-4** | **Компактные ячейки субагентов в 3 колонках:** пин/хватка, бейдж `[SA-N]`, название роли, статус жизненного цикла и живой спиннер при `.working`. | `DesignSystem`, `FeatureOrchestration` | Preview + `FeaturesTests` |
| **AC-5** | **`Pin` и `Drag & Drop` в сетке субагентов:** закреплённые всегда в начале сетки, перетаскивание меняет порядок внутри `Pinned` и `Unpinned`, раскладка сохраняется на сессию. | `Domain`, `PresentationState`, `FeatureOrchestration`, `AppComposition` | Unit-тесты `PipelineSubagentGridOrderEngine` (0, 4, 40 агентов) + персистентность |
| **AC-6** | **Поповер-инспектор и контекстные `Stop` / `Sleep`:** ховер-кнопка на ячейке (Zero-Jump) и поповер по клику (бриф, файлы, декларативные права роли, скоуп `.context/`, тёплая память); `Stop` только в `.working`, `Sleep` только в `.standby`/`.stopped`. | `Domain`, `PresentationState`, `FeatureOrchestration` | Unit-тесты доступности действий по статусам + проверка поповера |
| **AC-7** | **Нижний ряд `[THK]` / `[DEC]` / `[EXC]` и живая подсветка:** всегда 3 модуля в ряд, динамический спиннер на активном модуле при работе `[MA]` или субагента, ясная индикация деградации при `Models (0)`. | `Domain`, `PresentationState`, `FeatureOrchestration`, `AppComposition` | Unit-тесты `PipelineSlotResolutionSummary` + проверка live-событий |
| **AC-8** | **Умный поповер моделей, фолбэки и изоляция `[DEC]`:** сортировка (активные → профильные → остальные), изменение порядка фолбэков, изоляция `[DEC]` без подстановки `Default`, честный `Models (0)` без скрытого фолбэка. | `Domain`, `PresentationState`, `FeatureOrchestration` | Unit-тесты `DomainTests` / `PresentationStateTests` |
| **AC-9** | **Изоляция и персистентность по сессиям (`manifest.json`):** сохранение цепочек моделей, порядка и `Pin` субагентов на сессию, индикатор и сброс локального переопределения слота. | `Domain`, `EngineSandbox`, `PresentationState`, `AppComposition` | Тесты сохранения/восстановления `SessionWorkspaceSnapshot` |
| **AC-10** | **Стандарты архитектуры, `DesignSystem` и верификация:** `100%` токены/символы/локализация `EN/RU`, `< 500` строк на файл, `0` нарушений DAG/видимости, зелёный `make verify` и синхронизация `.context/` (`01 -> 02 -> 03`). | Все затронутые таргеты + `.context/` | `make verify` + `python3 scripts/03-context-check.py --strict` (`errors=0 \| warnings=0`) |

---

## 6. Архитектурные ограничения и риски (Guardrails)

- **Запрет редактирования legacy:** директории `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и `con-old/` остаются строго `read-only`.
- **Обратная совместимость сессий:** все чтения `SessionWorkspaceSnapshot` (`agentListSnapshot`, `moduleChainsByAgent`) используют безопасные дефолты, чтобы ранее созданные сессии открывались без потерь.
- **Производительность сетки до ~40 субагентов:** используется `LazyVGrid` и легковесные `Equatable` ячейки без пересчёта тяжёлых коллекций при каждом тике живого стриминга; обновление `liveActivity` затрагивает только изменившиеся слоты/агенты.
- **Отсутствие «залипших» индикаторов:** при завершении хода, ошибке, отмене (`Stop`) или переключении сессии `liveActivity` детерминированно сбрасывается в `.idle`.
- **Синхронизация графа контекста:** после реализации выполняется обязательный конвейер `01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict` с обновлением `mod-feature-orchestration.md`, `mod-presentation-state.md`, `mod-design-system.md`, `mod-domain-*.md` и созданием/обновлением профильного контракта Pipeline.
