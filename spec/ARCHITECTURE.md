# Архитектурный справочник `MCP COOP` (`AgenticFactoryKit`)

> **Статус:** Единственный авторитетный архитектурный справочник репозитория (`Single Source of Truth`)
> **Продукт:** `MCP COOP` (`MCP COOP.app`, `macOS 26.0+`, `arm64`)
> **Стек:** Swift 6.4 (`SwiftLanguageMode.v6`), `.strictMemorySafety()` (`SE-0458`), `NonisolatedNonsendingByDefault` (`SE-0461`), `InternalImportsByDefault` (`SE-0409`), `ExistentialAny` (`SE-0335`), SwiftUI `@Observable` + точечные `AppKit`/`WebKit` капсулы, `Swift Testing`
> **Структура:** `App/` (`3` файла) + `Packages/AgenticFactoryKit` (`17` source + `10` hostless test таргетов) + `.context/` (граф знаний `SCHEMA.md v3.0`)
> **Операционный регламент агентов:** [AGENTS.md](../AGENTS.md) | **Корень графа знаний:** [.context/index.md](../.context/index.md)

---

## 1. Пятислойный ациклический граф модулей (`5-Layer DAG`)

Кодовая база разделена на **5 строгих слоёв** с асимметричной акторной изоляцией: фундамент и движок компилируются как `nonisolated` по умолчанию, а слой представления, дизайн-система, фичи и композиция — с `.defaultIsolation(MainActor.self)`.

```mermaid
flowchart TD
    subgraph L5["L5: Entry & Composition (@MainActor + @concurrent)"]
        App["App (3 файла)\nAgenticFactoryApp, AppRootView, AppBootstrapper"]
        AC["AppComposition (sole public facade)\nAppEnvironmentContainer, RuntimeServiceGraph,\nLive*Ports, RuntimeEventStreamBinder, WorkbenchRootView"]
    end

    subgraph L4["L4: 7 автономных Feature* (@MainActor, 0 горизонтальных импортов)"]
        FProj["FeatureProjects"]
        FOrch["FeatureOrchestration"]
        FChat["FeatureChat"]
        FTerm["FeatureTerminal"]
        FSC["FeatureSourceControl"]
        FDiag["FeatureDiagnostics"]
        FSet["FeatureSettings"]
    end

    subgraph L3["L3: State & DesignSystem (@MainActor, 0% Engine*)"]
        PS["PresentationState\nAppWorkspaceContext (SSOT), WorkbenchStateContainer,\nWorkbenchEventDispatcher, ModalRouter, 8 сторов"]
        DS["DesignSystem\nThemePalette (24 слота), DSButtonStyle, DSPopoverContainer,\nAppSymbols, AppStrings + Localizable.xcstrings, WorkbenchShell"]
    end

    subgraph L2["L2: Headless Engine & Platform (nonisolated, 0% SwiftUI)"]
        ERun["EngineRuntime\nAgentKernel, RuntimeTurnOrchestrator, [THK]⇄[DEC]→[EXC],\nCaching, Harness, LLM, MCPSessionPool"]
        ECtx["EngineContext\nWorkspaceContextGraphScanner, Validator,\nSwiftASTSymbolScanner, TechStack, ObsidianBridge"]
        ESbx["EngineSandbox\nSeatbelt, MicroVM, NetworkGuard, ZeroSecret,\nBrowserSandbox, ShellInspection, Persistence"]
        Plat["PlatformServices\nMacOSKeychainService, SpeechAnalyzerService,\nWorkspaceSystemService"]
        SHar["SystemHarness\nBundledSystemHarnessDatasetLoader,\nSystemHarnessPromptCompiler"]
    end

    subgraph L1["L1: Pure Foundation & Domain (nonisolated, 0% UI/I/O)"]
        Dom["Domain\nEntities, ValueObjects, Errors, Contracts (12 файлов)"]
        CFnd["CommonFoundation\nMutexBox, CoalescingGate, SHA256Digest, MetricFormatters"]
    end

    App --> AC
    AC --> FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet
    AC --> PS & DS & ERun & ECtx & ESbx & Plat & SHar & Dom & CFnd
    FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet --> PS & DS & Dom
    PS --> Dom & CFnd
    DS --> Dom
    ERun --> ECtx & ESbx & SHar & Dom & CFnd
    ECtx & ESbx --> Dom & CFnd
    Plat & SHar --> Dom
    Dom --> CFnd
```

### Реестр сборочных таргетов и капсуляции SDK (`Package.swift`)

