# SDD Спецификация: Конвейерный чат-мессенджер с очередью промптов и живыми статусами агентов (`FeatureChat` + `PresentationState` + `DesignSystem` + `Domain` + `EngineRuntime`)

> **Документ:** Feature & Architecture Specification (SDD)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26.0+, Swift 6.4, `.strictMemorySafety()` `SE-0458`)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md), [chat-group-timeline-sdd.md](chat-group-timeline-sdd.md)
> **Статус:** `Draft — на ревью спецификации и архитектуры (до составления плана реализации)`
> **Дата:** `2026-11-25`

---

## 1. Описание задачи и цели (Executive Summary)

### 1.1. Проблемы текущего чата
1. **Неинформативность и «слепые зоны» работы агентов:** во время ожидания ответа LLM, переключения когнитивных слотов (`[THK]⇄[DEC]→[EXC]`) или фоновой работы субагентов пользователь не видит живого статуса и не понимает, работает ли агент или завис.
2. **Блокировка ввода при активном ходе:** `PromptComposerWidget` и `ChatSessionStore.submitTurn` блокируют отправку новых промптов пока `isTurnInFlight == true`. Пользователь не может накидывать следующие задачи или корректировать направление работы в потоке.
3. **Смешанная визуальная иерархия:** полоса операций прижата к левому краю над бабблом агента, системные ошибки показываются только в верхнем баннере вне хронологии диалога, а пользовательские промпты не несут явного жизненного статуса (в очереди / в работе / завершено / ошибка).

### 1.2. Целевое решение
Преобразовать центральный чат в **прозрачный конвейерный мессенджер** (визуально вдохновлённый Telegram, функционально — современными агентскими IDE):
- **Мессенджер-бабблы и живые аватары:** адаптивные скруглённые бабблы агентов слева (короткие — по ширине текста, длинные/с кодом — до `~86%`) с круглым цветным аватаром-инициалом (`MA`, `SA1`, `SA2`…) и пульсацией во время работы; сообщения пользователя справа (до `~72%`) со временем и статус-реакцией в углу.
- **Неблокирующая FIFO-очередь промптов:** поле ввода всегда активно. Во время активного хода новые промпты попадают в очередь, сразу отображаются в ленте в статусе ожидания (`🕒`) и поддерживают управление: **Редактировать**, **Удалить**, **Перебить сейчас** (отмена текущего хода и мгновенный запуск выбранного промпта).
- **Конвейерная линия операций по центру диалога:** все статусы (`Thinking…`, вызовы инструментов, работа субагентов, параллельные ветки) выводятся по центру диалога в виде пилюль с лоадером и живым таймером. Когда один из агентов выдаёт сообщение, оно фиксируется в ленте, а оставшиеся активные операции автоматически «спускаются» ниже под это сообщение — внизу чата всегда отображается актуальное состояние работы.
- **Персистентные статусы, свёрнутые операции и ошибки по центру:** на каждом промпте пользователя сохраняется итоговый статус (`✓✓` готово / `⚠️` ошибка или остановка). Завершённые операции сворачиваются в центральную пилюлю `N операций · Xs`, а ошибки/остановки фиксируются в истории (`events-*.jsonl`) по центру ленты с кнопками восстановления и управления паузой очереди.
- **Полная преемственность фич:** сохраняются и адаптируются `Undo` (с безопасным дефолтом `revertFileChanges = false`), якорная навигация `Anchor Rail` в `leadingGutter`, оценка ответов 👍/👎, нижний плавающий оверлей `/grill-me`/`/plan`/`/learn`, `/` и `@` автодополнение, голосовой ввод и режимы `Local Permissions`.

---

## 2. Пользовательские сценарии (Use Cases)

