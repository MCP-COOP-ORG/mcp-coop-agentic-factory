# Мастер-спецификация архитектуры `MCP COOP` (`AgenticFactoryKit` v2.0 — Post-Audit Hardening)

> **Документ:** Master System Design & Architecture Specification (SDD)
> **Продукт:** **`MCP COOP`** (`MCP COOP.app`, `org.mcp-coop-1.mcp-coop`)
> **Пакет и сборочное ядро:** `AgenticFactoryKit` (`App` + `17` модульных таргетов `Sources/` + `10` изолированных таргетов `Tests/`)
> **Технологический стек:** macOS 26.0+, Swift 6.4 (`SwiftLanguageMode.v6`), `.strictMemorySafety()` (`SE-0458`), `NonisolatedNonsendingByDefault` (`SE-0461`), `InternalImportsByDefault` (`SE-0409`), `ExistentialAny`, SwiftUI + `@Observable` + точечные AppKit/WebKit капсулы, `Swift Testing`
> **Актуальный статус верификации (`make verify`):** `6 / 6 PASS` (`673` Swift-файлов `<= 500L`, `612` тестов в `145` сьютах, `0` предупреждений компилятора, `0` находок `Periphery --strict`, `86` узла графа `.context/` с `errors=0 | warnings=0`)
> **Дата актуализации:** `2026-11-30`

---

## 1. Назначение и архитектурная философия проекта

**`MCP COOP`** — нативная десктопная агентная среда разработки (Agentic IDE & Harness Orchestrator) для macOS, спроектированная для безопасного автономного и кооперативного выполнения инженерных задач отрядом ИИ-агентов (`[MA]` Main Agent и специализированные субагенты `[SA-1..N]`) поверх реальных Git-репозиториев, локальных терминалов, протокола `Model Context Protocol (MCP)`, живого графа архитектурного контекста `.context/` и многоуровневой Zero-Trust песочницы (`macOS Seatbelt SBPL` + `Apple Containerization Linux Micro-VM` + `APFS Copy-on-Write Shadow Dry-Run` + `Split-Horizon WKWebView`).

В отличие от монолитных Electron-оболочек или классических шаблонов Xcode, где бизнес-логика и UI смешиваются на главном потоке, архитектура `MCP COOP` опирается на **пять жёстких инженерных аксиом**, проверяемых компилятором Swift 6.4 и автоматическим 6-контурным гейтом:

1. **Гибрид «Ультра-тонкий `App` + Единый Multi-Target SPM-пакет (`package` access)»:** исполняемый таргет `App/` (~75 строк суммарно на 3 файла) отвечает только за точку входа `@main`, габариты окна и хук корректного завершения `NSApplicationDelegate.applicationShouldTerminate -> .terminateLater` с асинхронным `AppEnvironmentContainer.shutdown()`. Вся доменная модель, фоновый рантайм, песочница, дизайн-система и экранные фичи изолированы в `17` таргетах локального пакета `Packages/AgenticFactoryKit` и общаются через модификатор видимости `package` (`0` `public`-объявлений за пределами узкого фасада `AppComposition`).
2. **Асимметричная акторная изоляция без «MainActor Creep» (`SE-0461`):** фундамент и весь агентный бэкенд (`CommonFoundation`, `Domain`, `SystemHarness`, `PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime`) компилируются в режиме `nonisolated` по умолчанию, тогда как реактивные сторы, дизайн-система и виджеты (`PresentationState`, `DesignSystem`, `Feature*`, `AppComposition`) имеют `.defaultIsolation(MainActor.self)`. Любой дисковый, Git, Keychain или AST-вызов из `AppComposition` обязан прыгать с `@MainActor` в фоновый пул через явные `@concurrent` функции.
3. **Абсолютная развязка `UI <-> Engine` через реактивный мост `PresentationState`:** ни один экранный виджет `Feature*` не импортирует `Engine*` или `PlatformServices`, а также не импортирует соседние `Feature*` по горизонтали. Взаимодействие слоёв идёт строго через чистые структуры `Domain`, типизированные структуры-свидетели `*ActionPort` (`Struct Witnesses`), единый диспетчер намерений `WorkbenchEventDispatcher` и неизолированную шину доменных событий `AgentEventBus`.
4. **Строгая капсуляция сторонних SDK (`SE-0409 InternalImportsByDefault`):** внешние зависимости никогда не протекают в межмодульные сигнатуры — `MCP` (`swift-sdk`) заперт внутри `EngineRuntime`, `Containerization` — внутри `EngineSandbox`, `SwiftTerm` — внутри `FeatureTerminal`, `STTextView` — внутри `FeatureSourceControl`.
5. **Слотовый UI-конструктор (`WorkbenchShell`) и Zero-Hardcode дисциплина:** `100%` палитр (`ThemePalette`, `24` семантических слота), метрик (`DSSpacing`, `DSRadius`, `DSTypography`), иконок (`AppSymbols`) и двуязычных строк EN/RU (`Localizable.xcstrings`, `1069` ключей через `Bundle.module`) централизованы в `DesignSystem`. Каждый `.swift`-файл удерживается в потолке `<= 500` строк (`function_body_length <= 55`, `0` `// periphery:ignore`).

---

## 2. Макро-топология и полный ациклический граф модулей (`DAG`)

Система организована в **5 радиальных архитектурных уровней** (от чистого фундамента внизу до композиционного корня наверху). После рефакторинга Волны 3 граф зависимостей `Package.swift` полностью очищен от мёртвых и неявных транзитивных рёбер (удалена ложная связь `EngineRuntime -> PlatformServices`, явно зафиксирована связь `PresentationState -> CommonFoundation`).