| Слой | Таргет | Изоляция | Зависимости (`Package.swift`) | Границы и инкапсулированные SDK (`internal import`) |
| :---: | :--- | :---: | :--- | :--- |
| **L5** | `App` | `@MainActor` | `AppComposition` | Тонкий `@main` вход, окно `1200×760`, `AppRootView <= 60` строк, 0 импортов `Engine*`/`PresentationState`/`DesignSystem`. |
| **L5** | `AppComposition` | `@MainActor` + `@concurrent` | Все `16` внутренних таргетов | Единственный таргет с `public`-API (`AppEnvironmentContainer`, `WorkbenchRootView`, `WorkbenchSidebarCommands`). |
| **L4** | `FeatureProjects` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Дерево проектов и автономных диалогов (0 `AppKit`, 0 `Engine*`). |
| **L4** | `FeatureOrchestration` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | `Pipeline`, `Harness`, `Context` (Canvas Mission Map), `Telemetry` (`internal import Charts` строго в `Telemetry/`). |
| **L4** | `FeatureChat` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Конвейерный таймлайн, FIFO-очередь, оверлеи, композер (локальный `AppKit` в `PromptNativeTextEditor` и буфере обмена). |
| **L4** | `FeatureTerminal` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem`, `SwiftTerm` | `internal import SwiftTerm` строго в `TerminalSessionPool`; гард от спавна PTY под `.xctest`/Preview. |
| **L4** | `FeatureSourceControl` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem`, `STTextView` | `internal import STTextView` строго в `STUnifiedDiffTextViewBridge`; Git-диффы и `ShadowDryRunReviewModalWidget`. |
| **L4** | `FeatureDiagnostics` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Логи, аудит безопасности, карантин артефактов, `BrowserTakeoverModalWidget` (0 `WebKit` — вьюпорт инжектится дженериком). |
| **L4** | `FeatureSettings` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Единая модалка настроек: профиль, модели, MCP, квоты `MicroVM`, egress-домены и политика браузера. |
| **L3** | `PresentationState` | `@MainActor` | `Domain`, `CommonFoundation` | `0%` `SwiftUI`/`AppKit`/`Engine*`. Чистые `@Observable`-сторы, `Projections/` и `*ActionPort` struct-свидетели. |
| **L3** | `DesignSystem` | `@MainActor` | `Domain` (+ `Localization/Resources`) | `0%` `PresentationState`/`Engine*`. 24-слотовая `ThemePalette`, примитивы, паттерны, `WorkbenchShell`, EN/RU `Bundle.module`. |
| **L2** | `EngineRuntime` | `nonisolated` | `Domain`, `CommonFoundation`, `SystemHarness`, `EngineSandbox`, `EngineContext`, `MCP` | `internal import MCP` строго в `EngineRuntime/MCP/`. `AgentKernel`, раннеры `[THK]⇄[DEC]→[EXC]` и `ReAct`, 5-контурный кэш, хуки, тулы. |
| **L2** | `EngineContext` | `nonisolated` | `Domain`, `CommonFoundation` (+ `TechStack/Resources`) | Парсер/валидатор `.context/` v3.0, `SwiftASTSymbolScanner`, детектор стека, `ObsidianGraphBridgeService`. |
| **L2** | `EngineSandbox` | `nonisolated` | `Domain`, `CommonFoundation`, `Containerization` | `internal import Containerization` в `MicroVM/`, `WebKit` строго в `BrowserSandbox/` (`@MainActor` локально), `Boundary/`, `Seatbelt/`, `NetworkGuard/`, `ShellInspection/`, `Persistence/`. |
| **L2** | `PlatformServices` | `nonisolated` | `Domain` | `MacOSKeychainService` (единое JSON-хранилище, async serial queue), `SpeechAnalyzerService`, `WorkspaceSystemService`. |
| **L2** | `SystemHarness` | `nonisolated` | `Domain` (+ `Resources/Dataset`) | Загрузка и компиляция встроенных промптов и ролей `[MA]` / `[SA-1..N]` строго через `Bundle.module`. |
| **L1** | `Domain` | `nonisolated` | `CommonFoundation` | `100%` `Sendable` сущности, value objects, типизированные ошибки (`DomainErrorDescribable`) и `12` файлов реальных контрактов. |
| **L1** | `CommonFoundation` | `nonisolated` | `Foundation`, `Synchronization`, `CryptoKit` | `MutexBox`, `CoalescingGate`, `SHA256Digest`, `MetricFormatters`. |

**Тестовый контур:** `10` автономных таргетов `Swift Testing` (`CommonFoundationTests`, `DomainTests`, `PlatformServicesTests`, `EngineSandboxTests`, `EngineContextTests`, `EngineRuntimeTests`, `PresentationStateTests`, `DesignSystemTests`, `AppCompositionTests`, `FeaturesTests`) работают без `TEST_HOST`, плюс `UITests/` для будущих `XCUITest` поверх `AppAccessibilityIDs`.