| ID | Название сценария | Логика работы и ожидаемое поведение |
| :--- | :--- | :--- |
| **UC-1** | **Отправка промптов в очередь во время работы агента** | Пока агент выполняет текущий ход, пользователь свободно пишет новый промпт (с вложениями, `/` или `@`) и нажимает `Enter` или кнопку «В очередь». Сообщение сразу появляется в ленте справа со статусом `🕒 В очереди` (слегка приглушённым); после успешного завершения текущего хода очередь автоматически запускает следующий промпт в порядке FIFO. |
| **UC-2** | **Управление очередью: правка, удаление и «Перебить сейчас»** | У каждого ожидающего промпта в очереди доступны 3 действия: **Редактировать** (возвращает текст/вложения/`@` в композер или позволяет править до старта), **Удалить** (снимает из очереди без следов в истории), **Перебить сейчас** (вызывает отмену текущего активного хода и немедленно запускает выбранный промпт). |
| **UC-3** | **Прозрачный статус ожидания модели (`Thinking`)** | С момента старта хода (и на каждой итерации ожидания LLM, включая субагентов) по центру чата отображается живая пилюля с лоадером, круглым мини-аватаром агента, статусом `Думает…` и таймером. Если модель отдаёт reasoning-текст, клик по пилюле раскрывает/сворачивает ход мыслей без замусоривания диалога. |
| **UC-4** | **Конвейерная линия операций и параллельный флоу** | Все шаги инструментов, команд, хуков и субагентов рендерятся по центру диалога как пилюли с лоадером, прогрессом и таймером. Параллельные операции отображаются сгруппировано в одном центральном блоке. При появлении ответа/стриминга от агента его баббл выводится в ленту, а все ещё выполняющиеся операции других агентов «спускаются» ниже под этот баббл. |
| **UC-5** | **Потоковый вывод ответа в Telegram-баббле** | Как только модель начинает отдавать финальный текст ответа, появляется баббл агента слева с круглым аватаром (`MA`, `SA1`…), именем/ролью и живым стримингом текста. Короткие ответы занимают ширину контента; длинные тексты, код и таблицы расширяются до `~86%` ширины. Соседние сообщения одного агента визуально группируются. |
| **UC-6** | **Жизненный цикл и реакция на каждом промпте** | На баббле пользователя в углу отображается актуальный статус промпта: `🕒` (в очереди) → `⏳` (выполняется агентами) → `✓✓` (ход и все его операции успешно завершены) или `⚠️` (ошибка/остановка). После завершения хода статус закрепляется в истории. |
| **UC-7** | **Ошибки и `Stop` по центру + пауза очереди** | Если ход упал с ошибкой или пользователь нажал красную кнопку `Stop` в композере, очередь **встаёт на паузу** (не сбрасывается и не запускает следующий промпт вслепую). По центру ленты появляется системная карточка проблемы (что случилось + причина) с кнопками: **Повторить текущий**, **Продолжить очередь** (если в очереди есть элементы) и **Очистить очередь**. |
| **UC-8** | **Персистентность истории (JSONL)** | После перезапуска приложения или переключения между сессиями лента воспроизводится идентично: завершённые шаги свёрнуты в центральные пилюли `N операций · Xs` (раскрываются по клику с полным выводом и `+N/-M` diff), ошибки остаются по центру с кнопкой «Повторить», а на бабблах пользователя сохранён финальный статус (`✓✓` / `⚠️`). |
| **UC-9** | **Совместимость с существующими фичами чата** | В новом дизайне полностью работают: безопасный `Undo` (чекбокс `revertFileChanges = false` + возврат черновика в композер), левая якорная полоса `Anchor Rail` в `leadingGutter`, оценка ответа агента 👍/👎, нижний плавающий оверлей `/grill-me`, `/learn`, `/plan` и разделитель `/compact`. |

---

## 3. Архитектура и декомпозиция по слоям (`AgenticFactoryKit`)