```mermaid
flowchart TD
    subgraph L5["Уровень 5: Точка входа и Composition Root (@MainActor + @concurrent)"]
        App["App (MCP COOP.app)\nAgenticFactoryApp, AppRootView,\nAppBootstrapper"]
        AC["AppComposition\nAppEnvironmentContainer, RuntimeServiceGraph,\nLive*Ports, RuntimeEventStreamBinder,\nWorkbenchRootView, WorkbenchModalHost"]
    end

    subgraph L4["Уровень 4: Автономные функциональные виджеты (@MainActor, 0 горизонтальных связей)"]
        FProj["FeatureProjects\nДерево проектов и сессий"]
        FOrch["FeatureOrchestration\nPipeline, Harness, Context, Telemetry"]
        FChat["FeatureChat\nЛента диалога, конвейер очереди, композер"]
        FTerm["FeatureTerminal\nPTY-терминал"]
        FSC["FeatureSourceControl\nGit-изменения, ветки, Diff, Shadow Review"]
        FDiag["FeatureDiagnostics\nЛоги, карантин артефактов, Live Browser"]
        FSet["FeatureSettings\nЕдиная модалка настроек и каталогов"]
    end

    subgraph SDK_UI["Изолированные UI SDK (internal import)"]
        SDK_Term["SwiftTerm"]
        SDK_Text["STTextView"]
    end

    subgraph L3["Уровень 3: Реактивный стейт и Дизайн-система (@MainActor)"]
        PS["PresentationState\nAppWorkspaceContext (SSOT),\nWorkbenchEventDispatcher,\n8 @Observable сторов + SubStates"]
        DS["DesignSystem\nThemePalette (24 слота), AppSymbols,\nLocalizable.xcstrings (EN/RU),\nPrimitives, Patterns, WorkbenchShell"]
    end

    subgraph L2["Уровень 2: Фоновое агентное ядро и Песочница (nonisolated, 0% SwiftUI)"]
        ERun["EngineRuntime\nAgentKernel, RuntimeTurnOrchestrator,\n[THK]⇄[DEC]→[EXC], Tools, Caching,\nHarness, Slash/@Mentions, MCP Pool"]
        ECtx["EngineContext\nContextGraphScanner, Validator,\nSwiftAST, TechStack, ObsidianBridge"]
        ESbx["EngineSandbox\nPathCanonicalizer, Seatbelt, MicroVM,\nBrowserSandbox, EgressProxy,\nZeroSecretGateway, JSONL Stores"]
        Plat["PlatformServices\nMacOSKeychainService,\nSpeechAnalyzerService,\nWorkspaceSystemService"]
        SHar["SystemHarness\nВстроенные Markdown-промпты,\nтопологии ролей [MA]/[SA-k]"]
    end

    subgraph SDK_ENG["Изолированные Engine SDK (internal import)"]
        SDK_MCP["MCP (swift-sdk)"]
        SDK_VM["Apple Containerization"]
    end

    subgraph L1["Уровень 1: Фундамент и Чистый Домен (nonisolated, только Foundation)"]
        Dom["Domain\nСущности, Value Objects,\nТипизированные ошибки, Контракты"]
        CFnd["CommonFoundation\nMutexBox, AtomicCounter, CoalescingGate,\nSHA256Digest, MetricFormatters"]
    end

    App --> AC

    AC --> FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet
    AC --> PS & DS
    AC --> ERun & ECtx & ESbx & Plat & SHar
    AC --> Dom & CFnd

    FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet --> PS
    FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet --> DS
    FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet --> Dom

    FTerm -.->|"internal import"| SDK_Term
    FSC -.->|"internal import"| SDK_Text

    PS --> Dom
    PS --> CFnd
    DS --> Dom

    ERun --> ECtx
    ERun --> ESbx
    ERun --> SHar
    ERun --> Dom
    ERun --> CFnd
    ERun -.->|"internal import"| SDK_MCP

    ECtx --> Dom & CFnd
    ESbx --> Dom & CFnd
    ESbx -.->|"internal import"| SDK_VM
    Plat --> Dom
    SHar --> Dom

    Dom --> CFnd
```

> [!IMPORTANT]
> **Ключевое следствие `DAG` для скорости сборки и надёжности:** ветка `Engine*` (`L2`) и ветка `DesignSystem + PresentationState + Feature*` (`L3–L4`) сходятся **исключительно внизу на чистом `Domain` и вверху в `AppComposition`**. Правка в `AgentKernel` или `WarmMicroVMContainerPool` пересобирает `0` UI-виджетов, а `#Preview` любого экрана запускается мгновенно на in-memory `.previewMock()` сторах без старта песочницы, Keychain и MCP-процессов.

---

## 3. Полный реестр сборочных модулей (`App` + `17` SPM-таргетов)

| Слой | Модуль | Изоляция | Зависимости (`Package.swift`) | Архитектурная роль и жёсткие границы |
| :--- | :--- | :---: | :--- | :--- |
| **Entry** | `App` (`MCP COOP`) | `@MainActor` | `AgenticFactoryKit` (`AppComposition`) | Точка входа `@main`, окно `1200×760`, меню `WorkbenchSidebarCommands` и хук `NSApplicationDelegate.applicationShouldTerminate -> .terminateLater -> environment.shutdown()`. |
| **L1** | `CommonFoundation` | `nonisolated` | `Foundation`, `Synchronization`, `CryptoKit` | Базовые примитивы без бизнес-специфики: `MutexBox`, `AtomicCounter`, `CoalescingGate`, `SHA256Digest`, `MetricFormatters`. |
| **L1** | `Domain` | `nonisolated` | `CommonFoundation` | Чистые `Sendable`-сущности, Value Objects, доменные ошибки (`DomainErrorDescribable`) и протоколы внешних адаптеров (`0%` UI/I/O). |
| **L2** | `SystemHarness` | `nonisolated` | `Domain` (+ `Resources/Dataset`) | Загрузчик и компилятор встроенных системных инструкций, когнитивных маршрутов и паспортов отряда `[MA]` / `[SA-1..N]` через `Bundle.module`. |
| **L2** | `PlatformServices` | `nonisolated` + `@MainActor` | `Domain` (`Security`, `Speech`, `AppKit`) | Тонкие адаптеры macOS: `MacOSKeychainService` (`InMemoryKeychainStore` для тестов), `SpeechAnalyzerService` (диктовка), `WorkspaceSystemService` (Finder, IDE, панели). |
| **L2** | `EngineSandbox` | `nonisolated` (кроме `WKWebView`) | `Domain`, `CommonFoundation`, `Containerization` | Периметр Zero-Trust: `PathCanonicalizer`, `SeatbeltSandboxRuntime`, `AppleContainerSandboxRuntime` (`WarmMicroVMContainerPool`), `ShadowWorkspaceDryRunService`, `SandboxEgressProxyService`, `ZeroSecretGatewayService`, `BrowserSessionRegistry`, `AgentEventBus` и `JSONL`-хранилища. |
| **L2** | `EngineContext` | `nonisolated` | `Domain`, `CommonFoundation` (+ `TechStack/Resources`) | Парсер и 7-контурный валидатор графа `.context/`, оценка бюджета токенов, лексический сканер `SwiftAST`, детектор стека и мост `ObsidianGraphBridgeService`. |
| **L2** | `EngineRuntime` | `nonisolated` | `Domain`, `CommonFoundation`, `SystemHarness`, `EngineSandbox`, `EngineContext`, `MCP` | Исполнительное ядро: актор `AgentKernel`, `RuntimeTurnOrchestrator`, `SessionCatalogService`, `SessionLifecycleCoordinator`, раннеры `ReAct` и `[THK]⇄[DEC]→[EXC]`, `10+` тулов, `MCPSessionPool`, 5-контурный кэш, парсеры `/`-команд и `@`-упоминаний. |
| **L3** | `PresentationState` | `@MainActor` | `Domain`, `CommonFoundation` | Реактивный мост состояния: `AppWorkspaceContext` (SSOT), `WorkbenchEventDispatcher` (редьюсер и роутер намерений), `ModalRouter` и `8` `@Observable`-сторов со `Struct Witness` портами `*ActionPort`. |
| **L3** | `DesignSystem` | `@MainActor` | `Domain` (+ `Localizable.xcstrings`) | Визуальный язык и локализация: `ThemePalette` (`LightTheme`, `WarmGraphiteTheme`), шкалы `DS*`, `AppSymbols`, `AppStrings` + `LanguageManager`, `AppAccessibilityIDs`, `.plain`-примитивы, `WorkbenchShell` и витрина `DesignSystemGalleryView`. |
| **L4** | `FeatureProjects` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Дерево проектов и диалогов (закреплённые, активные, архивные, поиск, переименование, промоушен `Scratch -> Project`). |
| **L4** | `FeatureOrchestration` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Четыре центральных пульта управления: `Pipeline` (слоты моделей и сетка субагентов), `Harness & MCP`, интерактивная карта `Context Graph` и 3-зонная обсерватория `Telemetry`. |
| **L4** | `FeatureChat` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Групповой таймлайн чата (`[MA]` + `[SA-k]`), конвейерная очередь промптов (`Steer`/`Pause`/`Retry`), карточки `/grill-me`, `/plan`, `/learn`, Undo-чекпоинты и изолированный `PromptComposerWidget` с палитрами `/` и `@`. |
| **L4** | `FeatureTerminal` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem`, `SwiftTerm` | Встроенный эмулятор PTY-терминала с пулом живых сессий `TerminalSessionPool` и синхронизацией рабочей директории и палитры темы. |
| **L4** | `FeatureSourceControl` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem`, `STTextView` | Инспектор Git-изменений, селектор режима изоляции (`Direct Checkout` vs `Isolated Worktree/CoW`), переключение веток, коммит/пуш, `MultiFileDiffViewerModalWidget` и ревью `ShadowDryRunReviewModalWidget`. |
| **L4** | `FeatureDiagnostics` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Лента рантайм-логов и аудита безопасности, инспектор карантинных артефактов и модальное окно перехвата управления браузером `BrowserTakeoverModalWidget`. |
| **L4** | `FeatureSettings` | `@MainActor` | `Domain`, `PresentationState`, `DesignSystem` | Единое модальное окно настроек: профиль, тема/язык, каталог LLM-моделей и API-ключей, MCP-коннекторы, квоты `Micro-VM`, `Zero-Secret` и политики проекта. |
| **L5** | `AppComposition` | `@MainActor` + `@concurrent` | Все `16` внутренних модулей пакета | Единственный `public`-фасад для `App/`: сборка `RuntimeServiceGraph`, боевые адаптеры `Live*Ports` с выносом I/O в `@concurrent`, `RuntimeEventStreamBinder`, `WorkbenchRootView` и `WorkbenchModalHostModifier`. |