### Реестр реальных контрактов `Domain/Contracts/` (`12` файлов, принцип `YAGNI`)
В `Domain/Contracts/` оставлены **только** реальные полиморфные порты и границы ввода-вывода (однореализационные сервисы инжектируются конкретными `package`-типами):
- **Инструменты и рантайм:** `AgentToolContracts` (`AgentToolExecuting`, `AgentToolDispatching`), `RuntimeLLMAndHarnessContracts` (`LLMStreamingClientProtocol`, `LLMDecisionsClientProtocol`, `LLMKeychainStoring`), `RuntimeSandboxAndHookContracts` (`SandboxExecuting`, `AgentHookDispatching`), `SystemHarnessContracts` (`SystemHarnessProviding`, `SystemHarnessBlueprintProtocol`).
- **Песочница, Git и браузер:** `SandboxRuntimeContracts` (`SandboxRuntimePort` — общий контракт для `SeatbeltSandboxRuntime` и `AppleContainerSandboxRuntime`), `RuntimeGitAndDiffContracts` (`WorkspaceChangesReverting`), `BrowserSandboxContracts` (`HardenedWebViewSessionControlling`).
- **Хранилища, MCP и контекст:** `ProfilePreferencesContracts` (`AppProfileStoring`), `RuntimeStorageContracts` (`SessionArtifactStoring`, `KnowledgeBaseIndexingSink`), `MCPRuntimeContracts` (`MCPSessionPooling`, `MCPKeychainStoring`), `SlashCommandRuntimeContracts` (`SessionContextCompacting`), `AtMentionRuntimeContracts`.

---

## 2. Однонаправленный поток состояния (`UDF / SSOT`) и жизненный цикл

```mermaid
flowchart LR
    UI["Feature* Views\n(@MainActor)"] -->|"1. dispatch(WorkbenchAction)"| Disp["WorkbenchEventDispatcher\n& AppWorkspaceContext (SSOT)"]
    Disp -->|"2. sync stores"| Stores["8 @Observable Stores\n(PresentationState)"]
    Stores -->|"3. *ActionPort witness"| Ports["Live*Ports\n(AppComposition, @concurrent)"]
    Ports -->|"4. background work"| Eng["Engine* / PlatformServices\n(nonisolated)"]
    Eng -->|"5. RuntimeDomainEvent"| Bus["AgentEventBus\n(MutexBox)"]
    Bus -->|"6. SSE delta batching"| Binder["RuntimeEventStreamBinder\n+ RuntimeDeltaBatcher"]
    Binder -->|"7. reduce(event)"| Disp
    Stores -.->|"8. @Observable diff"| UI
```

### Композиция слотов `WorkbenchShell` и 7 виджетов `Feature*`

```mermaid
flowchart TD
    Root["WorkbenchRootView (AppComposition)\nWorkbenchShell + WorkbenchModalHostModifier"]
    Header["Header Bar\nWorkbenchHeaderBreadcrumbsView (Project / Session / Search / Settings)"]

    subgraph Shell["4 слота WorkbenchShell (@MainActor)"]
        Lead["leadingSidebar\nFeatureProjects\n(ProjectsCatalogWidget:\n.projects | .conversations)"]
        Main["centerMain\nFeatureChat (ChatTimelineWidget)\n| FeatureOrchestration (OrchestrationDeckWidget:\n.pipeline | .harness | .context | .telemetry)"]
        Bottom["centerBottom\nFeatureChat (PromptComposerWidget\n+ WorkspaceCheckoutSelectorWidget)\n| FeatureTerminal (WorkspaceTerminalWidget)"]
        Trail["trailingSidebar\nFeatureDiagnostics\n(DiagnosticsLogsWidget | DiagnosticsArtifactsWidget)\n| FeatureSourceControl (SourceControlChangesWidget)"]
    end

    Modals["ModalRouter Overlays (WorkbenchModalHostModifier)\nFeatureSettings (SettingsModalWidget)\nFeatureSourceControl (MultiFileDiffViewerModalWidget, ShadowDryRunReviewModalWidget)\nFeatureDiagnostics (BrowserTakeoverModalWidget + BrowserWebViewHostRepresentable)\nFIFO Security Escalation Dialogs"]

    Root --> Header
    Root --> Lead & Main & Bottom & Trail
    Root --> Modals
```

### Ключевые инварианты `PresentationState` и `AppComposition`
1. **Единый источник истины (`SSOT`):** `AppWorkspaceContext` хранит активный проект, сессию, выбранного актора (`AgentActorTag`) и статус образа `MicroVM`. Все `8` `@Observable`-сторов (`ProjectsStore`, `ChatSessionStore`, `PromptComposerStore`, `OrchestrationStore` с 4 доменными под-агрегатами из `OrchestrationSubStates`, `SourceControlStore`, `DiagnosticsStore`, `BrowserSessionStore`, `SettingsStore`) вместе с `ModalRouter` собраны в `WorkbenchStateContainer` и прокидываются через `@Environment`. Живые PTY-сессии инкапсулированы в `TerminalSessionPool` (`FeatureTerminal`).
2. **Изоляция `SwiftUI` `AttributeGraph`:** ввод текста, курсор и автодополнение `/` / `@` изолированы в `PromptComposerStore` и не инвалидируют ленту `ChatSessionStore`. Готовые сообщения в `ChatTimelineWidget` отделены от живого стрима, а высокочастотные `.chunkEmitted` дельты коалесцируются актором `RuntimeDeltaBatcher` с обязательным сбросом хвоста (`tail-flush`) перед структурными событиями.
3. **Защита от гонок переключения сессий (`S1 -> S2`):**
   - `SessionScopedStoreGuard` и счётчики параллельных загрузок (`activeLoadCount` / `activeBusyCount`) отбрасывают устаревшие `async`-ответы и не гасят спиннер новой сессии `S2`.
   - `ChatSessionStore` переводится через `prepareForSessionSwitch` в режим гидратации, буферизует живые события из `AgentEventBus` в `pendingHydrationEvents`, применяет их идемпотентно поверх дискового снапшота и маршрутизирует отправку промпта с явным `sessionID`.
