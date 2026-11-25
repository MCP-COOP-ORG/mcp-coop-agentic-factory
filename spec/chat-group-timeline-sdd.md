# SDD Спецификация: Групповая интерактивная лента чата агентов (`FeatureChat` + `DesignSystem` + `Domain`)

> **Документ:** Feature & Architecture Specification (SDD)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26+, Swift 6.2+)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md)
> **Статус:** `Draft — на ревью спецификации и архитектуры (до составления плана реализации)`
> **Дата:** `2026-11-20`

---

## 1. Резюме и цели (Executive Summary)

Центральная вкладка **Чат** (`FeatureChat/Timeline`) преобразуется в **единую групповую интерактивную ленту** взаимодействия пользователя со всеми агентами фабрики (`[MA]`, `[SA-1..3]` и др.), одновременно восстанавливая все утерянные UX-возможности предыдущей версии и внедряя новые паттерны поверх модульной архитектуры `AgenticFactoryKit`.

### Ключевые архитектурные принципы соблюдения SDD
1. **Жёсткая изоляция слоёв (DAG):** `FeatureChat` и `DesignSystem` **не импортируют** `Engine*`, `PlatformServices`, `SourceControlStore` или `FeatureSourceControl`. Все побочные эффекты (откат файлов, показ в Finder, открытие Live Browser, запись телеметрии) проходят строго через `Sendable` struct-witness порты (`ChatSessionActionPort`) с фоновым `@concurrent` исполнением в `AppComposition`.
2. **Честная конкурентность Swift 6.2 (`SE-0461`):** доменные сущности, модели телеметрии и алгоритм динамического схлопывания якорной навигации живут в `nonisolated` таргете `Domain`; реактивные сторы и UI — в `@MainActor` таргетах `PresentationState`, `DesignSystem`, `FeatureChat`.
3. **UI как конструктор LEGO (`DesignSystem` + `90% SwiftUI / 10% AppKit`):** левая навигационная полоса встраивается через нативный слот `leadingGutter` в `TabbedCardContainer` (без отрицательных отступов и хаков геометрии); поповер отката переиспользует обобщённый `DSDestructiveConfirmIconButton` (`DRY`); все цвета, шрифты, отступы, иконки и строки (`EN/RU`) берутся строго из `DesignSystem`.
4. **Когезивная модульность (No God Files):** каждый `.swift`-файл остаётся строго **`< 500` строк**, содержит 4-строчный заголовок `ABOUTME/ROLE/BOUNDARIES/CONTEXT` на русском языке и нулевую утечку `public`-объявлений за пределы `AppComposition`.

---