Параллельно с `17` продуктовыми таргетами пакет включает **`10` автономных тест-таргетов `Swift Testing`** (`CommonFoundationTests`, `DomainTests`, `PlatformServicesTests`, `EngineSandboxTests`, `EngineContextTests`, `EngineRuntimeTests`, `PresentationStateTests`, `DesignSystemTests`, `AppCompositionTests`, `FeaturesTests`), выполняющих **`612` тестов без запуска `.app` (`0 TEST_HOST`)**.

---

## 4. Доменная модель (`Domain`): иерархия сущностей, Value Objects и контрактов

Модуль `Domain` — смысловое ядро `AgenticFactoryKit`, свободное от фреймворков UI и платформенного I/O. Все типы в `Domain` неизменяемы либо обладают чистой value-семантикой (`struct`/`enum`), конформят `Sendable` и группируются в **6 предметных кластеров**:

```mermaid
flowchart LR
    subgraph C1["1. Сессия и Рабочая область"]
        WA["WorkspaceAuthority\n(scratch | project,\nisolationMode, trust)"]
        ASM["AgentSessionManifest\n(sessionID, projectID, authority,\nworkspaceSnapshot, logsClearedAt)"]
        PRC["ProjectResourceConfig\n(rootPath, capabilities, isTrusted,\nallowedNetworkDomains,\nprojectSecurityPolicy)"]
        ASE["AgentSessionEvent\n(append-only JSONL ledger:\nprompt, response, tool, hook,\nfileChanged, compaction)"]
    end

    subgraph C2["2. Диалог, Конвейер и Когнитивный цикл"]
        CM["ConversationMessage &\nConversationAgentStepItem"]
        QPI["QueuedPromptItem &\nConversationTurnErrorInfo"]
        COG["AgentModelModuleKind\n([THK] thinking | [DEC] decision |\n[EXC] execution)"]
        ACT["AgentActorTag\n([MA] mainAgent | [SA-k] subAgent)"]
        SLM["SubagentLifecycleState &\nSubagentWorkingContextSnapshot"]
    end

    subgraph C3["3. LLM, Кэш и Телеметрия"]
        MOD["LLMModelCatalogConfiguration &\nLLMModelDescriptor"]
        REQ["LLMChatRequest / StreamEvent /\nLLMDecisionsRequest"]
        TEL["AgentTelemetryStepRecord &\nAgentSessionTelemetrySnapshot &\nLLMProviderRateLimitSnapshot"]
    end

    subgraph C4["4. Харнесс, Слэш-команды, @Mentions и MCP"]
        HAR["HarnessCatalogSnapshot &\nHarnessEntityDescriptor\n(Rule, Skill, Hook, MCP)"]
        SLS["SlashCommandDescriptor &\nSlashCommandTokens\n(единый extractExplicitCommand)"]
        ATM["AtMentionCandidateDescriptor &\nAtMentionAttachment"]
        MCP["MCPServerSessionSnapshot &\nMCPUserEscalationRequest"]
    end

    subgraph C5["5. Граф контекста и Git-диффы"]
        CTX["ContextGraphSnapshot,\nNodeDescriptor, Edge, Issue"]
        AST["SwiftASTSymbolDescriptor"]
        DIF["AgentChangedFileItem,\nAgentChangeDirectoryTreeNode,\nAgentFileDiffDocument,\nAnchoredMyersDiff"]
    end

    subgraph C6["6. Zero-Trust Песочница и Браузер"]
        SBX["SandboxRoutingPolicy,\nSandboxTier, SandboxResourceQuota,\nShadowExecutionDelta"]
        PER["AgentLocalPermissionMode,\nCommandSafetyClassifierVerdict,\nAgentEscalationResolution\n(deny | once | session | project)"]
        AUD["SecurityAuditEvent &\nZeroSecretServiceBinding"]
        BRW["BrowserNetworkHorizonMode,\nBrowserHostFactsSnapshot,\nBrowserDOMSnapshot"]
    end

    PRC --> ASM
    WA --> ASM
    ASM --> ASE
    ACT --> ASE & CM & SLM & TEL
    COG --> MOD & TEL
    ASE --> CM
    HAR --> SLS & MCP
    CTX --> ATM
    DIF --> ATM
    PER --> SBX & MCP
```

### Граница контрактов `Domain/Contracts/` и принцип `YAGNI`
После аудита и рефакторинга Волны 3 в `Domain/Contracts/` оставлены **только реальные архитектурные порты ввода-вывода и межслойного полиморфизма**, где действительно существуют боевые и тестовые/альтернативные реализации:
- **Хранилища и ОС-интеграция:** `AppProfileStoring`, `ProjectConfigStoring`, `SessionEventStoring`, `SessionArtifactStoring`, `SessionTelemetryStoring`, `LLMKeychainStoring`, `MCPKeychainStoring`, `WorkspaceSystemIntegrating`, `SpeechTranscribing`.
- **Граница песочницы, Git и браузера:** `ScratchWorkspaceProviding`, `WorkspaceBoundaryValidating`, `WorkspaceSnapshotting`, `WorkspaceChangesScanning`, `WorkspaceFileDiffProviding`, `WorkspaceChangesReverting`, `SandboxExecuting`, `SandboxRuntimePort` (общий контракт для `SeatbeltSandboxRuntime` и `AppleContainerSandboxRuntime`), `AgentHookDispatching`, `HardenedWebViewSessionControlling`.
- **Рантайм агента, LLM и MCP:** `AgentToolExecuting` / `AgentToolDispatching`, `LLMStreamingClientProtocol`, `LLMDecisionsClientProtocol`, `MCPSessionPooling`, `MCPConnectorConfigWriting`, `MCPResourceAttaching`, `SystemHarnessProviding`, `HarnessLearningWriting`, `SessionContextCompacting`, `AtMentionContextResolving`, `WorkspaceHarnessScanning`, `WorkspaceContextGraphScanning`.
- *Удалены избыточные внутренние однореализационные протоколы без DI-роли (`AtMentionCatalogProviding`, `SlashCommandCatalogProviding`, а базовый `InspectorFileNamedItem` свёрнут напрямую в `InspectorRuntimeSyncableItem`).*