4. **Кооперативная отмена и каскадный teardown (`⌘Q` и удаление сессии):**
   - Ожидания модальных эскалаций в `ModalRouter` обёрнуты в `withTaskCancellationHandler` с коалесценцией дубликатов `request.id` и мгновенным разблокированием `.deny` при `Stop` или закрытии сессии.
   - `SessionLifecycleCoordinator` при удалении сессии отменяет задачи (`AgentTurnCancellationRegistry`), снимает эскалации, чистит `SandboxEgressProxyService`, `ZeroSecretGatewayService`, контейнеры `AppleContainerSandboxRuntime`, `WKWebView` в `BrowserSessionRegistry`, PTY в `TerminalSessionPool` и удаляет файлы/снапшоты.
   - При выходе (`⌘Q`) `AppLifecycleDelegate` (`NSApplicationDelegate`) через `TerminationReplyGate` запускает `AppEnvironmentContainer.shutdown()` (таймаут `4.0` с), гася `RuntimeEventStreamBinder`, `SpeechAnalyzerService`, `TerminalSessionPool`, `BrowserSessionRegistry`, `MCPSessionPool`, `SandboxEgressProxyService`, `AppleContainerSandboxRuntime` и `AgentKernel`.

### Когнитивное ядро (`EngineRuntime`) и 5-контурная экономия KV-кэша

```mermaid
flowchart TD
    Entry["RuntimeTurnOrchestrator\nHookPipelineDispatcher + Slash / @Mentions"]
    Kernel["actor AgentKernel\nSessionRuntimeState (per sessionID)\n+ CheckoutUndoService"]

    subgraph Cycle["Когнитивный цикл и раннеры"]
        THK["[THK] Thinking Slot\nПлан и рассуждения\n(AgentCognitiveGraphRunner)"]
        DEC["[DEC] Decision Slot (100% stateless)\nDecisionsChainExecutor\n+ CognitiveLoopForemanEvaluator"]
        EXC["[EXC] Execution Slot\nAgentToolDispatcher (File / Command / Browser / MCP)\nили классический AgentReActLoopRunner"]
    end

    subgraph Squad["Отряд субагентов (TaskGroup Fan-Out)"]
        FanOut["SubagentOrchestrationService\nDelegateSubagentToolExecutor -> [SA-1..N]\nSubagentContextSlice + SubagentMemoryFootprintFormatter"]
        Cancel["AgentTurnCancellationRegistry\nГранулярный Stop [SA-k] / каскадный Stop [MA]"]
    end

    subgraph KVCache["5 контуров KV-кэша и Failover"]
        Cache["1. SystemHarnessPromptCompiler + BranchPromptCacheCoordinator (LRU)\n2. LLMPromptCacheWirePolicy (provider breakpoints)\n3. ToolOutputReadCacheStore (SHA-256 + 3D LRU)\n4. CacheAwareContextCompactor (cold/window masking)\n5. MCPProgressiveDisclosureCompiler (Eager/Lazy)"]
        LLM["LLMModelFailoverChainRunner\n+ LLMRateLimitThrottleCoordinator (RPM/TPM/RPD)"]
    end

    Sink["JSONLSessionEventStore (+ SessionBlobStore >64KB)\n+ AgentEventBus (RuntimeDomainEvent)"]

    Entry --> Kernel --> THK
    THK <-->|"ветвление / оценка"| DEC
    DEC -->|"утверждённый шаг"| EXC
    EXC -->|"результат тулов"| THK
    EXC --> FanOut
    FanOut -.->|"изолированный срез"| THK
    Cancel -.->|"кооперативная отмена"| THK & EXC & FanOut
    THK & DEC & EXC --> Cache --> LLM
    Kernel & EXC --> Sink
```

- **Оркестрация хода:** `RuntimeTurnOrchestrator` прогоняет хуки (`HookPipelineDispatcher`), резолвит `/` и `@`-упоминания и передаёт управление актору `AgentKernel` с изоляцией состояния по `sessionID` (`SessionRuntimeState`).
- **Раннеры и отряд `[MA]` / `[SA-1..N]`:** `AgentCognitiveGraphRunner` разделяет роли слотов `[THK]` (планирование), stateless `[DEC]` (`DecisionsChainExecutor`, `CognitiveLoopForemanEvaluator`, `StatelessCommandSafetyClassifier`) и `[EXC]` (инструменты), параллельно поддерживается классический `AgentReActLoopRunner`. `SubagentOrchestrationService` выполняет fan-out через структурированный `TaskGroup` с ограничением видимости графа (`SubagentContextSlice`) и гранулярной/каскадной отменой (`AgentTurnCancellationRegistry`).
- **5 контуров KV-кэша и троттлинга:** стабильный префикс (`SystemHarnessPromptCompiler` + `BranchPromptCacheCoordinator` с LRU-квотами), провайдерные брейкпоинты (`LLMPromptCacheWirePolicy`), SHA-256 read-кэш (`ToolOutputReadCacheStore` с 3D LRU-квотами), проактивная маскирующая компакция (`CacheAwareContextCompactor`), Progressive Disclosure для MCP (`MCPProgressiveDisclosureCompiler`) и единый failover/RPM/TPM/RPD троттлинг (`LLMModelFailoverChainRunner` + `LLMRateLimitThrottleCoordinator` без `sleep` внутри `MutexBox`).