Все изменения строго соблюдают существующие границы DAG, Swift 6.4 strict concurrency (`SE-0461`), `.strictMemorySafety()` (`SE-0458`), лимит `<= 500` строк на файл и правило `0` `public`-деклараций вне `AppComposition`.

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        REB["RuntimeEventStreamBinder\n(LLM Thinking / Tool / Subagent / Error Signals)"]
        LCP["LiveChatAndComposerPorts\n(Queue Execution, Steer/Cancel, Retry, JSONL Persist)"]
    end

    subgraph FChat["FeatureChat (@MainActor)"]
        CTW["ChatTimelineWidget\n(Conveyor Feed Host: Messages + Centered Pills + Live Conveyor + Queue)"]
        CUV["ChatUserTurnBubbleView\n(Telegram Right Bubble + Status Glyphs + Queue Controls + Undo)"]
        CAV["ChatAgentTurnBubbleView\n(Telegram Adaptive Left Bubble + Circular Avatar + Streaming + Footer)"]
        CCP["ChatConveyorCenterPillView\n(Centered Thinking, Parallel Ops, Collapsed Summary, Error Recovery)"]
        CIO["ChatInteractiveOverlayView\n(Bottom Floating /grill-me, /learn, /plan)"]
        CAR["ChatPromptAnchorRailView\n(Leading-Gutter Anchor Rail)"]
        PCW["PromptComposerWidget & ControlBar\n(Always-Active Input + Separate Stop & Queue/Send Buttons)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        CSS["ChatSessionStore\n(Per-Session FIFO Queue, Pause State, Conveyor Live Buffer, Steer/Retry)"]
        PCS["PromptComposerStore\n(Always-Active Drafts, Queue Edit Restore)"]
        DS["DesignSystem\n(DSAgentAvatar, DSMessageStatusGlyph, DSCenteredStatusPill, Tokens EN/RU)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(PromptTurnOutcomeStatus, QueuedPromptItem, ChatTimelineErrorItem, AgentSessionEvent)"]
        ENG["EngineRuntime & EngineSandbox\n(LLM Phase Signals, Turn Error Persistence in JSONL)"]
    end

    REB --> CSS
    LCP --> CSS
    LCP --> PCS
    LCP --> ENG

    CTW --> CUV & CAV & CCP & CIO
    CTW & CAR & PCW --> CSS
    PCW --> PCS
    CUV & CAV & CCP & CIO & CAR & PCW --> DS
    CSS & PCS --> DOM
    DS --> DOM
    ENG --> DOM
```

---

## 4. Технические спецификации по модулям

### 4.1. `Domain` (`nonisolated`, Pure `Foundation`, `Sendable`)
Все новые поля в существующих `Codable`-структурах декодируются строго через `decodeIfPresent` с безопасными значениями по умолчанию для 100% обратной совместимости со старыми `events-*.jsonl`.

1. **Статус выполнения пользовательского промпта (`PromptTurnDeliveryStatus`):**
   - `enum PromptTurnDeliveryStatus: String, Codable, Equatable, Sendable`:
     - `.queued` — ожидает в очереди (эфемерный, в памяти до запуска);
     - `.inProgress` — выполняется прямо сейчас;
     - `.completed` — ход и все связанные операции успешно завершены (`✓✓`);
     - `.failed` — ход завершился ошибкой (`⚠️`);
     - `.cancelled` — ход остановлен пользователем (`Stop` / «Перебить сейчас», `⚠️`).
   - В `ConversationMessage` добавляются опциональные поля:
     - `deliveryStatus: PromptTurnDeliveryStatus?` (по умолчанию `nil`; при декодировании старых user-сообщений с последующим ответом агента в ленте проецируется как `.completed`).
     - `turnError: ConversationTurnErrorInfo?` (для системных записей об ошибке/остановке по центру ленты).
     - `reasoningSummary: String?` (опциональный текст рассуждений модели, если отдан LLM, для раскрытия в пилюле `Thinking`).
2. **Системная ошибка/остановка хода (`ConversationTurnErrorInfo`):**
   - `struct ConversationTurnErrorInfo: Equatable, Codable, Sendable`:
     - `title: String` — человекочитаемое «что случилось»;
     - `detail: String?` — причина / техническая деталь (раскрываемая);
     - `isCancellation: Bool` — отличие отмены `Stop` от реальной ошибки;
     - `sourceUserMessageID: UUID?` — ссылка на промпт, который можно повторить одной кнопкой;
     - `actorTag: AgentActorTag`.
   - Новая роль или вариант в `ConversationMessageRole`: добавить `.systemStatus` (или хранить как системное сообщение с `turnError != nil`), чтобы ошибки/остановки шли в единой хронологии ленты строго по центру.
3. **Новое событие журнала (`AgentSessionEventPayload`):**
   - `.turnFailedOrCancelled(userEventID: UUID?, error: ConversationTurnErrorInfo)` — записывается в `events-*.jsonl`, чтобы ошибки и статусы `⚠️` на пользовательских промптах сохранялись между перезапусками и переключениями сессий.
4. **Модель элемента очереди (`QueuedPromptItem` — в `Domain` или `PresentationState`):**
   - `struct QueuedPromptItem: Identifiable, Equatable, Sendable`:
     - `id: UUID`, `enqueuedAt: Date`, `prompt: String`, `actorTag: AgentActorTag`, `resolvedMentions: [AtMentionAttachment]`, `attachmentURLs: [URL]`, `invokedSlashCommand: ParsedSlashCommandInvocation?`.
5. **Чистый расчёт состояния конвейера (`ChatConveyorActivityItem`):**
   - Унифицированная модель активной центральной пилюли: `.thinking(actorTag, moduleSlot, startedAt, reasoningText)`, `.operation(ConversationAgentStepItem)`, `.actorActivity(ChatLiveActorActivity)`.

---

### 4.2. `EngineRuntime` & `EngineSandbox` (`nonisolated`, `0% SwiftUI`)
1. **Явные сигналы фазы ожидания LLM (`Thinking`):**
   - В `AgentTurnExecutionCallbacks` / `AgentEventBus` гарантируется публикация перехода актора в фазу ожидания ответа модели (`onModuleSlotChanged` / `onActorThinkingStarted(actorTag, slot)` перед каждым LLM-запросом и при ретрае/fallback), а также сброс при получении первого токена финального ответа или завершении шага.
   - Субагенты (`[SA-1..3]`) публикуют те же сигналы фазы (думает / вызывает инструмент / завершил), чтобы их работа никогда не оставалась «невидимой» в чате.
2. **Персистенция ошибок и статусов в `SessionCatalogService` / `JSONLSessionEventStore`:**
   - При ошибке или отмене хода (`cancelTurn`) в журнал сессии дописывается `.turnFailedOrCancelled`.
   - `loadUnifiedGroupConversationHistory` при проецировании `ConversationMessage` выставляет каждому `.user`-сообщению корректный `deliveryStatus` (`.completed`, если после него есть `.agentResponseEmitted`; `.failed`/`.cancelled`, если после него идёт `.turnFailedOrCancelled`) и вставляет системный элемент ошибки в точную хронологическую позицию.

---

### 4.3. `PresentationState` (`@MainActor`, `0% SwiftUI/AppKit`)
1. **Расширение `ChatSessionLiveState` (строго per-session в `liveStateBySessionID[sessionID]`):**
   - `queuedPrompts: [QueuedPromptItem]` — локальная FIFO-очередь промптов конкретной сессии (переключение на другую сессию не теряет очередь).
   - `isQueuePaused: Bool` — выставляется в `true` при ошибке или `Stop`, если `queuedPrompts` не пуста.
   - `activeUserMessageID: UUID?` — ID текущего выполняемого пользовательского промпта (для отображения `⏳` прямо на его баббле).
   - `thinkingActorsByCode: [String: ChatActorThinkingState]` — какие агенты (`MA`, `SA1`…) прямо сейчас ждут ответа модели / стримят reasoning (для центральных пилюль `Thinking` и пульсации аватаров).
   - `streamingActorTag: AgentActorTag?` — какой агент прямо сейчас стримит финальный текст ответа в баббл.
   - **Инвариант конвейера:** при приходе промежуточного ответа субагента (`appendAgentResponseEvent` с `event.actorTag.isSubAgent`) `resetStreamingState` **НЕ сбрасывает** активный ход `[MA]` и не стирает ещё выполняющиеся операции других агентов — они остаются в `liveStreamingSteps` / `thinkingActorsByCode` и визуально «спускаются» ниже под появившийся баббл субагента.
2. **Очередь и управление в новом расширении `ChatSessionStore+Queue.swift`:**
   - `enqueueOrSubmit(_ submission: PromptTurnSubmission) async`:
     - Если `isTurnInFlight == false` и `!isQueuePaused`: немедленно запускает ход.
     - Если `isTurnInFlight == true` или `isQueuePaused`: добавляет `QueuedPromptItem` в `queuedPrompts` активной сессии.
   - `drainQueueIfPossible(for sessionID: UUID) async`: после успешного завершения хода проверяет `!isQueuePaused` и запускает первый элемент `queuedPrompts`.
   - `removeQueuedPrompt(id: UUID)` — удаляет ожидающий промпт из очереди.
   - `editQueuedPrompt(id: UUID)` — удаляет элемент из очереди и возвращает его текст, вложения и `@`-упоминания в `PromptComposerStore` через порт `restoreQueuedDraft`.
   - `interruptAndRunQueuedPrompt(id: UUID) async` («Перебить сейчас») — перемещает выбранный элемент в голову, вызывает `cancelTurn(for: sessionID)` без постановки на паузу и сразу запускает выбранный промпт.
   - `resumePausedQueue() async` — снимает `isQueuePaused` и запускает следующий элемент.
   - `clearPausedQueue()` — очищает `queuedPrompts` и снимает `isQueuePaused`.
   - `retryFailedTurn(sourceUserMessageID: UUID) async` — повторно запускает упавший/остановленный промпт.
3. **Разблокировка `PromptComposerStore`:**
   - Убрать блокировку отправки при `chatSession.isTurnInFlight == true`.
   - Добавить `restoreDraft(from queued: QueuedPromptItem)` для сценария редактирования промпта из очереди.

---

### 4.4. `DesignSystem` (`@MainActor`, `100%` токены и EN/RU)
1. **Новые переиспользуемые примитивы (`DesignSystem/Primitives/`):**
   - **`DSAgentAvatar`:** круглый аватар с сокращённым именем агента (`MA`, `SA1`, `SA2`…), детерминированным цветом роли из `ThemePalette`, двумя размерами (`.regular` `28pt` у баббла и `.micro` `16pt` внутри центральных пилюль) и опциональной мягкой пульсацией контура (`isActive: Bool`) во время работы.
   - **`DSMessageStatusGlyph`:** компактный индикатор статуса в правом нижнем углу баббла пользователя рядом со временем: `🕒` (очередь), анимированный `⏳` / мини-кольцо (в работе), `✓✓` (готово, семантический акцент), `⚠️` (ошибка/остановка).
   - **`DSCenteredStatusPill`:** универсальная центрированная пилюля-контейнер для конвейерной ленты (фон `surfaceElevated`, тонкая обводка, опциональный `DSActivityRing`, мини-аватар, текст, таймер, раскрытие по клику).
2. **Токены геометрии (`DSChatMetrics`):**
   - `agentBubbleMaxWidthRatio: CGFloat = 0.86`
   - `userBubbleMaxWidthRatio: CGFloat = 0.72`
   - `telegramBubbleCornerRadius`, `groupedBubbleInnerCornerRadius`, `avatarSizeRegular`, `avatarSizeMicro`, `centeredPillMaxWidth`.
3. **Локализация (`Localizable.xcstrings` + `AppStrings+Chat.swift`) и `AppAccessibilityIDs.Chat.*`:**
   - 100% паритет `EN/RU` для всех новых строк: `Думает… / Thinking…`, `В очереди / Queued`, `В работе / Running`, `Очередь на паузе / Queue paused`, `Перебить сейчас / Run now`, `Продолжить очередь / Resume queue`, `Очистить очередь / Clear queue`, `Повторить / Retry`, `Редактировать / Edit`, `Удалить / Remove`, `Остановлено пользователем / Stopped by user`.
   - Уникальные `AppAccessibilityIDs` для всех кнопок очереди, пилюль `Thinking`, карточек ошибок и кнопки «В очередь».

---

### 4.5. `FeatureChat` (`@MainActor`, каждый файл `<= 500` строк)
1. **`ChatTimelineWidget.swift` (хост конвейерной ленты):**
   - Убирает верхний `errorBanner` (ошибки теперь живут в хронологии ленты по центру); верхний `stickyModeBanner` сохраняется.
   - Рендерит единую вертикальную ленту:
     1. Исторические элементы (`messages`: user-бабблы справа, agent-бабблы слева с визуальной группировкой подряд идущих сообщений одного агента, свёрнутые центральные пилюли операций, системные карточки ошибок по центру).
     2. Живой стримящийся баббл агента (если `streamingAssistantText` не пуст) — **выше** активного конвейера.
     3. **Нижний активный конвейер (всегда в самом низу активной работы):** центральные пилюли `Thinking…` + активные/параллельные шаги операций (`ChatConveyorCenterPillView`). Как только приходит ответ от агента, он попадает в `messages` выше, а незавершённые операции остаются внизу — реализуя эффект конвейера.
     4. **Блок очереди промптов (`queuedPrompts`):** ожидающие сообщения пользователя в стиле приглушённых правых бабблов со статусом `🕒` и компактной панелью действий (`Редактировать`, `Удалить`, `Перебить сейчас`), а при `isQueuePaused` — центральная пилюля управления паузой очереди.
2. **`ChatUserTurnBubbleView.swift` (Telegram-стиль справа):**
   - Адаптивная ширина по тексту (до `72%` контейнера), компактный вид для длинных текстов (4 строки + фейд, раскрытие по клику), подсветка `@`-упоминаний, чипы с контекстным меню Finder/Copy.
   - В правом нижнем углу внутри баббла: время + `DSMessageStatusGlyph` (`🕒` / `⏳` / `✓✓` / `⚠️`).
   - Zero-jump hover-бар с копированием и `DSDestructiveConfirmIconButton` (`Undo`, `revertFileChanges = false`).
3. **`ChatAgentTurnBubbleView.swift` (Telegram-стиль слева):**
   - Горизонтальная связка: слева круглый `DSAgentAvatar` (`MA`, `SA1`…, скрывается у средних сообщений в группе одного агента, закреплён у первого/последнего), справа скруглённый адаптивный баббл (короткие ответы — по ширине контента, длинные/код/таблицы — до `86%` ширины).
   - Внутри баббла: имя/роль агента в шапке (у первого в группе), полноценный Markdown, копируемые code-блоки, `/compact`-разделитель, компактные итоги `ConversationInteractiveOutcome` и время в правом нижнем углу.
   - Под бабблом: компактный футер с копированием и `DSAgentTaskRatingBar` (👍/👎).
4. **`ChatConveyorCenterPillView.swift` (новый/эволюция `ChatOperationsStripView.swift`):**
   - Рендерит центрированные пилюли трёх видов:
     - **Live Thinking Pill:** `DSActivityRing` + `DSAgentAvatar(.micro)` + `Думает…` + таймер; клик раскрывает `streamingReasoningText` (если есть).
     - **Live & Historical Operations Pill:** во время работы — центрированная стопка активных/параллельных шагов (каждый с мини-аватаром, лоадером, названием и таймером); после завершения — авто-сворачивание в одну центральную пилюлю `N операций · Xs`, раскрываемую по клику с прокручиваемым логом, `+N/-M` diff, Live Browser и Finder-меню.
     - **Centered Error / Stop Card:** аккуратная центрированная карточка с описанием проблемы, раскрываемыми деталями и кнопками `Повторить`, `Продолжить очередь`, `Очистить очередь`.
5. **`PromptComposerWidget.swift` & `PromptComposerControlBarView.swift`:**
   - Ввод текста, вложения, `/` и `@` меню никогда не блокируются при `isTurnInFlight`.
   - `Enter` при `isTurnInFlight == true` отправляет промпт в очередь (`chatSession.enqueueOrSubmit(...)`).
   - В контрол-баре во время активного хода отображаются **две раздельные кнопки**:
     - красная кнопка **Stop** (остановить текущий ход);
     - кнопка **В очередь** (активна при `composerStore.canSubmit`, с тултипом/бейджем очереди).

---

### 4.6. `AppComposition` (`@MainActor` + `@concurrent`)
1. **`LiveChatAndComposerPorts+Execution.swift`:**
   - Пробрасывает `onModuleSlotChanged` / фазу `Thinking` (для `[MA]` и субагентов) в `ChatSessionStore`.
   - При ошибке или отмене хода персистит `.turnFailedOrCancelled` через `services.sessionEventStore` в `@concurrent` хелпере, чтобы ошибка и статус `⚠️` переживали перезапуск.
   - Связывает `restoreQueuedDraft` с `workbench.promptComposer.restoreDraft(from:)`.
2. **`RuntimeEventStreamBinder.swift`:**
   - Маршрутизирует события старта/завершения LLM-фазы и субагентов в `ChatSessionStore.thinkingActorsByCode` и `liveStreamingSteps` по `sessionID` (без утечки между параллельными сессиями).

---

## 5. Матрица Acceptance Criteria (`AC-1` .. `AC-12`)

| ID | Критерий приёмки | Затронутые модули | Способ верификации |
| :--- | :--- | :--- | :--- |
| **AC-1** | **Неблокирующий ввод и FIFO-очередь:** во время активного хода поле ввода остаётся активным; `Enter` и кнопка «В очередь» добавляют промпт в `queuedPrompts` текущей сессии; промпт сразу виден в ленте справа со статусом `🕒` и автоматически стартует после успешного завершения текущего хода. | `Domain`, `PresentationState`, `FeatureChat` | Unit-тесты `ChatSessionStore` (FIFO + автозапуск) + UI проверка |
| **AC-2** | **Управление очередью (Edit / Delete / Steer):** у каждого ожидающего промпта работают «Редактировать» (возврат текста/вложений/`@` в композер), «Удалить» и «Перебить сейчас» (отмена текущего хода и немедленный запуск выбранного). | `PresentationState`, `FeatureChat`, `AppComposition` | Unit-тесты `ChatSessionStore+Queue` + интеграционный тест отмены и перезапуска |
| **AC-3** | **Раздельные кнопки `Stop` и «В очередь»:** во время активного хода в контрол-баре композера одновременно доступны красная кнопка `Stop` и кнопка «В очередь» (активна при наличии текста/вложений). | `DesignSystem`, `FeatureChat` | Preview / `ChatTimelineViewTests` |
| **AC-4** | **Пауза очереди при ошибке или `Stop`:** при ошибке или нажатии `Stop` очередь не теряется и не запускается автоматически, а переходит в `isQueuePaused = true`; по центру ленты отображается карточка с кнопками «Повторить текущий», «Продолжить очередь» и «Очистить очередь». | `Domain`, `PresentationState`, `FeatureChat`, `AppComposition` | Unit-тесты сценариев error/cancel + resume/clear |
| **AC-5** | **Центральная пилюля `Thinking`:** во время ожидания ответа модели (`[MA]` или `[SA-*]`) по центру ленты отображается пилюля с `DSActivityRing`, круглым мини-аватаром, текстом «Думает…» и таймером; при наличии reasoning клик раскрывает/сворачивает рассуждения. | `EngineRuntime`, `PresentationState`, `DesignSystem`, `FeatureChat`, `AppComposition` | Unit-тесты событий `RuntimeEventStreamBinder` + визуальная проверка |
| **AC-6** | **Конвейерная линия операций по центру:** все операции и параллельные шаги агентов отображаются по центру ленты пилюлями с лоадером и таймером; при появлении сообщения от одного агента его баббл фиксируется выше, а оставшиеся активные операции спускаются ниже под баббл. | `PresentationState`, `FeatureChat` | Unit-тесты `ChatSessionStore` (субагент не сбрасывает активный конвейер `[MA]`) + визуальная проверка |
| **AC-7** | **Telegram-стиль бабблов и круглые аватары:** ответы агента слева в адаптивных скруглённых бабблах (короткие — по ширине текста, длинные/код/таблицы — до `86%`) с круглым цветным аватаром (`MA`, `SA1`…) и пульсацией во время работы; группировка подряд идущих бабблов одного агента; сообщения пользователя справа до `72%`. | `DesignSystem`, `FeatureChat` | Визуальная проверка в Light/Dark темах на коротких и длинных ответах с кодом |
| **AC-8** | **Статус-реакция на каждом промпте:** в углу баббла пользователя отображается жизненный статус (`🕒` очередь → `⏳` в работе → `✓✓` готово / `⚠️` ошибка или остановка). | `Domain`, `DesignSystem`, `PresentationState`, `FeatureChat` | Unit-тесты переходов состояний + визуальная проверка |
| **AC-9** | **Персистентность в JSONL и обратная совместимость:** завершённые операции сворачиваются в центральную пилюлю `N операций · Xs`, ошибки сохраняются по центру с кнопкой «Повторить», финальные статусы промптов (`✓✓`/`⚠️`) восстанавливаются после перезапуска; старые `events-*.jsonl` открываются без ошибок (`decodeIfPresent`). | `Domain`, `EngineSandbox`, `EngineRuntime` | Unit-тесты сериализации/десериализации JSONL + legacy fixture тест |
| **AC-10** | **Изоляция мульти-сессий:** переключение между чатами сохраняет очередь, паузу, `Thinking`-пилюли и активный конвейер строго за своей сессией (`liveStateBySessionID[sessionID]`) без утечки в другой чат. | `PresentationState`, `AppComposition` | `MultiSessionIsolationTests` + `MultiSessionBinderIsolationTests` |
| **AC-11** | **Сохранение всех существующих фич:** `Undo` (`revertFileChanges = false` + возврат черновика), `Anchor Rail` в `leadingGutter`, оценка 👍/👎, нижний плавающий оверлей `/grill-me`/`/learn`/`/plan` и `/compact` работают без регрессий. | `FeatureChat`, `PresentationState`, `AppComposition` | Существующие + расширенные тесты `FeaturesTests` и `PresentationStateTests` |
| **AC-12** | **Качество, локализация и `.context/`:** `100%` токены `DesignSystem`, паритет `EN/RU` в `Localizable.xcstrings`, `<= 500` строк/файл, `<= 5` параметров/метод, `0` bypass-директив, зелёный `make verify` и чистый `03-context-check.py --strict` (`errors=0 \| warnings=0`). | Все затронутые модули + `.context/` | `make verify` + `python3 scripts/03-context-check.py --strict` |

---

## 6. Архитектурные ограничения и риски (Guardrails)

- **Строгий DAG и изоляция SDK:** `FeatureChat`, `DesignSystem` и `PresentationState` по-прежнему не импортируют `Engine*`, `PlatformServices` или другие `Feature*`. Все сайд-эффекты идут через `ChatSessionActionPort` / `PromptComposerActionPort` и `@concurrent` хелперы в `AppComposition`.
- **Anti-Cheat и лимиты Swift 6.4:** запрещены `// periphery:ignore`, quality-rule `// swiftlint:disable`, `Color.black`/`Color.white`, магические числа вне `*Tokens`, файлы `> 500` строк и функции `> 55` строк / `> 5` параметров (для новых параметров вьюх и экшенов использовать типизированные `*Request`/`*Context`-структуры).
- **Производительность прокрутки:** бабблы и центральные пилюли сохраняют конформность `Equatable`; живой таймер (`TimelineView`) монтируется строго внутри активной пилюли, не вызывая перерисовку истории сообщений и пересчёт `AttributedString`.
- **Контекст-граф (`.context/`):** после реализации обязательно прогнать `01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict` и обновить семантические описания `mod-feature-chat.md`, `mod-presentation-state.md`, `mod-design-system.md`, `con-group-chat-timeline-and-operations.md` и `flow-group-chat-timeline-and-undo.md`.