### Типизированный контур ошибок (`Domain/Errors/`)
Бэкенд никогда не оперирует локализованными строками UI: модули `Engine*` и `PlatformServices` выбрасывают строго типизированные `Sendable`-ошибки (`SandboxExecutionError`, `LLMRuntimeError`, `BrowserSandboxError`, `AgentToolValidationError`, `VoiceInputFailureReason`, `SystemHarnessDatasetLoaderError`), реализующие `DomainErrorDescribable` (`userFacingCategory: UserFacingErrorCategory` + `technicalErrorDetail`). Перевод категории ошибки на русский или английский язык происходит исключительно на границе представления через `AppStrings.domainErrorMessage(_:manager:)`.

---

## 5. Когнитивное ядро (`EngineRuntime`, `EngineContext`, `SystemHarness`)

Весь агентный рантайм работает вне главного потока (`nonisolated`) и управляется центральным актором **`AgentKernel`** в связке с неизолированным фасадом **`RuntimeTurnOrchestrator`**, единым каталогом **`SessionCatalogService`** и координатором жизненного цикла **`SessionLifecycleCoordinator`**.

```mermaid
flowchart TD
    Input["RuntimeTurnOrchestrator.executeTurn\n(Prompt, @Mentions, Attachments, Slash,\nHarnessCatalog, ContextGraph, ModelCatalog)"]
    HooksPre["HookPipelineDispatcher\n(SessionStart / UserPromptSubmit /\nPreToolUse / Stop)"]
    Kernel["actor AgentKernel\n(uninitialized -> bootstrappingSession ->\nready <-> executingTurn -> terminated)"]

    subgraph Runners["Когнитивные раннеры хода"]
        Graph["AgentCognitiveGraphRunner\nМаршрут [THK] ⇄ [DEC] → [EXC]\n+ CognitiveLoopForemanEvaluator"]
        ReAct["AgentReActLoopRunner\nКлассический цикл ReAct + Failover"]
    end

    subgraph LLM_Cache["LLM, Failover и 5-контурный Кэш"]
        Failover["LLMModelFailoverChainRunner &\nLLMRateLimitThrottleCoordinator"]
        SSE["URLSessionLLMStreamingClient (SSE) &\nURLSessionLLMDecisionsClient"]
        Cache["BranchPromptCacheCoordinator +\nCacheAwareContextCompactor +\nToolOutputReadCacheStore (SHA-256)"]
    end

    subgraph Tools_Squad["Диспетчер инструментов и Отряд субагентов"]
        Gate["CommandPermissionExecutionGate\n+ StatelessCommandSafetyClassifier [DEC]"]
        Disp["AgentToolDispatcher\n(read/write/edit_file, search_codebase,\nquery_context, run_command, browser_*,\nmcp_call, delegate_subagent)"]
        Squad["SubagentOrchestrationService +\nSubagentWorkingContextTracker\nПараллельный fan-out [SA-1..N]"]
        Cancel["AgentTurnCancellationRegistry\nГранулярный Stop [SA-k] и каскадный Stop [MA]"]
    end

    subgraph Storage_Bus["Персистентность и Шина событий"]
        JSONL["JSONLSessionEventStore (append-only)\n+ SessionBlobStore (>64 KB)\n+ JSONLTelemetryStore"]
        Bus["AgentEventBus (MutexBox)\nAsyncStream<RuntimeDomainEvent>"]
    end

    Input --> HooksPre --> Kernel
    Kernel --> Graph & ReAct
    Graph & ReAct --> Cache
    Graph & ReAct --> Failover --> SSE
    Graph & ReAct --> Disp
    Disp --> Gate
    Disp --> Squad
    Squad -->|"Рекурсивный изолированный срез"| Graph
    Cancel -.->|"Кооперативное прерывание"| Graph & ReAct & Squad
    Kernel --> JSONL
    Kernel & Graph & ReAct --> Bus
```

### Ключевые подсистемы исполнительного ядра
1. **Когнитивный граф `[THK] ⇄ [DEC] → [EXC]` (`AgentCognitiveGraphRunner` + `CognitiveNodeChainExecutor`):**
   - Ход разделяется по ролям моделей: слот **`[THK]` (`thinking`)** строит план и рассуждение, легковесный слот **`[DEC]` (`decision`)** через `DecisionsChainExecutor` оценивает ветвления, критерии остановки (`CognitiveLoopForemanEvaluator`) и безопасность неоднозначных shell-команд, а быстрый слот **`[EXC]` (`execution`)** выполняет вызовы инструментов и правки файлов.
   - При сетевом сбое, HTTP `429`/`5xx` или таймауте `LLMModelFailoverChainRunner` прозрачно переключается на следующую резервную модель в цепочке слота, сбрасывая незавершённый частичный стрим через событие `.partialStepReset(actorTag)`.
2. **Оркестрация отряда субагентов (`[MA]` и `[SA-1..N]`):**
   - Главный агент `[MA]` делегирует изолированные подзадачи профильным субагентам (`Explorer`, `Coder`, `Reviewer`, `Browser [SA-4]` и др.), описанным декларативными манифестами `SystemHarness`.
   - `SubagentOrchestrationService` поддерживает параллельный `TaskGroup` fan-out, ограничивает видимость графа `.context/` через `SubagentContextSlice` (`scopedContextNodeIDs`, `maxDepth`), а `AgentTurnCancellationRegistry` позволяет остановить отдельного субагента без обрыва родительского хода `[MA]` либо каскадно погасить весь отряд при остановке `[MA]`.
3. **Пятиконтурная экономия токенов и KV-кэша (`EngineRuntime/Caching/`):**
   - Стабильная префиксная раскладка системного промпта (`SystemHarnessPromptCompiler`), брейкпоинты кэша провайдеров (`LLMPromptCacheWirePolicy`), координатор ветвлений (`BranchPromptCacheCoordinator`), дедупликация повторного чтения неизменённых файлов по `SHA-256` (`ToolOutputReadCacheStore`), маскирующая компакция старых тул-выводов (`CacheAwareContextCompactor`) и Progressive Disclosure для `MCP`-схем (`MCPProgressiveDisclosureCompiler`).
4. **Индексатор контекста и AST (`EngineContext`):**
   - `WorkspaceContextGraphScanner` и `ContextGraphIntegrityValidator` индексируют живой граф `.context/`, вычисляют токен-вес узлов и проверяют целостность связей; при обращении агента к инструменту `query_context` в `AgentEventBus` публикуется эфемерный импульс `ContextGraphQueryPulseEvent`, подсвечивающий затронутые узлы на карте UI в реальном времени.

---

## 6. Многоуровневая Zero-Trust песочница (`EngineSandbox` + `PlatformServices`)

Ни одна команда оболочки, внешний хук, `MCP`-сервер или веб-страница не исполняются с бесконтрольными правами хост-процесса:

```mermaid
flowchart LR
    Tool["RunCommandToolExecutor /\nMCPSandboxStdioTransport /\nBrowserToolExecutors"]

    Lexer["ShellCommandLexer +\nShellCommandRiskAnalyzer\n(статический разбор AST команды)"]
    Perm["CommandPermissionExecutionGate\n(requestReview | default | turbo)"]
    Shadow["ShadowWorkspaceDryRunService\n(APFS clonefile CoW клон +\nдифф дельты до записи в проект)"]
    Router["SandboxTierRouter\n(autoHybrid | seatbeltOnly | preferMicroVM)"]

    subgraph Tiers["Изолированные среды исполнения"]
        SB["SeatbeltSandboxRuntime\nГенерация SBPL-профиля +\nsandbox-exec + зачистка ENV"]
        VM["AppleContainerSandboxRuntime\nWarmMicroVMContainerPool\n(LinuxContainer + VirtioFS + квоты CPU/RAM)"]
        WB["BrowserSessionRegistry\nHardenedWebViewSessionController\n(nonPersistent WKWebView,\nSplit-Horizon, DOM DLP)"]
    end

    subgraph NetGuard["Сетевой периметр и Защита секретов"]
        Proxy["SandboxEgressProxyService\nLoopback HTTP/CONNECT + per-session Auth\n+ withTaskCancellationHandler"]
        SSRF["PrivateIPRangeGuard\nPost-DNS блокировка RFC1918/Loopback/Link-Local"]
        Egress["EgressPolicyCoordinator\nAllowlist проекта + сессионные правила\n(.allowForSession vs .allowForProject)"]
        ZSG["ZeroSecretGatewayService\nПодстановка секретов Keychain на лету\nпо placeholder-токенам без утечки в ENV"]
    end

    Audit["OutputDLPScrubber +\nSecurityAuditLedgerStore\n(0o600 JSONL + живой стрим в UI)"]

    Tool --> Lexer --> Perm
    Perm -->|"Риск мутации"| Shadow
    Perm --> Router
    Router --> SB & VM
    Tool --> WB

    SB & VM & WB --> Proxy
    Proxy --> SSRF & Egress
    SB & VM --> ZSG
    SB & VM & WB & Proxy & ZSG --> Audit
```

### Инварианты безопасности периметра
- **Файловые границы и защита критичных путей (`PathCanonicalizer` + `ProtectedPathPolicy`):** канонизация симлинков через `realpath`/`lstat` пресекает выход за пределы `WorkspaceAuthority`, запрещает модификацию `.git/hooks`, `.env`, SSH/Keychain-ключей и переводит параллельные сессии одного репозитория в изолированные `Git Worktree` или `APFS Copy-on-Write` снапшоты (`WorkspaceSnapshotService`), если основной checkout занят.
- **Спекулятивный теневой прогон (`ShadowWorkspaceDryRunService`):** потенциально разрушительные команды сначала исполняются в мгновенном APFS CoW-клоне; пользователь видит точный файловый дифф в `ShadowDryRunReviewModalWidget` и атомарно применяет либо отбрасывает дельту.
- **Честное разделение `.allowForSession` и `.allowForProject` (`EgressPolicyCoordinator`):** исходящий трафик песочницы идёт через локальный `SandboxEgressProxyService` с проверкой `PrivateIPRangeGuard` (защита от DNS-rebinding и SSRF во внутреннюю сеть). Одобрение `.allowForSession` действует строго в памяти текущей сессии, и только явный выбор `.allowForProject` записывает домен в `ProjectResourceConfig` на диске.
- **Zero-Secret инъекция (`ZeroSecretGatewayService`):** дочерний процесс получает в переменных окружения только одноразовый сессионный placeholder-токен и локальный URL шлюза; реальный секрет из `Keychain` подставляется обратным прокси только при обращении к белому хосту назначения, а любой случайный вывод секрета в `stdout`/`stderr` или DOM вырезается `OutputDLPScrubber` с записью инцидента в `SecurityAuditLedgerStore`.

---

## 7. Однонаправленный поток состояния (`UDF / SSOT`) и Слотовый UI

Взаимодействие между интерфейсом (`Feature*`), реактивным слоем состояния (`PresentationState`), композиционным корнем (`AppComposition`) и фоновым ядром (`Engine*`) подчиняется **строгому однонаправленному циклу (Unidirectional Data Flow)**:

```mermaid
flowchart TD
    subgraph UI["Уровень 4: Слотовый каркас WorkbenchShell и 7 Feature-виджетов (@MainActor)"]
        Header["Header: WorkbenchHeaderBreadcrumbsView +\nКнопки Search / Settings"]
        Lead["Leading Slot: FeatureProjects\n(ProjectsCatalogWidget)"]
        Main["Center Main Slot: FeatureChat |\nFeatureOrchestration\n(Pipeline / Harness / Context / Telemetry)"]
        Bottom["Center Bottom Slot: FeatureChat\n(PromptComposer) | FeatureTerminal"]
        Trail["Trailing Slot: FeatureDiagnostics (Logs/Artifacts) |\nFeatureSourceControl (Changes)"]
        Modals["Modal Overlay: WorkbenchModalHostModifier\n(Settings, DiffViewer, ShadowReview,\nBrowserTakeover, FIFO Escalations)"]
    end

    subgraph State["Уровень 3: PresentationState (@MainActor, 0% I/O)"]
        Ctx["AppWorkspaceContext (SSOT)\nselectedProjectID, selectedSessionID,\nactiveActorTag, isMicroVMImageReady"]
        Disp["WorkbenchEventDispatcher\ndispatch(WorkbenchAction) &\nreduce(RuntimeDomainEvent)"]
        Stores["8 @Observable Сторов:\n• ProjectsStore\n• ChatSessionStore (+ Hydration Buffer & Queue)\n• PromptComposerStore (изоляция нажатий клавиш!)\n• OrchestrationStore (4 SubStates)\n• SourceControlStore\n• DiagnosticsStore\n• BrowserSessionStore\n• SettingsStore + ModalRouter"]
    end

    subgraph Comp["Уровень 5: AppComposition (@MainActor <-> @concurrent мост)"]
        Ports["Live*Ports (Struct Witnesses)\n+ @concurrent фоновые загрузчики/писатели"]
        Binder["RuntimeEventStreamBinder\nЕдиная подписка на AgentEventBus +\nкоординация переключения сессий"]
    end

    subgraph Core["Уровень 2: Headless Engine (nonisolated)"]
        Services["AgentKernel, RuntimeTurnOrchestrator,\nMCPSessionPool, EgressProxy,\nBrowserSessionRegistry, Stores"]
        EventBus["AgentEventBus\nAsyncStream<RuntimeDomainEvent>"]
    end

    UI -->|"1. Намерение (dispatch / intent)"| Disp & Stores
    Disp -->|"Синхронизация выбора"| Ctx & Stores
    Stores -->|"2. Вызов *ActionPort"| Ports
    Ports -->|"3. Прыжок в @concurrent (0 мс фриза UI)"| Services
    Services -->|"4. Публикация событий и дельт"| EventBus
    EventBus -->|"5. Поток RuntimeDomainEvent"| Binder
    Binder -->|"6. reduce(event) на @MainActor"| Disp
    Disp -->|"7. Точечная мутация сторов"| Stores
    Ctx & Stores -.->|"8. Гранулярная инвалидация @Observable"| UI
```