---

## 3. Пошаговые правила расширения без нарушения границ

### 3.1. Как добавить сущность, ошибку или порт в `Domain`
1. **Сущности и Value Objects:** добавляйте `Sendable` `struct`/`enum` в `Domain/Entities/` или `Domain/ValueObjects/`. Для межмодульных структур всегда объявляйте явный `package init(...)`.
2. **Типизированные ошибки:** используйте `enum` в `Domain/Errors/`, реализующий `LocalizedError`, `Sendable` и `DomainErrorDescribable` (`UserFacingErrorCategory`). Движок никогда не формирует локализованные строки — маппинг живёт в `DesignSystem` (`AppStrings`).
3. **Контракты (`Domain/Contracts/` — правило `YAGNI`):** добавляйте протокол только при наличии реальной внешней границы I/O или минимум двух независимых реализаций (боевой и альтернативной/тестовой). Однореализационные внутренние сервисы инжектируются конкретным `package`-типом.

### 3.2. Как добавить сервис, инструмент или координатор в `Engine*`
1. Реализуйте тип в профильном таргете (`EngineRuntime`, `EngineSandbox`, `EngineContext`, `PlatformServices`) как `nonisolated` (`actor` или `Sendable` с `MutexBox` / `CoalescingGate`).
2. **Никакого `SwiftUI`, `PresentationState`, `DesignSystem`, `MainActor.run` и `Bundle.main`** (для ресурсов пакета — только `Bundle.module`).
3. События для UI публикуйте через `AgentEventBus` в единый `RuntimeDomainEvent`. Пользовательские диагностики кодируйте типизированно (`RuntimeDiagnosticCode`).
4. При добавлении нового инструмента агента регистрируйте его в `AgentToolDispatcher` с валидацией путей через `PathCanonicalizer` / `WorkspaceAuthority` и инвалидацией `ToolOutputReadCacheStore` при мутации файлов.

### 3.3. Как добавить стор, экшен или порт в `PresentationState`
1. Для нового домена состояния создайте `@Observable` `@MainActor` стор (или под-агрегат по образцу `OrchestrationSubStates`) без импортов `SwiftUI`/`Engine*`.
2. Операции в движок описывайте структурой-свидетелем `package struct <Feature>ActionPort: Sendable` с `package init(...)` и замыканиями `@Sendable`.
3. Кросс-сторовые пользовательские намерения добавляйте кейсом в `WorkbenchAction` и обрабатывайте централизованно в `WorkbenchEventDispatcher`.
4. Чистые расчёты/сортировки/проекции выносите из SwiftUI `View` в `PresentationState/Projections/`.

### 3.4. Как добавить экран, контрол или модалку в `Feature*` и `DesignSystem`
1. **Zero-Hardcode в `DesignSystem`:** любые новые цвета добавляйте в 24-слотовую `ThemePalette` (`LightTheme` + `WarmGraphiteTheme`), иконки — в `AppSymbols`, идентификаторы тестов — в `AppAccessibilityIDs`, тексты — в `AppStrings` + `Localizable.xcstrings` со 100% EN/RU паритетом.
2. **Актуальные примитивы UI:** для кнопок используйте стандартный SwiftUI `Button` с `.buttonStyle(.ds(...))` (`DSButtonStyle`, формы `.bare` и `.pill` — никаких `.bordered`/`.borderedProminent`); для всплывающих окон — `DSPopoverContainer` (`.nativeGlass`, `.floatingGlass`, `.floatingCapsule`); для модалок — `DSModalFrame` через `ModalRouter`.
3. **Изоляция `Feature*`:** виджеты читают сторы из `@Environment`, не импортируют соседние `Feature*` (композиция слотов делается дженерик-параметром `View`, как в `PromptComposerWidget` и `BrowserTakeoverModalWidget`, и склеивается в `AppComposition`).

### 3.5. Как подключить всё в `AppComposition`
1. Инстанцируйте фоновый сервис в `RuntimeServiceGraph` (с нулевым синхронным I/O и Keychain в `init()` на `Frame 0` — прогрев выполняется в `bootstrap()`).
2. Реализуйте боевой `*ActionPort` в `Live*Ports*.swift`, **обязательно** вынося любой дисковый, Git, Keychain или AST/Context вызов в явную `@concurrent` функцию (`LivePorts+*Execution.swift`), чтобы не блокировать `@MainActor`.
3. Подключите новый слот или модальный маршрут в `WorkbenchRootView` / `WorkbenchModalHostModifier`. Никогда не выставляйте `package`-типы в `public` сигнатуры `AppComposition`.