## 2. Целевая декомпозиция по слоям (`AgenticFactoryKit`)

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        WRV["WorkbenchRootView\n(leadingGutter -> ChatPromptAnchorRailView)"]
        LCP["LiveChatSessionPort\n(Undo + Composer Restore, Finder, Live Browser, Unified Replay)"]
    end

    subgraph FChat["FeatureChat/Timeline (@MainActor)"]
        CTW["ChatTimelineWidget\n(Scroll Fade, Clearance, Active Tracking, Overlay Host)"]
        CUV["ChatUserTurnBubbleView\n(50%<->80%, 4-line Fade, @-Highlight, Hover Bar, Undo Popover)"]
        CAV["ChatAgentTurnBubbleView\n(100% Width/Height, Agent Badge, Markdown, Code, Left Footer)"]
        COV["ChatOperationsStripView\n(Live Pills, Auto-Collapse Summary, Diff +N/-M, Context Menu)"]
        CIO["ChatInteractiveOverlayView\n(Bottom Floating Card + Minimize Strip: /grill-me, /learn, /plan)"]
        CAR["ChatPromptAnchorRailView\n(Left Border Dot/Bar Rail via Sliding Window)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        CSS["ChatSessionStore\n(Messages, Live Steps, Active Anchor, Overlay State, Undo)"]
        PCS["PromptComposerStore\n(Draft Restore on Undo)"]
        DS["DesignSystem\n(TabbedCardContainer.leadingGutter, DSDestructiveConfirmIconButton<Extra>, DSAgentBadge, ScrollEdgeFade)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(ConversationMessage+actorTag, Step Telemetry, InteractiveOutcome, ChatAnchorRailFoldEngine)"]
        ENG["EngineSandbox & EngineRuntime\n(Unified Multi-Agent JSONL Events & Step Telemetry)"]
    end

    WRV --> DS
    WRV --> CTW
    WRV --> CAR
    LCP --> CSS
    LCP --> PCS
    LCP --> ENG

    CTW --> CUV & CAV & COV & CIO
    CTW & CAR --> CSS
    CUV & CAV & COV & CIO & CAR --> DS
    CSS --> DOM
    DS --> DOM
    ENG --> DOM
```

---

## 3. Архитектурный дизайн по модулям

### 3.1. `Domain` (`nonisolated`, Pure `Foundation`)

1. **Групповая идентификация агента в `ConversationMessage`:**
   - Добавляются поля с обратной совместимостью `Codable`:
     - `actorTag: AgentActorTag` (по умолчанию `.mainAgent` при декодировании старых журналов).
     - `actorRoleTitle: String?` — отображаемая роль агента (например, `Architect`, `Reviewer`, `Orchestrator`).
     - `interactiveOutcome: ConversationInteractiveOutcome?` — компактный зафиксированный итог завершённого интерактива для показа в ленте без раздувания LLM-контекста.
2. **Компактные итоги интерактивных сценариев (`ConversationInteractiveOutcome`):**
   - Типизированный `Sendable, Equatable, Codable` enum:
     - `.grillSummary(rows: [ConversationGrillAnswerRow])` — мини-таблица «Вопрос → Выбранный ответ» (`question: String`, `selectedAnswer: String`).
     - `.learnDecision(kind: HarnessArtifactKind, slug: String, accepted: Bool)` — строка «Сохранено / Отклонено».
     - `.planConfirmed` — маркер «План подтверждён → переход к выполнению».
3. **Телеметрия операций в `ConversationAgentStepItem` (`AC-6`):**
   - Расширение `ConversationAgentStepItem` (с обратной совместимостью `Codable`):
     - `actorTag: AgentActorTag` (по умолчанию `.mainAgent`) — какой именно агент выполнил операцию/инструмент/хук.
     - `startedAt: Date?` и `completedAt: Date?` — точные временные метки выполнения в дополнение к `durationMilliseconds`, `status`, `diffStat`, `targetLabel`, `filePath`.
   - Эти поля сериализуются прямо внутри `AgentSessionEvent` в сессионном JSONL-журнале (`SessionEventStoring.upsertEvent(_:)`), формируя единый источник правды с привязкой к `sessionID`, `turnID` и `actorTag` без создания отдельных sidecar-файлов.
4. **Безопасный дефолт отката (`ConversationUndoConfirmationState`, `AC-4`):**
   - Поле `revertFileChanges` **всегда инициализируется значением `false`** независимо от `hasFileChangesFromTurnOnward`, пока пользователь явно не активирует чекбокс в поповере подтверждения.
5. **Чистый движок динамического схлопывания якорей (`ChatAnchorRailFoldEngine`, `AC-8`):**
   - Выделяется чистая `nonisolated` функция/структура в `Domain/ValueObjects/ChatAnchorRailModel.swift`, принимающая список ID пользовательских промптов, `activeMessageID` и конфигурацию окна (`visibleWindowSize = 7..9`, `groupBucketSize = 10`).
   - Возвращает упорядоченный массив `ChatAnchorRailSegment`:
     - `.dot(messageID: UUID, preview: String, isActive: Bool)` — отдельная точка внутри скользящего окна вокруг активного промпта.
     - `.foldedGroup(id: String, firstMessageID: UUID, count: Int, rangeLabel: String)` — вертикальная полоска, объединяющая до `10` дальних промптов сверху или снизу от окна.
   - Полная детерминированность позволяет покрыть все граничные случаи (`0`, `1`, `8`, `15`, `25`, `100` сообщений, сдвиг активного фокуса к краям) мгновенными юнит-тестами в `DomainTests`.

---

### 3.2. `EngineSandbox` и `EngineRuntime` (`nonisolated`, `0% SwiftUI`)

1. **Единая хронологическая проекция группового чата:**
   - При загрузке/воспроизведении таймлайна сессии (`SessionTimelineProjector` / `JSONLSessionEventStore`) события от `[MA]` и делегированных `[SA-1..3]` собираются в общую хронологическую ленту с сохранением `actorTag` и `actorRoleTitle` на каждом `ConversationMessage` и каждом `ConversationAgentStepItem`.
2. **Фиксация телеметрии операций в реальном времени:**
   - При старте инструмента/хука/команды записывается `startedAt` и `status = .running`; при завершении — `completedAt`, `durationMilliseconds`, `status` и `diffStat` через существующий механизм `upsertEvent(_:)`.
3. **Запись компактного итога интерактива:**
   - После ответа пользователя на `/grill-me`, `/learn` или `/plan` в журнал пишется компактный `ConversationInteractiveOutcome`, а в контекст LLM передаётся только выбранный ответ/решение без сырой структуры карточки.

---

### 3.3. `PresentationState` (`@MainActor`, зависит только от `Domain`)

1. **Расширение `ChatSessionActionPort` (`Struct Witness`):**
   - Добавляются чистые платформенные и навигационные колбэки (чтобы `FeatureChat` оставался на 100% независимым от `PlatformServices`, `ModalRouter` и `Engine*`):
     - `revealInFinder: @MainActor (_ filePath: String) -> Void`
     - `openLiveBrowser: @MainActor () -> Void`
     - `restoreDraftAfterUndo: @MainActor (_ confirmation: ConversationUndoConfirmationState) -> Void`
   - Сохраняется существующая точка `confirmPlanProceed` / `submitTurn` для фиксации `.planConfirmed`.
2. **Расширение `ChatSessionStore`:**
   - **Живой поток операций:** `liveStreamingSteps: [ConversationAgentStepItem]` для отображения выполняющихся в реальном времени плашек операций (с прогрессом и таймером) до финализации ответа агента.
   - **Состояние раскрытия операций:** `expandedStepGroupMessageIDs: Set<UUID>` и `expandedStepIDs: Set<UUID>` — завершённые группы операций автоматически свёрнуты в строку-сводку (`N операций · Xs`), пока пользователь их не раскроет.
   - **Координация якорной навигации (без Prop Drilling):**
     - `activeVisibleUserMessageID: UUID?` — обновляется из видимой геометрии скролла ленты.
     - `scrollRequestTargetID: UUID?` + `scrollRequestNonce: Int` — устанавливается из `ChatPromptAnchorRailView` (внешнего `leadingGutter`), на который реактивно подписывается `ScrollViewReader` внутри `ChatTimelineWidget`.
   - **Единое состояние нижнего плавающего оверлея (`ChatInteractiveOverlayKind`):**
     - Объединяет `pendingGrillPayload`, `pendingLearnProposal` и `pendingPlanConfirmationMessageID` в единую приоритетную проекцию `activeInteractiveOverlay: ChatInteractiveOverlayKind?` + флаг `isInteractiveOverlayMinimized: Bool`.
   - **Откат с возвратом черновика:** `confirmUndo(for messageID: UUID, revertFileChanges: Bool)` выполняет `rollbackToUserPrompt` и при успехе вызывает `port.restoreDraftAfterUndo(confirmation)`, возвращая текст, вложения и `@`-упоминания в `PromptComposerStore`.

---

### 3.4. `DesignSystem` (`@MainActor`, 0% бизнес-логики)

Все расширения строго используют POD-параметры и централизованные токены (`ThemePalette`, `DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSTypography`, `DSAnimation`, `AppSymbols`, `AppStrings`, `AppAccessibilityIDs`):

1. **Слот `leadingGutter` в `TabbedCardContainer` (`AC-8`):**
   - `TabbedCardContainer` расширяется опциональным `@ViewBuilder`-слотом `leadingGutter: (ID) -> LeadingGutter` (по умолчанию `EmptyView` — полная обратная совместимость со всеми остальными карточками `WorkbenchRootView`).
   - Геометрия размещения: `leadingGutter(currentTab)` рендерится в `overlay(alignment: .leading)` поверх области тела карточки с шириной строго `TabbedCardMetrics.bodyPadding` (`10pt`), центрированным по вертикали относительно внутренней рамки (`innerFrameAnchor`), **ровно между внешним бордером карточки и внутренним строуком контента**.
   - Это полностью исключает наезд на скроллируемый контент чата и не требует никаких отрицательных смещений внутри `FeatureChat`.
2. **Обобщение `DSDestructiveConfirmIconButton` (`AC-4`):**
   - Существующий примитив (используемый во вкладке `FeatureSourceControl` / Изменения) обобщается до `DSDestructiveConfirmIconButton<ExtraContent: View>` с дефолтным `ExtraContent == EmptyView` и опциональным замыканием `onPopoverWillOpen: (() -> Void)?`.
   - Внутри `DSPopoverContainer` между `confirmMessage` и строкой кнопок `Отмена / Подтвердить` рендерится `extraContent()` (для чата — чекбокс «Откатить изменения файлов»). Визуальный язык поповера отката в чате и во вкладке «Изменения» становится 100% идентичным (`DRY`).
3. **Новые универсальные примитивы в `DesignSystem/Primitives/`:**
   - `DSAgentBadge` — компактный цветной бейдж кода агента (`[MA]`, `[SA-1]` и т.д.) + опциональная подпись роли, с вариантами размера `.regular` (шапка бабла) и `.micro` (плашка операции).
   - `DSScrollEdgeFadeModifier` — мягкое затухание верхнего и нижнего краёв прокручиваемой области на базе `DSOpacity`/`DSSpacing` токенов.
   - `DSRelativeTimeFormatter` — локализованное (`EN/RU`) форматирование относительного времени («только что», «2 мин назад») и длительности (`420ms`, `3.2s`) в `DesignSystem/Localization/`.
4. **Локализация и Accessibility:**
   - Все новые строки (заголовки оверлея, чекбокс отката, сводка операций, контекстное меню Finder/путь, итоги `/grill-me`, `/learn`, `/plan`, статусы времени) добавляются в `Localizable.xcstrings` с 100% паритетом `en`/`ru` и строго через `AppStrings+Chat.swift`.
   - Новые `AppAccessibilityIDs.Chat.*` для всех интерактивных контролов (якоря, полоски-группы, поповер отката, чекбокс, оверлей, сворачивание, бабл агента, плашки операций).

---

### 3.5. `FeatureChat/Timeline` (`@MainActor`, каждый файл `< 500` строк)

Модуль разбивается на `6` когезивных SRP-файлов:

1. **`ChatTimelineWidget.swift`** — корневой хост ленты:
   - Верхние системные баннеры (ошибки, липкий режим `Read-Only`).
   - `ScrollViewReader` + `ScrollView` + `LazyVStack` с мягким затуханием у краёв (`DSScrollEdgeFadeModifier`) и защитным правым отступом (`trailing` clearance под скроллбар macOS).
   - Трекинг видимого пользовательского промпта (`onGeometryChange` в координатном пространстве скролла) → запись в `chatSession.activeVisibleUserMessageID`.
   - Реактивный скролл по `chatSession.scrollRequestNonce` (при клике в `ChatPromptAnchorRailView`).
   - ZStack-хост нижнего плавающего оверлея `ChatInteractiveOverlayView` поверх низа ленты без затемнения и без блокировки прокрутки выше.
2. **`ChatUserTurnBubbleView.swift`** — бабл пользователя (`AC-2`, `AC-3`, `AC-4`):
   - Прижат к правому краю; адаптивная ширина `50%` в компактном режиме и `80%` в развёрнутом.
   - Для длинных промптов (`isLongUserPrompt`): ограничение `4` строками с мягким нижним градиентным затуханием; раскрытие/сворачивание по клику в любое место бабла.
   - Акцентная подсветка `@`-упоминаний прямо в тексте (`AttributedString`) + горизонтальная полоса чипов вложений и `@`-упоминаний сверху с контекстным меню по правому клику («Показать в Finder», «Скопировать путь»).
   - Зафиксированная по высоте нижняя ховер-панель (без скачков верстки): относительное время, кнопка копирования и `DSDestructiveConfirmIconButton` с чекбоксом «Откатить изменения файлов» (всегда сбрасывается в `false` при открытии поповера).
3. **`ChatAgentTurnBubbleView.swift`** — групповой бабл ответа агента (`AC-1`, `AC-9`):
   - **100% ширины и полная высота:** каждый текстовый параграф рендерится с `.fixedSize(horizontal: false, vertical: true)` и `.frame(maxWidth: .infinity, alignment: .leading)` — обрезание текста полностью исключено.
   - Шапка бабла: `DSAgentBadge` (цветной код `[MA]` / `[SA-1]` + опциональная роль).
   - Содержимое: полноценный Markdown (`AttributedString(markdown:options:)` с сохранением переносов), копируемые карточки кода, разделитель сжатия `/compact` с отформатированным прокручиваемым Markdown, и компактный блок `ConversationInteractiveOutcome` (мини-таблица «Вопрос → Ответ» для `/grill-me`, статус `/learn` или `/plan`).
   - Под баблом с **левой** стороны: фиксированная строка действий с относительным временем и кнопкой копирования всего ответа агента.
4. **`ChatOperationsStripView.swift`** — отдельная лента операций и команд (`AC-5`):
   - Рендерится отдельным блоком над баблом ответа агента.
   - **В процессе выполнения:** все активные и завершённые операции текущего хода видны последовательно в реальном времени компактными плашками: мини-бейдж агента (`[MA]`/`[SA-1]`) + семантическая иконка + название/цель + анимированный индикатор прогресса + живой таймер/длительность.
   - **После завершения ответа:** автоматически сворачивается в одну компактную строку-сводку (`N операций · Xs`), раскрываемую по клику.
   - **Индивидуальная строка операции:** по клику раскрывается в прокручиваемую область с полным выводом (`detailContent`), отображает счётчик правок `+N / -M`, кнопку «Открыть Live Browser» для браузерных шагов и правый клик контекстного меню файла («Показать в Finder» / «Скопировать путь»).
5. **`ChatInteractiveOverlayView.swift`** — нижнее плавающее окно интерактивов (`AC-7`):
   - Прикреплено к нижнему краю чата с лёгкой тенью и отступами поверх ленты (без затемнения, чат выше остаётся полностью интерактивным и прокручиваемым).
   - Поддерживает переключение в компактную свёрнутую полосу (`isInteractiveOverlayMinimized`) и обратно.
   - Обслуживает все три интерактивных сценария: `/grill-me` (выбор варианта + свой ответ), `/learn` (превью Markdown + Сохранить/Отклонить), `/plan` (подтверждение перехода к выполнению плана).
6. **`ChatPromptAnchorRailView.swift`** — левая динамическая навигация (`AC-8`):
   - Монтируется в `leadingGutter` карточки центрального чата в `WorkbenchRootView`.
   - Рендерит сегменты из `ChatAnchorRailFoldEngine`: мелкие кружки (подсветка активного + hover-подсказка первой строки промпта) и вертикальные полоски-группы по `10` сообщений.
   - Клик по точке → `chatSession.requestScrollToMessage(id)`. Клик по полоске-группе → скролл к первому сообщению группы и автоматическая перестройка скользящего окна точек вокруг него.

---

### 3.6. `AppComposition` (`@MainActor` + `@concurrent`)

1. **`WorkbenchRootView.swift`:**
   - В центральном `TabbedCardContainer` подключается слот `leadingGutter`:
     ```swift
     leadingGutter: { activeTab in
         if activeTab == .chat {
             ChatPromptAnchorRailView()
         }
     }
     ```
2. **`LiveChatSessionPort` (`AppComposition`):**
   - Связывает `restoreDraftAfterUndo` с `workbench.promptComposer` (возврат текста, вложений и `@`-упоминаний в поле ввода).
   - Связывает `revealInFinder` с `services.workspaceSystem.revealInFinder(...)` в `@concurrent` хелпере и `openLiveBrowser` с `workbench.modalRouter` / `DiagnosticsStore`.
   - Пробрасывает стриминг шагов операций (`liveStreamingSteps`) из `RuntimeEventStreamBinder` в `ChatSessionStore`.

---

## 4. Сводная матрица Acceptance Criteria (`AC-1` .. `AC-10`)

| ID | Критерий приёмки | Участвующие модули | Способ верификации |
| :--- | :--- | :--- | :--- |
| **AC-1** | **Групповой чат и бабл агента без обрезания:** бабл на 100% ширины и полную высоту, цветной бейдж агента (`[MA]`, `[SA-1..3]`) + роль в шапке, полный Markdown + копируемые блоки кода, левая нижняя строка со временем и копированием. | `Domain`, `DesignSystem`, `FeatureChat` | Unit-тесты парсера/модели + UI/Preview проверка на длинных ответах (> 2000 символов) |
| **AC-2** | **Адаптивный бабл пользователя:** прижат вправо, `50%` ширины и 4 строки с градиентным затуханием в компактном виде, раскрытие до `80%` по клику на бабл, подсветка `@`-упоминаний в тексте, чипы с правым кликом (Finder / копировать путь). | `DesignSystem`, `FeatureChat`, `AppComposition` | Unit-тесты + визуальная проверка Light/Dark + контекстное меню |
| **AC-3** | **Zero-Jump ховер-панель пользователя:** фиксированная по высоте строка под баблом (без скачков верстки), плавно появляющаяся при наведении: относительное время, копирование, кнопка отката. | `DesignSystem`, `FeatureChat` | Проверка ховера и отсутствия сдвига ленты |
| **AC-4** | **Поповер отката и возврат черновика:** предупреждающий поповер у кнопки в стиле вкладки «Изменения», чекбокс «Откатить изменения файлов» **всегда `false`** при открытии, обрезка истории + опциональный откат файлов + возврат текста/вложений/`@`-упоминаний в композер. | `Domain`, `PresentationState`, `DesignSystem`, `FeatureChat`, `AppComposition` | Unit-тесты `DomainTests` / `PresentationStateTests` + сквозная проверка отката |
| **AC-5** | **Отдельная лента операций с агент-бейджами и прогрессом:** плашки над ответом агента в реальном времени (агент + иконка + прогресс + таймер), автосворачивание после ответа в `N операций · Xs`, индивидуальное раскрытие с прокручиваемыми деталями, `+N/-M` diff, Live Browser и контекстным меню файла. | `Domain`, `PresentationState`, `DesignSystem`, `FeatureChat` | Unit-тесты + проверка live-стриминга и раскрытия шагов |
| **AC-6** | **Телеметрия операций в журнале сессии:** сохранение `actorTag`, типа операции, цели, `startedAt`, `completedAt`, `durationMilliseconds`, `status` и `diffStat` в JSONL-событиях сессии с сохранением между перезапусками. | `Domain`, `EngineSandbox`, `EngineRuntime` | Unit-тесты сериализации/десериализации JSONL и обратной совместимости |
| **AC-7** | **Нижнее плавающее окно интерактивов:** `/grill-me`, `/learn`, `/plan` открываются поверх низа чата без затемнения и блокировки прокрутки, с возможностью сворачивания в полосу; после действия в чат фиксируется только компактный итог (таблица «Вопрос → Ответ», статус сохранения/подтверждения). | `Domain`, `PresentationState`, `FeatureChat` | Unit-тесты `ChatSessionStore` + проверка всех 3 сценариев |
| **AC-8** | **Динамическая левая навигация на бордере:** мелкие точки в полосе между внешним бордером и внутренним строуком карточки (`leadingGutter`), подсветка активного видимого промпта, скользящее окно (~7–9 точек) + динамическое схлопывание дальних в полоски по 10; клик по полоске скроллит к первому сообщению группы и перестраивает окно. | `Domain`, `PresentationState`, `DesignSystem`, `FeatureChat`, `AppComposition` | Unit-тесты `ChatAnchorRailFoldEngine` (0, 1, 8, 15, 35, 100 элементов) + визуальная проверка геометрии |
| **AC-9** | **Комфорт прокрутки и `/compact`:** мягкое затухание у верхнего/нижнего края ленты, правый отступ под скроллбар macOS, отформатированный прокручиваемый Markdown внутри разделителя `/compact`. | `DesignSystem`, `FeatureChat` | Визуальная проверка в Light/Dark темах |
| **AC-10** | **Стандарты архитектуры, локализация и верификация:** `100%` токены `DesignSystem`, паритет `EN/RU` в `Localizable.xcstrings`, `< 500` строк на файл, `0` нарушений DAG/видимости, зелёный `make verify` и строгая синхронизация `.context/` (`01 -> 02 -> 03`). | Все затронутые таргеты + `.context/` | `make verify` + `python3 scripts/03-context-check.py --strict` (`errors=0 \| warnings=0`) |

---

## 5. Архитектурные ограничения и риски (Guardrails)

- **Запрет редактирования legacy:** директории `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и `con-old/` остаются строго `read-only`.
- **Обратная совместимость журналов:** все новые поля в `ConversationMessage` и `ConversationAgentStepItem` декодируются через `decodeIfPresent` с безопасными значениями по умолчанию (`.mainAgent`, `nil`), чтобы ранее сохранённые сессии открывались без ошибок.
- **Производительность ленты:** `ChatTurnRowView` / баблы сохраняют конформность `Equatable` и избегают тяжёлого пересчёта `AttributedString` при каждом ховере/тике таймера вне активной операции.
- **Синхронизация графа контекста:** после реализации выполняется обязательный конвейер `01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict` с обновлением семантики `mod-feature-chat.md`, `mod-design-system.md`, `mod-domain.md` и связанных контрактов.