### Архитектурные решения реактивного слоя
1. **Изоляция графа зависимостей `SwiftUI AttributeGraph`:** посимвольный ввод текста, позиция курсора и палитры автодополнения `/` и `@` вынесены в отдельный `PromptComposerStore`. Нажатие клавиш в поле ввода **никогда не инвалидирует** тяжёлую ленту сообщений `ChatSessionStore` (`ChatAgentTurnBubbleView` и `ChatUserTurnBubbleView` дополнительно защищены `Equatable`).
2. **Единый контекст `AppWorkspaceContext` и `WorkbenchEventDispatcher`:** выбор сессии (`.selectSession`), каскадное удаление сессии (`.deleteSession`), смена активного агента (`.selectActor`), готовность образа Micro-VM (`.updateMicroVMImageReady`) и отправка промпта с явным `sessionID` (`.submitCurrentPrompt(sessionID:)`) маршрутизируются централизованно через `WorkbenchEventDispatcher`, исключая рассинхрон между сайдбаром, шапкой, чатом и пультами оркестрации.
3. **Когезивная декомпозиция `OrchestrationStore` (`OrchestrationSubStates`):** вместо плоского набора из `38` разнородных полей внутреннее состояние `OrchestrationStore` разделено на `4` типизированных доменных агрегата (`OrchestrationPipelineState`, `OrchestrationHarnessDeckState`, `OrchestrationContextGraphViewState`, `OrchestrationTelemetryViewState`), соответствующих `4` уже разделённым портам (`PipelineActionPort`, `HarnessActionPort`, `ContextGraphActionPort`, `TelemetryActionPort`).
4. **Ссылочные счётчики загрузки (`activeLoadCount` / `activeBusyCount`):** во всех асинхронных сторах (`OrchestrationStore`, `SourceControlStore`, `DiagnosticsStore`) индикаторы активности управляются счётчиками параллельных операций совместно с `SessionScopedStore.performIfSessionActive`, поэтому завершение отменённого запроса старой сессии `S1` никогда преждевременно не гасит индикатор загрузки новой сессии `S2`.

---

## 8. Критические сценарии жизненного цикла и отказоустойчивости

### 8.1. Бесшовное переключение сессий `S1 -> S2` без потери живых событий и без гонок отправки
При быстром переключении между активными чатами (в том числе во время идущего стриминга и дисковой догрузки JSONL) система гарантирует атомарную изоляцию контекстов:

```mermaid
sequenceDiagram
    participant User as Пользователь (UI)
    participant Disp as WorkbenchEventDispatcher
    participant Ctx as AppWorkspaceContext
    participant Binder as RuntimeEventStreamBinder
    participant Chat as ChatSessionStore
    participant Port as LiveChatAndComposerPorts (@concurrent)

    User->>Disp: dispatch(.selectSession(S2))
    Disp->>Ctx: selectSession(S2, projectID)
    Disp->>Binder: onSessionSelected(S2)
    Binder->>Chat: prepareForSessionSwitch(S2)
    Note over Chat: Мгновенно очищает activeManifest/messages от S1,<br/>выставляет requestedSessionID = S2, isHydratingTimeline = true

    par Фоновая гидратация S2 с диска
        Binder->>Chat: loadTimeline(sessionID: S2)
        Chat->>Port: loadTimeline(S2, actorTag)
    and Живое событие S2 из AgentEventBus во время чтения диска
        Binder->>Disp: reduce(.sessionEvent(event_S2))
        Disp->>Chat: applySessionEvent(event_S2)
        Note over Chat: Сохраняет event_S2 в pendingHydrationEvents
    and Мгновенная отправка промпта пользователем до конца гидратации
        User->>Disp: dispatch(.submitCurrentPrompt(sessionID: S2))
        Disp->>Chat: submitOrEnqueue(submission, for: S2)
        Note over Chat: Отправляет строго в S2 (а не в старую S1!)
    end

    Port-->>Chat: ChatTimelineSnapshot(S2)
    Chat->>Chat: applyTimelineSnapshot + replayPendingHydrationEvents(S2)
    Note over Chat: Идемпотентно мержит буфер поверх снапшота по event.id
```

### 8.2. Кооперативная отмена `CheckedContinuation` при эскалации безопасности
Когда агент запрашивает интерактивное подтверждение команды, MCP-вызова или сетевого домена, а пользователь вместо ответа в модалке нажимает **`Stop`** (или закрывает/удаляет сессию), фоновая задача гарантированно разблокируется за `0 мс`:

```mermaid
sequenceDiagram
    participant Runner as RunCommand / EgressProxy / MCPPool
    participant Bridge as RuntimeEventStreamBinder
    participant Router as ModalRouter (@MainActor)
    participant User as Пользователь (Stop / Cancel)

    Runner->>Bridge: resolveCommandEscalation(request)
    Bridge->>Router: withTaskCancellationHandler + enqueueEscalation(id)
    Note over Router: Публикует pendingEscalation в FIFO-очереди;<br/>при дубликате request.id коалесцирует handlers[]

    alt Пользователь нажал Stop хода или закрыл сессию
        User->>Router: cancelTurn -> cancelEscalations(for: sessionID)
        Router-->>Bridge: Вызывает все handlers(.deny) и очищает очередь
    else Фоновая Task отменена напрямую через AgentTurnCancellationRegistry
        Runner-xBridge: Task.cancel() -> срабатывает блок onCancel
        Bridge->>Router: cancelEscalation(id: request.id, defaultResolution: .deny)
        Router-->>Bridge: Вызывает handlers(.deny) и скрывает модалку
    end

    Bridge-->>Runner: Continuation возобновляется с .deny (0 висящих задач)
```

### 8.3. Полный каскадный teardown при удалении сессии и выходе из приложения (`⌘Q`)
1. **Удаление сессии / проекта (`SessionLifecycleCoordinator.deleteSessionCompletely`):**
   - Сигнализирует отмену в `AgentTurnCancellationRegistry` и `AgentKernel.cancelActiveTurnExecutions`;
   - Закрывает висящие модальные эскалации сессии (`ModalRouter.cancelEscalations`);
   - Очищает сессионные правила разрешений, токены `SandboxEgressProxyService`, плейсхолдеры `ZeroSecretGatewayService`, тёплые Linux-контейнеры `AppleContainerSandboxRuntime`, `WKWebView` и staging-каталоги `BrowserSessionRegistry` (`cleanupBrowserSession`), а также отключает проектные `MCP`-серверы;
   - Выгружает PTY-процесс из `TerminalSessionPool`, очищает буферы `ChatSessionStore` / `PromptComposerStore` / `OrchestrationStore` и удаляет директорию сессии и временные `Worktree`/снапшоты с диска.
2. **Завершение приложения (`AgenticFactoryApp -> NSApplicationDelegate.applicationShouldTerminate (.terminateLater) -> AppEnvironmentContainer.shutdown()`):**
   - Останавливает `RuntimeEventStreamBinder` и отменяет все эскалации `ModalRouter`;
   - Завершает микрофонную сессию `SpeechAnalyzerService`, все PTY-процессы `TerminalSessionPool.shared.evictAll()` и все `WKWebView` в `BrowserSessionRegistry.invalidateAll()`;
   - Штатно гасит `MCPSessionPool.disconnectAll()`, `SandboxEgressProxyService.stop()`, пул виртуальных машин `AppleContainerSandboxRuntime.shutdownAll()` и `AgentKernel.shutdown()` (с автоочисткой пустых `Scratch`-папок).

---

## 9. Сводный реестр выполненного архитектурного рефакторинга (Волны 1–3)

В ходе 3-волнового рефакторинга по результатам глубокого аудита закрыты все `15` выявленных рисков архитектуры, памяти, конкурентности и чистоты кода:

| № | Приоритет | Контур | Проблема до рефакторинга | Выполненное архитектурное решение | Покрытие и проверка |
| :-: | :---: | :--- | :--- | :--- | :--- |
| 1 | **P0** | Security / UI | Кнопка «Разрешить для сессии» отправляла `.allowForProject`, навсегда записывая домен на диск в паспорт проекта. | В `Domain` добавлен `.allowForSession`; в `EgressPolicyCoordinator` он открывает домен только в памяти сессии; в `WorkbenchModalHostModifier` кнопки сессии и проекта разделены. | `EgressDomainAuthorizationTests`, `ModalAndSettingsStoresTests` |
| 2 | **P0** | Гонки / UDF | При клике `S1 -> S2` композер переключался сразу, а `ChatSessionStore` держал `S1` до чтения диска; нажатие `Enter` отправляло текст `S2` в `S1`, а живые события `S2` терялись. | Добавлен `prepareForSessionSwitch`, буфер `pendingHydrationEvents` с идемпотентным реплеем после `loadTimeline` и явный проброс `sessionID` из `.submitCurrentPrompt(sessionID:)`. | `MultiSessionIsolationTests` |
| 3 | **P0** | Память / Concurrency | Ожидание эскалации шло без `withTaskCancellationHandler`, `cancelTurn` не снимал модалку, а дубликат `request.id` в `ModalRouter` терял `CheckedContinuation`. | Добавлены `withTaskCancellationHandler`, `ModalRouter.cancelEscalation(id:)`, коалесценция массива `handlers[]` на дубликатах `id` и сброс эскалаций в `cancelTurn` / `stopMainAgentCascade`. | `EgressDomainAuthorizationTests`, `ModalAndSettingsStoresTests` |
| 4 | **P0** | Чистота UI / Локализация | Кнопка поиска в шапке боевого окна открывала dev-стенд `.experimentalModalV2` с хардкодом строк и инъекцией фейковой эскалации. | Кейс `.experimentalModalV2` удалён из `ModalRouter` и `WorkbenchModalHostModifier`; кнопка поиска в `WorkbenchRootView` открывает сайдбар и фокусирует поле поиска (`navigationSearchHandler`). | `make audit`, `Periphery --strict` |
| 5 | **P1** | Память / Ресурсы | Удаление сессии не вызывало `cleanupBrowserSession` (утечка `WKWebView`), а при `⌘Q` не вызывался `AppEnvironmentContainer.shutdown()`. | `cleanupBrowserSession` встроен в `SessionLifecycleCoordinator.deleteSessionCompletely`; добавлены `BrowserSessionRegistry.invalidateAll()` и `TerminalSessionPool.evictAll()`, подключён `NSApplicationDelegate.applicationShouldTerminate` (`.terminateLater` + graceful `shutdown()`). | `EgressDomainAuthorizationTests` |
| 6 | **P1** | Runtime / Speech | Ошибки потока `SpeechAnalyzerService` глотались в пустом `catch {}` (вечный статус `.recording`), а `onTermination` старой сессии останавливал новую запись. | Добавлен токен `activeRecordingToken` для защиты `onTermination` и метод `PromptComposerStore.applyVoiceFailure(_:)`, переводящий стор в `.failed(...)`. | `PlatformServicesTests`, `PresentationStateTests` |
| 7 | **P1** | Главный поток (`SE-0461`) | В `AppComposition` на `@MainActor` синхронно читался Keychain в `init()` (`ZeroSecretGateway`) и вызывались дисковые сторы и сканеры харнесса/графа. | Прогрев `ZeroSecretGatewayService` вынесен из `init()` в фоновый шаг `bootstrap()`; все обращения к `modelCatalogStore`, `projectConfigStore`, `catalogService`, `harnessScanner`, `contextGraphScanner` переведены в `@concurrent`. | `AppCompositionTests` |
| 8 | **P1** | UDF / SSOT | `AppWorkspaceContext` не читался во View (`0` вхождений), а выбор и удаление сессий в `FeatureProjects` шли в обход `WorkbenchEventDispatcher`. | `SessionTreeRowView` переведён на чтение `AppWorkspaceContext` и маршрутизацию `.selectSession` / `.deleteSession` через `WorkbenchEventDispatcher`; `.selectActor` синхронизирует все сторы. | `PresentationStateTests`, `FeaturesTests` |
| 9 | **P1** | Консистентность сторов | `loadDiagnostics` возвращал пустой список аудита и затирал `securityAuditEvents` в `DiagnosticsStore` при каждом переключении чата. | `loadDiagnostics` параллельно загружает `securityAuditEvents` с диска, `applySnapshot` сохраняет накопленный буфер, а счётчик угроз синхронизирован с бейджем песочницы. | `MultiSessionIsolationTests`, `AppCompositionTests` |
| 10 | **P1** | Безопасность / SSOT | Split-brain `projectSecurityPolicy` между глобальным `AppProfileStore` и проектным `ProjectConfigStore` (браузер не видел отзывов доменов проекта). | `BrowserSessionRegistry` и `SettingsSnapshot` резолвят политику активного проекта выбранной сессии с фолбэком на `profileStore`, а отзыв домена синхронизирует оба уровня. | `AppCompositionTests` |
| 11 | **P2** | Гонки UI | Безусловный `defer { isLoading = false }` сбрасывал спиннер новой сессии `S2`, когда завершался устаревший запрос `S1`. | Во всех асинхронных методах `OrchestrationStore`, `SourceControlStore` и `DiagnosticsStore` внедрены ссылочные счётчики `activeLoadCount` / `activeBusyCount`. | `MultiSessionIsolationTests` |
| 12 | **P2** | Сеть / Отмена | Ожидание `NWConnection` в `SandboxEgressProxyService+NetworkIO` не реагировало на отмену родительской `Task`. | `startConnection`, `receiveOnce` и `sendAll` обёрнуты в `withTaskCancellationHandler { ... } onCancel: { connection.cancel() }`. | `EngineSandboxTests` |
| 13 | **P2** | Чистота `DAG` | В `Package.swift` у `EngineRuntime` висела мёртвая зависимость `PlatformServices`, а `PresentationState` импортировал `CommonFoundation` неявно. | Из `EngineRuntime` удалён `PlatformServices`; в `PresentationState` явно задекларирован `CommonFoundation`. | `swift build`, `xcodebuild` |
| 14 | **P2** | `DRY` / `YAGNI` | Тройной дубль `matchesDomainPattern`, двойной парсер `/`-команд, два экземпляра `SessionCatalogService` и лишние внутренние протоколы без моков. | Консолидированы `LocalPermissionTokens.matchesDomainPattern` и `SlashCommandTokens.extractExplicitCommand`, внедрён общий `SessionCatalogService` в `AgentKernel.init`, удалены мёртвые протоколы. | `DomainTests`, `EngineRuntimeTests`, `Periphery` |
| 15 | **P2** | `SOLID` (`SRP`) | `OrchestrationStore` хранил `38` разрозненных полей верхнего уровня, а `ChatSessionStore.swift` упирался в потолок `499L`. | Выделен модуль под-состояний `OrchestrationSubStates.swift` (`4` доменных агрегата), а `ChatSessionStore.swift` разгружен до `452L`. | `PresentationStateTests`, `make audit` |

---

## 10. Шестиконтурный гейт качества (`make verify`) и правила эволюции

Каждое изменение в репозитории защищено автоматическим бескомпромиссным конвейером `make verify` (`scripts/kit-dev-tools.py verify`), объединяющим статический анализ архитектуры, граф знаний `.context/` и компилятор Swift 6.4:

| Контур | Инструмент | Проверяемые инварианты | Фактический результат |
| :---: | :--- | :--- | :---: |
| **1** | `kit_audit_engine.py` + `PMD CPD` + `03-context-check.py --strict` | Потолок `<= 500` строк на файл, канонические 4-строчные шапки `ABOUTME`, запрет `public` вне `AppComposition`, запрет `// periphery:ignore` и обходов `swiftlint:disable`, `100%` EN/RU паритет `1069` ключей `Localizable.xcstrings`, отсутствие дублей кода (`>= 100` токенов) и `7` контуров целостности графа `.context/` (`86` узлов, `547` исходных и `126` тестовых файлов). | **PASS (`0` issues, `0` warnings)** |
| **2** | `SwiftFormat --lint` | Единообразное форматирование Swift 6.4 по всем `673` файлам `App`, `Sources` и `Tests`. | **PASS (`0` violations)** |
| **3** | `SwiftLint --strict` | Цикломатическая сложность `<= 10`, длина функций `<= 55`, замыканий `<= 45`, число параметров `<= 5`, `0` force-unwrap/try/cast и отсутствие магических констант вне `*Tokens`. | **PASS (`0` violations)** |
| **4** | `swift test` (`Swift Testing`) | Параллельный прогон всех `10` изолированных модульных тест-таргетов без запуска `.app`. | **PASS (`612` tests / `145` suites)** |
| **5** | `xcodebuild` (`AgenticFactoryApp`) | Полная сборка нативного бандла `MCP COOP.app` со строгой проверкой памяти `.strictMemorySafety()` (`SE-0458`) и конкурентности (`SE-0461`). | **PASS (`0` warnings)** |
| **6** | `Periphery --strict` + `SwiftLint Analyze` | Полнографовый поиск неиспользуемых типов, методов, свойств и лишних `import` по индексу компилятора. | **PASS (`0` findings)** |

### Правила масштабирования архитектуры при добавлении новых возможностей
1. **Новая доменная сущность или порт:** добавляется в `Domain` (`Entities` / `ValueObjects` / `Errors`); протокол в `Domain/Contracts` создаётся только если у него реально есть внешняя граница I/O или минимум две независимые реализации.
2. **Новый инструмент агента или фоновый сервис:** реализуется как `nonisolated` тип в `EngineRuntime` / `EngineSandbox` / `EngineContext` с публикацией событий в `AgentEventBus`; категорически запрещено тянуть в него `SwiftUI` или `AppStrings`.
3. **Новый экран или визуальный блок:** собирается в профильном `Feature*` из атомов и паттернов `DesignSystem` поверх реактивных сторов `PresentationState`; кросс-сторовые пользовательские действия добавляются кейсом в `WorkbenchAction` и обрабатываются в `WorkbenchEventDispatcher`, а любой файловый/сетевой/Keychain вызов в `AppComposition` оборачивается в `@concurrent`.
4. **Синхронизация живого графа знаний:** после любого добавления, удаления или перемещения файлов обязательно выполняется пайплайн `01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict` с обновлением смысловых контрактов и workflow-узлов в `.context/`.

---

## 11. Правила UI-конструктора `DesignSystem` и рецепты SwiftPM / Swift 6.4

### 11.1. Принципы построения `DesignSystem` (`90% SwiftUI / 10% AppKit`)
1. **Единый сброс системного оформления macOS на уровне атомов:** все интерактивные примитивы (`DSButton`, `DSInput`, селекторы и фильтры) в `DesignSystem/Primitives` строятся поверх `.buttonStyle(.plain)`, `.textFieldStyle(.plain)`, `.focusEffectDisabled()`, `.contentShape(.rect)` и `.pointingHandCursor()`. В модулях `Feature*` запрещены `.bordered` / `.borderedProminent` и сырые цвета вне `ThemePalette`.
2. **Запрет бизнес-моделей внутри `Primitives` и `Patterns`:** молекулы дизайн-системы (`DSTreeRow`, `DSBanner`, `DSModalFrame`, `TabbedCardContainer`, `DSInfoTile`) принимают простые POD-параметры (`title`, `subtitle`, `symbol`, `tone`, `isSelected`), обеспечивая 100% переиспользование компонентов между проектами, графом контекста, диффами Git и настройками.
3. **Формула гибрида `90% SwiftUI / 10% AppKit-капсулы`:**
   - **`90%` SwiftUI:** вся сетка слотов `WorkbenchShell`, темизация, карточки, вкладки, анимации, плавающие палитры `/` и `@`, телеметрия и модальные оверлеи.
   - **`10%` изолированные капсулы `NSViewRepresentable`:** `STTextView` в `FeatureSourceControl`, `SwiftTerm` в `FeatureTerminal`, `WKWebView` (`BrowserWebViewHostRepresentable`) в `AppComposition`, нативный редактор промпта `NSTextView` в `FeatureChat` и мосты курсора/фокуса окна в `DesignSystem`.

### 11.2. Технические подводные камни SwiftPM и Swift 6.4 (проверенные решения)

| Подводный камень | Причина возникновения в модульном пакете | Каноническое решение в `AgenticFactoryKit` |
| :--- | :--- | :--- |
| **Потеря ресурсов (`Localizable.xcstrings`, промпты `SystemHarness`, JSON сигнатур)** | Внутри SPM-таргета ресурсы упаковываются в отдельный `.bundle` модуля, а не в `Bundle.main`. | В `SystemHarness`, `EngineContext` и `DesignSystem` всегда использовать `Bundle.module`; в `LanguageManager` искать `.lproj` для живой смены языка строго внутри `Bundle.module`. |
| **Синтезированные `init` у `package struct` становятся `internal`** | Автоматический почленный инициализатор структуры в Swift имеет видимость `internal` и недоступен соседним таргетам. | Для всех межмодульных структур в `Domain` и `PresentationState` всегда явно объявлять `package init(...)`. |
| **Утечка сторонних SDK (`SE-0409 InternalImportsByDefault`)** | Транзитивный реэкспорт внешних библиотек ломает границы модулей и замедляет инкрементальную сборку. | Использовать `internal import MCP` / `Containerization` / `SwiftTerm` / `STTextView` внутри адаптеров, выставляя наружу только собственные `package`-типы. |
| **`WKWebView` внутри `nonisolated` таргета `EngineSandbox`** | Дефолтная изоляция `EngineSandbox` — `nonisolated`, но WebKit требует главного потока. | Помечать `@MainActor` точечно только `BrowserSessionRegistry` и `HardenedWebViewSessionController`, сохраняя остальной `EngineSandbox` полностью фоновым. |
| **Потеря темы/локали в модальных окнах и поповерах macOS** | Всплывающие окна ниже корня могут терять кастомные ключи `@Environment`. | Централизовать хостинг всех модалок и FIFO-эскалаций в корневом `WorkbenchModalHostModifier` с единым `.appAppearanceEnvironment(palette:locale:)`. |
| **Фриз главного потока из-за `SE-0461 NonisolatedNonsendingByDefault`** | При вызове из `@MainActor`-замыканий `AppComposition` обычные синхронные и `nonisolated async` функции наследуют изоляцию вызывающего `@MainActor`. | Выносить весь дисковый, Git, Keychain и AST/Context I/O в явные `@concurrent` функции (`LivePorts+*Execution.swift`) и не обращаться к `Keychain` в синхронном `init()` на `Frame 0`. |