---

## 4. Стандарты Swift 6.4, конкурентности и строгой памяти (`SE-0458` / `SE-0461`)

- **Флаги компилятора (`Package.swift`):** `ExistentialAny` (`any Protocol` обязателен), `InternalImportsByDefault` (`package import` только при реэкспорте в `package`-сигнатуре), `NonisolatedNonsendingByDefault` (`SE-0461`), `.strictMemorySafety()` (`SE-0458`), `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES` в `Verify`/`Release`.
- **Локализация `unsafe` (`SE-0458`):** ставьте `unsafe` строго на минимальный C/POSIX/буферный вызов внутри замыкания (`withUnsafeBytes`, `Darwin.lstat`), никогда не оборачивая внешний безопасный метод.
- **Примитивы конкурентности:** используйте `MutexBox` (обёртка над `~Copyable` `Synchronization.Mutex`) и `CoalescingGate` (Single-Flight с кооперативной отменой) из `CommonFoundation`. Запрещены `NSLock`, `os_unfair_lock`, `DispatchSemaphore`, `DispatchQueue.main/global`, `Task.sleep(nanoseconds:)`, `Combine`, `@preconcurrency import`, `ObservableObject`/`@Published`/`@StateObject`/`AnyView`. Никогда не держите `Mutex` поверх `await`, IPC (`SecItem` в `MacOSKeychainService` идёт через выделенную serial queue) или дренажа пайпов (`SandboxProcessRunner`).
- **Потолки компактности и Zero-Bypass Policy:**
  - Файл `<= 500` строк (`AppRootView <= 60`), `function_body_length <= 55`, `closure_body_length <= 45`, `cyclomatic_complexity <= 10`, `function_parameter_count <= 5` (группируйте в `*Request`/`*Context`), `nesting` тип `<= 2` / func `<= 3`, `large_tuple <= 3`, `0` force-unwrap/try/cast, `0` магических чисел вне `*Tokens`/`*Constants`/`Tests`.
  - В `App/` и `Sources/` жёстко заблокированы `// periphery:ignore` и обходы `// swiftlint:disable` для правил качества (`scripts/kit_audit_engine.py`). Мёртвый код удаляется, а не глушится; в `.periphery.yml` удерживаются только справочные каталоги `DesignSystem` (`Tokens`, `Localization`, `Accessibility`).
  - Каноническая 4-строчная шапка (`ABOUTME`/`ROLE`/`BOUNDARIES`/`CONTEXT`) без временных меток и без путей `.context/...` в `CONTEXT:`.

### Проверенные подводные камни SwiftPM и Swift 6.4

| Подводный камень | Каноническое решение в `AgenticFactoryKit` |
| :--- | :--- |
| **Ресурсы в SPM (`xcstrings`, промпты, JSON)** | Всегда `Bundle.module` (`LanguageManager`, `BundledSystemHarnessDatasetLoader`, `BundledTechStackCatalogLoader`); `Bundle.main` в пакете запрещён. |
| **Синтезированный `init` у `package struct` имеет уровень `internal`** | Для всех межмодульных структур в `Domain` и `PresentationState` явно объявляйте `package init(...)`. |
| **`WKWebView` внутри `nonisolated` `EngineSandbox`** | Помечайте `@MainActor` точечно только `BrowserSessionRegistry` и `HardenedWebViewSessionController`, сохраняя остальной `EngineSandbox` фоновым. |
| **Наследование `@MainActor` в `SE-0461`** | Обычные `nonisolated async` функции, вызванные с `@MainActor`, не переходят на фоновый пул — выносите I/O в явные `@concurrent` хелперы. |
| **Потеря темы/локали в модалках и `NSPanel`** | Централизуйте модалки и эскалации в `WorkbenchModalHostModifier` с пробросом `ThemePalette` и `LanguageManager` через `@Environment`. |

---

## 5. Сводка Zero-Trust безопасности и квот ресурсов

```mermaid
flowchart LR
    Caller["RunCommandToolExecutor\n/ MCPSandboxStdioTransport"]
    Lexer["ShellCommandLexer\n+ ShellCommandRiskAnalyzer\n(O(N) AST + unwrapping <= 8)"]
    Gate["CommandPermissionExecutionGate\n+ StatelessCommandSafetyClassifier [DEC]"]
    Shadow["ShadowWorkspaceDryRunService\n(APFS CoW clone + diff review)"]
    Router["SandboxTierRouter\n(autoHybrid | seatbeltOnly | preferMicroVM)"]

    subgraph Tiers["Двухуровневое исполнение и Браузер"]
        T1["Tier 1: SeatbeltSandboxRuntime\nSeatbeltProfileBuilder (Deny-Default SBPL)\n+ CleanEnvironmentBuilder"]
        T2["Tier 2: AppleContainerSandboxRuntime\nWarmMicroVMContainerPool (Containerization)\nFail-Closed + квоты CPU/RAM"]
        BRW["BrowserSessionRegistry\nHardenedWebViewSessionController\n(Split-Horizon + IsolatedDOMSnapshotBridge)"]
    end

    subgraph Net["Сетевой периметр и Zero-Secret"]
        Proxy["SandboxEgressProxyService\n(Loopback HTTP/CONNECT + Auth)"]
        SSRF["PrivateIPRangeGuard (Post-DNS Anti-SSRF)\n+ EgressPolicyCoordinator\n(.allowForSession vs .allowForProject)"]
        ZSG["ZeroSecretGatewayService\n(Placeholder -> Keychain на хост-границе)"]
    end

    DLP["OutputDLPScrubber\n+ SecurityAuditLedgerStore (0o600 JSONL)\n+ SessionArtifactStore (карантин <=10MB)"]

    Caller --> Lexer --> Gate
    Gate -->|"риск мутации"| Shadow
    Gate --> Router
    Router --> T1 & T2
    T1 & T2 & BRW --> Proxy --> SSRF
    T1 & T2 --> ZSG
    T1 & T2 & BRW & Proxy & ZSG --> DLP
```

| Контур защиты | Ключевые компоненты | Жёсткий инвариант |
| :--- | :--- | :--- |
| **Файловые границы и Git** | `PathCanonicalizer`, `ProtectedPathPolicy`, `SafeGitCommandRunner`, `WorkspaceSnapshotService` | Канонизация симлинков (<= 40 хопов), запрет записи в `.git/hooks`/`.env`/ключи, прямой `/usr/bin/git` без shell-интерполяции, изоляция параллельных сессий в `git worktree` / APFS CoW. |
| **Классификация и Shadow Dry-Run** | `ShellCommandLexer`, `ShellCommandRiskAnalyzer`, `CommandPermissionExecutionGate`, `StatelessCommandSafetyClassifier`, `ShadowWorkspaceDryRunService` | Статический O(N)-разбор пайплайнов и обёрток (`env`/`xargs`/`zsh`), stateless-оценка `[DEC]` без истории чата (защита от prompt injection), спекулятивный прогон в APFS CoW-клоне с ревью диффа до применения. |
| **Двухуровневое исполнение** | `SandboxTierRouter`, `SeatbeltSandboxRuntime`, `AppleContainerSandboxRuntime`, `WarmMicroVMContainerPool`, `CleanEnvironmentBuilder` | Tier 1: Deny-Default SBPL + стерильный ENV (0 проброса переменных окружения родительского процесса). Tier 2: нативный Linux-контейнер (`Containerization` + Kata kernel SHA-256) с квотами CPU/RAM и **fail-closed** без тихого отката в Seatbelt. |
| **Сеть, SSRF и Zero-Secret** | `SandboxEgressProxyService`, `PrivateIPRangeGuard`, `EgressPolicyCoordinator`, `ZeroSecretGatewayService` | Loopback HTTP/CONNECT прокси с per-session авторизацией, post-DNS блокировкой RFC1918/loopback/IPv6-transition CIDR, разделением `.allowForSession` (RAM) vs `.allowForProject` (диск) и подстановкой секретов из `Keychain` на хост-шлюзе по placeholder-токенам без утечки в ENV. |
| **DLP, Карантин и Аудит** | `OutputDLPScrubber`, `SessionArtifactStore`, `SecurityAuditLedgerStore` | Вырезание секретов из `stdout`/`stderr`/MCP/DOM; карантин загрузок строго `0o700`/`0o600` (<= 10 MB, 0 записей в `~/Downloads`); append-only журнал аудита `0o600` без сырых секретов. |
| **Изолированный браузер `[SA-4]`** | `BrowserSessionRegistry`, `BrowserSplitHorizonPolicy`, `HardenedWebViewSessionController`, `IsolatedDOMSnapshotBridge`, `QuarantinedWebDownloadHandler` | Эфемерный `nonPersistent` `WKWebView`, полный сброс `WKWebsiteDataStore` при смене горизонта (External vs Local Dev), санитизация DOM в изолированном `WKContentWorld`, HITL-перехват. |
| **MCP и Квоты RAM/LRU** | `MCPSessionPool`, `MCPToolSchemaAdapter`, `BranchPromptCacheCoordinator`, `ToolOutputReadCacheStore` | SHA-256 пиннинг схем MCP-тулов (защита от rug-pull), loopback SSRF-гвард (`LoopbackOnlyGuardURLProtocol`), LRU-квоты ветвей кэша, read-кэша, пулов MCP и тёплых `MicroVM`-контейнеров. |

---

## 6. Шестиконтурный гейт качества (`make verify`) и инструменты разработки

### Режимы Xcode и переменные окружения
- **`AgenticFactoryApp` (`Debug`):** быстрый запуск `Cmd+R` (`0 мс` script phase, `MCP_COOP_DISABLE_KEYCHAIN=1` -> `InMemoryKeychainStore`), `Cmd+U` гоняет `10` тест-таргетов. Для изолированных прогонов поддерживается `MCP_COOP_PROFILE_ROOT=<dir>`.
- **`AgenticFactoryApp-Verify` (`Verify`):** строгий гейт прямо в Xcode (`SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`).
- **`AgenticFactoryApp-Release` (`Release`):** `-O`, Dead Code Stripping, боевой `Keychain`, установка в `/Applications/MCP COOP.app`.

### Команды `Makefile` и скрипты (`scripts/`)

| Команда `Makefile` | Скрипт | Назначение |
| :--- | :--- | :--- |
| `make prep MODULE=<Target>` | `scripts/kit-dev-tools.py` | Компактные `package`/`public` сигнатуры, TOC и шпаргалка токенов `DesignSystem` перед правкой. |
| `make format` | `scripts/kit-dev-tools.py` | Автоформатирование `App/` + `Sources/` + `Tests/` через `SwiftFormat` (Swift 6.4). |
| `make audit` | `scripts/kit-dev-tools.py` + `scripts/kit_audit_engine.py` | Быстрый аудит (~2 с): `<= 500L`, `ABOUTME`, DAG-импорты, Zero-Bypass, EN/RU `xcstrings`, `PMD CPD`. |
| `make deadcode` | `scripts/kit-dev-tools.py` | Полнографовый поиск неиспользуемого кода и лишних импортов (`Periphery --strict` + `SwiftLint` Analyze). |
| `make verify` | `scripts/kit-dev-tools.py` | **Обязательный 6-контурный финальный гейт:** `audit` + `.context/` (12 контуров) + `SwiftFormat --lint` + `SwiftLint --strict` + `swift test` (10 таргетов) + `xcodebuild` (0 warnings, `SE-0458`) + `Periphery --strict`. |
| `make ship` / `make ship-open` | `scripts/install-release.sh` | Полный `make verify` + сборка `Release` и установка `/Applications/MCP COOP.app`. |

### Синхронизация графа знаний `.context/` (`01 -> 02 -> 03`)
Любое добавление, перемещение, удаление файлов или смена контрактов/флоу завершается детерминированным пайплайном:
```bash
python3 scripts/01-context-scan.py
python3 scripts/02-context-sync.py            # --prune при удалении устаревшего модуля
python3 scripts/03-context-check.py --strict  # 12 контуров SCHEMA.md v3.0: errors=0 | warnings=0
```
Быстрый цикл при разработке (2–6 с): `swift build --package-path Packages/AgenticFactoryKit --build-tests -Xswiftc -continue-building-after-errors` -> `swift test --package-path Packages/AgenticFactoryKit --filter <Suite>` -> `make format && make audit && swiftlint --strict --quiet`, и один финальный `make verify` перед сдачей.

---

## 7. Карта навигации по графу знаний `.context/`

Начинайте с [.context/index.md](../.context/index.md) или `query_context`, затем углубляйтесь по веткам:

- **Системы (`Level 1`):** `sys-foundation` (`Domain`, `CommonFoundation`), `sys-engine` (`SystemHarness`, `PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime`), `sys-presentation` (`PresentationState`, `DesignSystem`), `sys-features` (`7` `Feature*`), `sys-app` (`App`, `AppComposition`, сквозные workflows).
- **Контракты (`con-*`):**
  - *Движок и безопасность:* `con-llm-streaming-and-decisions-wire`, `con-five-contour-kv-caching-and-telemetry`, `con-system-harness-and-subagent-squad`, `con-mcp-connectors-and-progressive-disclosure`, `con-slash-commands-and-at-mentions`, `con-session-ledger-and-quarantine-storage`, `con-zero-trust-sandbox-and-egress-guard`, `con-hardened-browser-split-horizon`, `con-context-graph-v3`.
  - *UI и пульты управления:* `con-sidebar-projects-and-conversations`, `con-group-chat-timeline-and-operations`, `con-pipeline-mission-control`, `con-harness-control-deck`, `con-context-graph-mission-map`, `con-telemetry-observatory`, `con-trailing-sidebar-diagnostics-and-changes`.
- **Потоки исполнения (`flow-*`):** `flow-hexagonal-bootstrap-and-event-projection`, `flow-cognitive-turn-and-subagent-execution`, `flow-command-permission-shadow-and-sandbox`, `flow-context-progressive-retrieval`, `flow-interactive-slash-modes-and-learning`, `flow-group-chat-timeline-and-undo`, `flow-sidebar-catalog-and-project-settings`, `flow-pipeline-mission-control-and-cascade-stop`, `flow-harness-control-deck-and-mcp-configuration`, `flow-telemetry-observatory-and-quota-pipeline`, `flow-trailing-sidebar-logs-changes-and-artifacts`, `flow-live-browser-handoff-and-navigation`.
- **Архитектурные решения (`dec-*`):** `dec-2026-11-17-modular-kit-architecture`, `dec-2026-11-17-runtime-sandbox-security`, `dec-2026-11-17-ui-state-design-system`.
