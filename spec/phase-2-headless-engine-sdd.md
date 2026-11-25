# SDD Спецификация Фазы 2: Чистый Headless-движок и Системные Сервисы (`PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime`)

> **Документ:** Phase 2 Implementation Specification (Agentic SDD 2026)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md) (Разделы 3–5, 7–9)
> **Предшествующий фундамент:** [phase-1-foundation-domain-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-1-foundation-domain-sdd.md) (`CommonFoundation`, `Domain`, `SystemHarness`)
> **Связанные узлы графа (`read-only`):** `.context/entities/modules/mod-core-sandbox.md`, `.context/entities/modules/mod-core-runtime.md`
> **Целевые таргеты:** `PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime`, `PlatformServicesTests`, `EngineContextTests`, `EngineSandboxTests`, `EngineRuntimeTests` (+ минимальная мостовая дельта в `Domain`)
> **Статус:** `✅ Completed`

---

## 1. Цель и границы скоупа (`Objective & Scope`)

### 1.1. Бизнес- и инженерная цель
Собрать в локальном пакете `Packages/AgenticFactoryKit` полностью автономный, строго типизированный фоновый движок приложения (`PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime`) на базе **Swift 6.2–6.4 (`nonisolated`)**, ликвидировав сцепление ядра с UI-слоем (`SwiftUI`, `@Observable`, `AppStrings`, колбэк-спагетти `WorkspaceRuntimeCoordinator`), выполнив декомпозицию всех монолитных файлов (`>500` строк) и покрыв каждый вертикальный слайс мгновенными модульными тестами `Swift Testing` без запуска host `.app`.

### 1.2. Входит в скоуп (`In Scope`)
- Точечная мостовая дельта `Packages/AgenticFactoryKit/Sources/Domain/{Entities,ValueObjects,Contracts}` (`AppThemeMode`, `AppLanguageCode`, `AppProfileStoring`, `WorkspaceSystemIntegrating`, `RuntimeDiagnosticCode`).
- `Packages/AgenticFactoryKit/Sources/PlatformServices/{Keychain,Speech,WorkspaceSystem}`
- `Packages/AgenticFactoryKit/Sources/EngineContext/{SwiftAST,TechStack,ObsidianBridge,GraphScanner}` + ресурс `TechStack/Resources/tech-stack-signatures.json` (`Bundle.module`)
- `Packages/AgenticFactoryKit/Sources/EngineSandbox/{Boundary,Seatbelt,MicroVM,BrowserSandbox,NetworkGuard,ShellInspection,Persistence}`
- `Packages/AgenticFactoryKit/Sources/EngineRuntime/{Harness,LLM,Caching,MCP,Execution,Kernel}`
- `Packages/AgenticFactoryKit/Tests/{PlatformServicesTests,EngineContextTests,EngineSandboxTests,EngineRuntimeTests}`
- Обновление `Packages/AgenticFactoryKit/Package.swift` на Слайсе `2.1` (подключение `.process("TechStack/Resources")` в `EngineContext` и добавление тестового таргета `PlatformServicesTests`).
- Поэтапное удаление якорных заглушек Фазы 0 (`PlatformServicesModule.swift`, `EngineContextModule.swift`, `EngineSandboxModule.swift`, `EngineRuntimeModule.swift`) при закрытии соответствующих таргетов.

### 1.3. Вне скоупа (`Out of Scope — STRICTLY FORBIDDEN`)
- Старый монолит `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` — **строго `read-only` эталон бизнес-логики**.
- Архитектурный граф `.context/` — **строго заморожен (`read-only`) до Фазы 5**.
- UI-таргеты Фаз 3–4 (`DesignSystem`, `PresentationState`, `Feature*`) и оболочка `App/`. Реактивные `@MainActor @Observable` UI-сторы бывшего `WorkspaceRuntimeCoordinator` реализуются на Фазе 4 в `PresentationState`.

---

## 2. Пост-мортем Фазы 1: Железные инварианты компилятора и процесса (`Zero-Defect Guardrails`)

> [!IMPORTANT]
> Ниже перечислены 6 реальных проблем, выявленных на Фазе 1. Нарушение любого из этих правил сабагентом на Фазе 2 недопустимо.

### 2.1. Нулевая терпимость к варнингам (`Zero-Warnings Policy`)
Любой варнинг компилятора Swift 6 трактуется как архитектурный дефект (`0 errors, 0 warnings` обязательно):
1. **Строгий `SE-0409` (`UnusedImportAccess`):**
   - Писать `package import <Module>` **ТОЛЬКО** тогда, когда типы из `<Module>` напрямую фигурируют в `package` или `public` сигнатурах объявлений **этого конкретного файла**.
   - Если модуль используется только внутри тел методов, `private`/`internal` свойств или реализаций — использовать обычный `import <Module>` (или `internal import <Module>`).
   - Сторонний SDK `MCP` в `EngineRuntime/MCP/*` импортируется **исключительно** как `internal import MCP` — ни один тип из пакета `MCP` не имеет права утечь в `package`-сигнатуры.
2. **Строгий `ExistentialAny`:**
   - Во всех ручных реализациях `Codable` всегда писать `init(from decoder: any Decoder) throws` и `func encode(to encoder: any Encoder) throws`.
   - Любой протокольный тип в свойствах, параметрах, массивах и `catch`/стримах обязан иметь префикс `any` (`any Error`, `any CodingKey`, `[any AgentToolExecuting]`).
3. **Запрет избыточного `package` внутри `package extension`:**
   - Внутри блока `package extension SomeType { ... }` все методы и вычисляемые свойства автоматически наследуют уровень `package`. Повторное написание `package func` внутри `package extension` вызывает варнинг компилятора и **запрещено**.
4. **Swift 6 `Synchronization.Mutex` и неиспользуемые возвраты в `defer`:**
   - При работе с `MutexBox` / `Mutex` учитывать требование `sending`-замыканий.
   - В блоках `defer` при вызове методов с возвращаемым значением (`removeValue(forKey:)`, `cancel()` и т.п.) явно подавлять результат через `_ = ...`.

### 2.2. Анти-зацикливание (`2–3 Attempt Circuit Breaker`)
- На любую отдельную ошибку компиляции, конкурентности или упавший `@Test` сабагенту разрешается **не более `2–3` осмысленных попыток** в одном направлении.
- Если после `3` итераций проблема не решена — **немедленно остановиться**, перестать перебирать случайные правки, свериться с эталоном в `agentic-factory/` и контрактом в `Domain` под другим углом. Если причина кроется на стыке модулей — зафиксировать точный диагноз и эскалировать Координатору.

### 2.3. Границы системных фреймворков и изоляции акторов
Все 4 таргета Фазы 2 собираются с профилем `headlessSwiftSettings` (`nonisolated` по умолчанию):
- **`PlatformServices`:** разрешены `Foundation`, `Domain`, `Security`, `AVFoundation`, `Speech` и локальный `internal import AppKit` (строго в `WorkspaceSystemService` и `SpeechAnalyzerService` для `NSOpenPanel`/`NSWorkspace`/`NSPasteboard`, оба сервиса помечены `@MainActor` в соответствии с протоколами `SpeechTranscribing` и `WorkspaceSystemIntegrating`). **Запрещён `SwiftUI`.**
- **`EngineContext`:** разрешены **только** `Foundation`, `CommonFoundation`, `Domain`. Загрузка `tech-stack-signatures.json` строго через **`Bundle.module`** (`0` обращений к `Bundle.main`).
- **`EngineSandbox`:** разрешены `Foundation`, `CommonFoundation`, `Domain`, `Darwin`, `Network`, `Virtualization`.
  - В `MicroVM/*` **полностью запрещён `import AppKit`** (`terminationNotificationName: Notification.Name? = nil` передаётся извне через DI).
  - Локальный `internal import WebKit` (и `internal import AppKit` в `HardenedWebViewSessionController.swift` исключительно для кодирования `WKWebView.takeSnapshot` в PNG `Data`) разрешён **только** внутри папки `EngineSandbox/BrowserSandbox/`. Атрибут `@MainActor` ставится точечно только на классы `BrowserSandbox/*`, работающие с `WKWebView`.
- **`EngineRuntime`:** разрешены `Foundation`, `CommonFoundation`, `Domain`, `SystemHarness`, `PlatformServices`, `EngineSandbox`, `EngineContext` и `internal import MCP` (строго внутри `EngineRuntime/MCP/`).
  - **`0` импортов `SwiftUI`, `AppKit`, `WebKit`, `Combine`.**
  - **`0` макросов `@Observable` и `0` обращений к `AppStrings` или `Bundle.main`.**
  - Никаких прыжков `await MainActor.run { ... }` ради форматирования текста или логов.

### 2.4. Конвейер горячего контекста для `Hydrogen Medium`
- Каждый слайс ограничен **`9–18` исходными файлами**, чтобы контекст сабагента никогда не доходил до авто-компакции.
- В рамках своего слайса сабагент выполняет полный цикл:
  1. Точечное чтение эталонных файлов только своего слайса + сверка с `scratch/phase2_symbol_index.md`.
  2. Декомпозиция и написание чистого Swift 6 кода слайса.
  3. Немедленная проверка компиляции таргета: `swift build --package-path Packages/AgenticFactoryKit --target <TargetName>` (`0 errors, 0 warnings`).
  4. **На горячем контексте (без повторного чтения исходников)** — написание модульных тестов `Swift Testing` (`@Test`, `#expect`) для написанного слайса и запуск `swift test --package-path Packages/AgenticFactoryKit --filter <NewSuiteName>`.

---

## 3. Стандарты декомпозиции, `DRY / Zero-Hardcode` и `ABOUTME` (2026)

### 3.1. Запрет монолитов (`< ~450–500` строк) и агрессивная унификация
При переносе из `agentic-factory/Core/` механический копипаст запрещён. Обязательные архитектурные рефакторинги Фазы 2:
1. **`SandboxTokens.swift` (`1 060` строк -> 4 тематических файла `<300` строк):**
   - Разделить в `EngineSandbox/Boundary/` (или профильных подпапках) на `SandboxPathTokens.swift` (`~/.mcp-coop/` пути, права `0o700`/`0o600`, лимиты блобов/артефактов), `SeatbeltProfileTokens.swift` (шаблоны и директивы SBPL, базовый `PATH`), `MicroVMAndBrowserTokens.swift` (параметры Linux Micro-VM, VirtioFS, Split-Horizon и DOM-санитайзера) и `GitAndShellTokens.swift` (аргументы стерильного `git`, лимиты shell-лексера и прокси).
   - Удалить дублирующийся расчёт `SHA-256` — везде переиспользовать `SHA256Digest` из `CommonFoundation`.
2. **`WorkspaceChangesScanner.swift` (`717` строк -> 2 файла):**
   - Отделить координатор сканирования рабочей области (`WorkspaceChangesScanner.swift`) от чистого парсера вывода `git status --porcelain=v2` и непушнутых коммитов (`GitStatusOutputParser.swift`).
3. **`SessionArtifactStore.swift` (`570` строк -> 2 файла):**
   - Отделить карантинное файловое хранилище с `lstat`/`0o600`-проверками (`SessionArtifactStore.swift`) от извлечения артефактов из ответов и сборки промпт-вложений (`SessionArtifactStore+PromptAttachments.swift`).
4. **`WorkspaceHarnessScanner.swift` (`781` строка -> 2 файла):**
   - Отделить обход директорий и приоритетов глобального/локального харнесса (`WorkspaceHarnessScanner.swift`) от сборки и дедупликации снимка каталога (`WorkspaceHarnessCatalogAssembler.swift`).
5. **`DecisionsWireCodec.swift` (`516` строк -> 2 файла):**
   - Разделить кодировщик запросов (`DecisionsWireRequestCodec.swift`) и декодер ответов/ранжирования (`DecisionsWireResponseCodec.swift`).
6. **`CognitiveNodeChainExecutor.swift` (`761` строка) + `DecisionsChainExecutor.swift` (`422` строки) — `DRY`-унификация:**
   - Вынести общую стейт-машину ротации цепочки моделей, rate-limit pacing, cooldown-повторов, фолбэков и эмиссии `CognitiveStepTelemetryReport` в единый переиспользуемый компонент `EngineRuntime/LLM/LLMModelFailoverChainRunner.swift` (`DRY`), сократив оба исполнителя до компактных файлов `<420` строк и разорвав обратную зависимость `LLM/Cache` от `Kernel/Graph`.
7. **`SessionCatalogService.swift` (`662` строки -> 2 файла):**
   - Разделить управление каталогом проектов/сессий (`SessionCatalogService.swift`) и операции жизненного цикла/промоушена `Scratch -> Project` (`SessionCatalogService+Promotion.swift`).
8. **`AgentKernel.swift` (`1 168` строк -> 4 когезивных `+Feature` файла `<400` строк):**
   - `AgentKernel.swift` (состояние актора, инициализация, базовый реестр сессий), `AgentKernel+TurnExecution.swift` (исполнение хода ReAct/Graph и стриминг событий), `AgentKernel+CheckoutAndUndo.swift` (изоляция `git worktree`, чекпоинты и откат `Undo`), `AgentKernel+SubagentLifecycle.swift` (жизненный цикл резидентных субагентов).
9. **Ликвидация `WorkspaceRuntimeCoordinator` (`4 062` строки) как UI-божественного объекта:**
   - Не переносить `@Observable`-класс и его `20+` `onXDidChange`-замыканий.
   - Вычленить из его расширений только чистую `nonisolated` бизнес-оркестрацию в компактные фасады внутри `EngineRuntime/Kernel/Orchestration/` (`<400` строк каждый):
     - `RuntimeTurnOrchestrator.swift` (сборка полного контекста хода `AgentKernel` с кэшем, правами, Shadow CoW и Decisions-консультациями);
     - `RuntimeMCPManagementService.swift` (синхронизация корней, подключение/тест MCP-серверов, сохранение секретов Keychain и прикрепление ресурсов);
     - `RuntimeSlashAndMentionService.swift` (оркестрация `/compact`, `/learn`, резолвинг паспортов `@`-меншенов и прогрев Read-Cache);
     - `RuntimeSandboxPolicyService.swift` (управление `SandboxEgressProxyService`, allowlist доменов проекта, `BrowserSessionRegistry`, `ShadowWorkspaceDryRunService` и безопасный `git push`).

### 3.2. Шапка `ABOUTME` и чистота комментариев (`Zero Noise`)
В начале каждого `.swift`-файла (строки 1–4) обязателен 4-строчный контекстный якорь на русском языке:
```swift
// ABOUTME: <Target>/<Subfolder>/<FileName>.swift
// ROLE: <Одно лаконичное предложение о конкретной функциональной роли файла>.
// BOUNDARIES: <Что запрещено добавлять сюда (например: без UI/AppStrings, без AppKit, без прямого I/O)>.
// CONTEXT: <Указатель на .context/entities/modules/mod-core-*.md или раздел спеки>.
```
- Док-комментарии `///` пишутся на русском языке **только** для объяснения нетривиальных инвариантов, алгоритмов и публичных/пакетных контрактов. Запрещены комментарии-попугаи (`/// Идентификатор` над `id`), баннеры и история задач.
- Все идентификаторы, имена типов, методов и протокольные/системные литералы — строго на **английском языке** (все числа/ключи вынесены в типизированные `enum ...Tokens` / `...Constants` — **Zero-Hardcode**).

---

## 4. Пошаговая топологическая карта слайсов (`Implementation Slices`)

### Веха 1: Мостовая дельта `Domain` + `PlatformServices` + `EngineContext`

#### Слайс 2.1 (`~15` файлов + `PlatformServicesTests` + `EngineContextTests`)
1. **Дельта `Domain` (`3` файла):**
   - `Domain/ValueObjects/AppProfilePreferences.swift` — чистые `Sendable, Codable, CaseIterable` перечисления `AppThemeMode` (`system`, `light`, `dark`) и `AppLanguageCode` (`english = "en"`, `russian = "ru"`).
   - `Domain/ValueObjects/RuntimeDiagnosticCode.swift` — типизированное перечисление диагностических событий ядра (ротация/троттлинг/фолбэк моделей LLM, старт `Scratch`/`Project` сессии, блокировка внешнего хука по дайджесту, переключение `worktree`/прямого чекаута, оффлайн-подтверждение и маркер неименованной сессии) с детерминированным каноническим английским `defaultTechnicalMessage` без `AppStrings`.
   - `Domain/Contracts/PlatformAndProfileContracts.swift` — протоколы `AppProfileStoring` и `@MainActor WorkspaceSystemIntegrating` (выбор папок/файлов, показ в Finder, буфер обмена, запуск внешних IDE).
2. **`PlatformServices` (`3` файла, удаление `PlatformServicesModule.swift`):**
   - `Keychain/MacOSKeychainService.swift` (`LLMKeychainStoring`, собственные типизированные константы сервиса Keychain без зависимости от `EngineSandbox`).
   - `Speech/SpeechAnalyzerService.swift` (`@MainActor`, `SpeechTranscribing`).
   - `WorkspaceSystem/WorkspaceSystemService.swift` (`@MainActor`, `WorkspaceSystemIntegrating`).
3. **`EngineContext` (`9` файлов + ресурс `TechStack/Resources/tech-stack-signatures.json`, удаление `EngineContextModule.swift`):**
   - Подключить в `Package.swift`: `.process("TechStack/Resources")` в `EngineContext` и новый `.testTarget(name: "PlatformServicesTests", dependencies: ["PlatformServices", "Domain"], exclude: ["README.md"], swiftSettings: headlessSwiftSettings)`.
   - `SwiftAST/SwiftASTSymbolScanner.swift`
   - `TechStack/{BundledTechStackCatalogLoader,TechStackManifestDependencyExtractor,WorkspaceTechStackScanner}.swift` (чтение датасета строго из `Bundle.module`).
   - `ObsidianBridge/ObsidianGraphBridgeService.swift`
   - `GraphScanner/{ContextGraphNodeParser,ContextGraphIntegrityValidator,ContextGraphTokenEstimator,WorkspaceContextGraphScanner}.swift` (собственные константы оценки токенов и XML-тегов без импорта `EngineRuntime`).
4. **Горячая верификация:** `swift build --target PlatformServices`, `swift build --target EngineContext`, написание и прогон `PlatformServicesTests` и `EngineContextTests`.

---

### Веха 2: Граница безопасности и хранилища `EngineSandbox`

#### Слайс 2.2a — Токены, Сеть, Инспекция Shell и Персистентность (`~18` компактных файлов + тесты)
1. **Токены (`Boundary/`):** `SandboxPathTokens.swift`, `SeatbeltProfileTokens.swift`, `MicroVMAndBrowserTokens.swift`, `GitAndShellTokens.swift` (декомпозиция бывшего `SandboxTokens.swift` + `SHA256Digest` из `CommonFoundation`).
2. **`NetworkGuard/` (`2` файла):** `PrivateIPRangeGuard.swift`, `SandboxEgressProxyService.swift`.
3. **`ShellInspection/` (`2` файла):** `ShellCommandLexer.swift`, `ShellCommandRiskAnalyzer.swift`.
4. **`Persistence/` (`10` файлов):** `AppProfileStore.swift` (поверх `AppProfileStoring` из `Domain`), `AgentCatalogStore.swift`, `ModelCatalogStore.swift`, `ProjectConfigStore.swift`, `AgentEventBus.swift` (поверх `MutexBox`), `SessionBlobStore.swift`, `JSONLSessionEventStore.swift`, `JSONLTelemetryStore.swift`, `SessionArtifactStore.swift` + `SessionArtifactStore+PromptAttachments.swift`.
5. **Горячая верификация:** `swift build --target EngineSandbox` + юнит-тесты в `EngineSandboxTests` (SSRF/прокси, лексер/риски shell, `JSONL`/блобы/карантин артефактов, профиль).

#### Слайс 2.2b — Файловая граница, Git-движок, Снапшоты и Shadow CoW (`10` файлов + тесты)
1. **`Boundary/` (`10` файлов):** `PathCanonicalizer.swift`, `SafeGitCommandRunner.swift` (формирует стерильное окружение для `/usr/bin/git`), `ScratchWorkspaceProvider.swift`, `WorkspaceSafeFileWalker.swift`, `WorkspaceSnapshotService.swift`, `WorkspaceFileDiffProvider.swift`, `WorkspaceChangesRevertService.swift`, `WorkspaceChangesScanner.swift` + `GitStatusOutputParser.swift`, `ShadowWorkspaceDryRunService.swift`.
2. **Горячая верификация:** `swift build --target EngineSandbox` + юнит-тесты в `EngineSandboxTests` (`PathCanonicalizer`, сканер Git-изменений, диффы/откат, `worktree`/APFS снапшоты, `ShadowWorkspaceDryRunService`).

#### Слайс 2.3 — Seatbelt, Micro-VM и BrowserSandbox (`14` файлов + тесты, закрытие `EngineSandbox`)
1. **`Seatbelt/` (`5` файлов):** `CleanEnvironmentBuilder.swift`, `SeatbeltProfileBuilder.swift`, `SandboxStreamingProcessChannel.swift`, `SandboxTierRouter.swift`, `SandboxProcessRunner.swift`.
2. **`MicroVM/` (`4` файла, `0` импортов `AppKit`):** `MicroVMImageStore.swift`, `MicroVMInstanceController.swift`, `MicroVMStandbyPool.swift`, `MicroVMSandboxBackend.swift`.
3. **`BrowserSandbox/` (`5` файлов):** `BrowserSplitHorizonPolicy.swift`, `IsolatedDOMSnapshotBridge.swift`, `QuarantinedWebDownloadHandler.swift`, `@MainActor HardenedWebViewSessionController.swift` (единственный файл с локальным `internal import WebKit` и `internal import AppKit` для снимка PNG), `@MainActor BrowserSessionRegistry.swift`.
4. Удаление заглушек `EngineSandboxModule.swift` и старого `EngineSandboxTests.swift`.
5. **Горячая верификация:** `swift build --target EngineSandbox` + юнит-тесты в `EngineSandboxTests` (SBPL-профили ролей, очистка окружения, роутер тиров, пул/бэкенд Micro-VM, политика Split-Horizon и DOM-мост).

---

### Веха 3: Исполнительное ядро `EngineRuntime`

#### Слайс 2.4 — Харнесс, Хуки и Декодер аргументов тулов (`14` файлов + тесты)
1. **`Harness/` (`10` файлов):** `WorkspaceHarnessScanner.swift` + `WorkspaceHarnessCatalogAssembler.swift` (декомпозиция `781` строки), парсеры `HarnessRuleParser.swift`, `HarnessSkillParser.swift`, `HarnessHooksParser.swift`, `HarnessMCPParser.swift`, `HarnessMCPConfigParser.swift`, `HarnessMCPConfigWriter.swift`, `HarnessLearningWriter.swift` и `HarnessSystemPromptBuilder.swift`.
2. **`Harness/Hooks/` (`3` файла):** `BuiltInSessionStartHook.swift`, `ExternalScriptHookRunner.swift`, `HookPipelineDispatcher.swift` (диагностика через `RuntimeDiagnosticCode`, `0` `AppStrings`).
3. **`Execution/Tools/AgentToolArgumentDecoder.swift` (`1` файл):** декодер аргументов и умный резолвинг подпутей.
4. **Горячая верификация:** `swift build --target EngineRuntime` + сьюты `EngineRuntimeTests` (сканер и парсеры харнесса, сборка промпта, пайплайн хуков с проверкой SHA-256, декодер аргументов).

#### Слайс 2.5 — Стек LLM, Единый Failover-раннер (`DRY`), 5-контурный Кэш и Права (`16` файлов + тесты)
1. **`LLM/` (`11` файлов):** `LLMPromptCacheWirePolicy.swift`, `OpenAIToolWireCodec.swift`, `AnthropicToolWireCodec.swift`, `DecisionsWireRequestCodec.swift` + `DecisionsWireResponseCodec.swift`, `LLMHTTPErrorMapper.swift`, `LLMRateLimitThrottleCoordinator.swift`, `URLSessionLLMStreamingClient.swift`, `URLSessionLLMDecisionsClient.swift`, **`LLMModelFailoverChainRunner.swift`** (`DRY`-движок цепочки моделей + `CognitiveStepTelemetryReport` без `MainActor`/`AppStrings`), `DecisionsChainExecutor.swift`.
2. **`Caching/` (`3` файла):** `BranchPromptCacheCoordinator.swift`, `ToolOutputReadCacheStore.swift`, `CacheAwareContextCompactor.swift`.
3. **`Execution/Permissions/` (`2` файла):** `StatelessCommandSafetyClassifier.swift`, `CommandPermissionExecutionGate.swift`.
4. **Горячая верификация:** `swift build --target EngineRuntime` + сьюты `EngineRuntimeTests` (кодеки OpenAI/Anthropic/Decisions, троттлинг и фолбэк моделей, 5-контурный кэш и маскирующая компакция, классификатор безопасности команд).

#### Слайс 2.6a — Клиентский пул `MCP` и Исполнители инструментов (`17` файлов + тесты)
1. **`MCP/` (`7` файлов, строго `internal import MCP`):** `MCPSandboxStdioTransport.swift`, `MCPKeychainTokenStorage.swift`, `MCPSessionPool.swift`, `MCPConnectorPresetCatalog.swift`, `MCPToolSchemaAdapter.swift`, `MCPProgressiveDisclosureCompiler.swift`, `MCPResourceAttachmentService.swift`.
2. **`Execution/Tools/` (`10` файлов):** `ReadFileToolExecutor.swift`, `WriteFileToolExecutor.swift`, `EditFileToolExecutor.swift`, `SearchCodebaseToolExecutor.swift`, `RunCommandToolExecutor.swift`, `QueryContextToolExecutor.swift`, `MCPToolCallExecutor.swift`, `DelegateSubagentToolExecutor.swift`, `BrowserToolExecutors.swift`, `AgentToolDispatcher.swift`.
3. **Горячая верификация:** `swift build --target EngineRuntime` + сьюты `EngineRuntimeTests` (адаптация схем и Progressive Disclosure MCP, пул сессий, диспетчер и исполнители тулов).

#### Слайс 2.6b — Движки `/`-команд, `@`-меншенов и Каталог сессий (`11` файлов + тесты)
1. **`Harness/SlashCommands/` (`6` файлов):** `SlashCommandCatalogService.swift`, `SlashCommandInputParser.swift`, `SlashCommandExecutionGate.swift`, `SlashCommandOutputExtractor.swift`, `SessionContextCompactionService.swift`, `UITestSlashMockRuntimeSupport.swift`.
2. **`Harness/AtMentions/` (`3` файла):** `AtMentionCatalogService.swift`, `AtMentionPassportBuilders.swift`, `AtMentionContextResolver.swift`.
3. **`Kernel/Catalog/` (`2` файла):** `SessionCatalogService.swift` + `SessionCatalogService+Promotion.swift`.
4. **Горячая верификация:** `swift build --target EngineRuntime` + сьюты `EngineRuntimeTests` (`/`-каталог, гейты, компакция и `/learn`; `@`-каталог, паспорта 7 контуров и прогрев кэша; жизненный цикл проектов и `Scratch -> Project`).

#### Слайс 2.7a — Раннеры ReAct Loop и Когнитивного графа `[THK] ⇄ [DEC] → [EXC]` (`9` файлов + тесты)
1. **`Execution/Runners/` (`9` файлов):** `AgentReActLoopRunner.swift`, `CognitiveBranchContextStore.swift`, `CognitiveLoopForemanEvaluator.swift`, `CognitiveNodeChainExecutor.swift` (`<450` строк поверх `LLMModelFailoverChainRunner`) + `CognitiveNodeChainExecutor+SubagentFanOut.swift`, `CognitiveDecisionNodeRunner.swift`, `DecisionConsultationCoordinator.swift`, `CognitiveExecutionNodeRunner.swift`, `AgentCognitiveGraphRunner.swift`.
2. **Горячая верификация:** `swift build --target EngineRuntime` + сьюты `EngineRuntimeTests` (ReAct-цикл, когнитивный граф 3 веток, `Foreman` детектор зацикливания, `Short-Circuit` эскалация `[DEC]`).

#### Слайс 2.7b — Актор `AgentKernel`, Отряд субагентов и Чистые Headless-фасады (`15` файлов + тесты, закрытие `EngineRuntime`)
1. **`Kernel/Subagents/` (`7` файлов):** `AgentTurnCancellationRegistry.swift`, `SubagentMemoryFootprintFormatter.swift`, `SubagentRuntimeBridgeModels.swift`, `SubagentWorkingContextTracker.swift`, `SubagentWorkingContextTracker+Reconstruction.swift`, `SubagentOrchestrationService.swift`, `SubagentOrchestrationService+Finalization.swift`.
2. **`Kernel/` (`4` файла):** `AgentKernel.swift`, `AgentKernel+TurnExecution.swift`, `AgentKernel+CheckoutAndUndo.swift`, `AgentKernel+SubagentLifecycle.swift`.
3. **`Kernel/Orchestration/` (`4` чистых `nonisolated` фасада без `@Observable` и `AppStrings`):** `RuntimeTurnOrchestrator.swift`, `RuntimeMCPManagementService.swift`, `RuntimeSlashAndMentionService.swift`, `RuntimeSandboxPolicyService.swift`.
4. Удаление заглушек `EngineRuntimeModule.swift` и старого `EngineRuntimeTests.swift`.
5. **Горячая верификация:** `swift build --target EngineRuntime` + сьюты `EngineRuntimeTests` (старт сессий, чекпоинты/откат, параллельный отряд субагентов и `<subagent_memory_footprint>`, headless-фасады рантайма).

---

### Веха 4: Сквозной финальный аудит и `Zero-Warnings Clean Build` (`Волна 2.8`)
1. Полная очистка кэша и сборка всех таргетов и тестов:
   `swift package --package-path Packages/AgenticFactoryKit clean && swift build --package-path Packages/AgenticFactoryKit --build-tests` -> **`0 errors, 0 warnings`**.
2. Полный прогон всех модульных тестов пакета (`swift test --package-path Packages/AgenticFactoryKit`) -> **100% зелёные**.
3. Независимый архитектурный аудит всех созданных файлов Фазы 2 на соблюдение `SOLID`, `DRY`, `KISS`, `YAGNI`, отсутствие бойлерплейта, **Zero-Hardcode** (нулевая терпимость к магическим числам и сырым строкам), потолок `<500` строк и стандарт 4-строчных `ABOUTME`-шапок, с рефакторингом любых найденных замечаний под защитой тестов.

---

## 5. Критерии приёмки Фазы 2 (`Acceptance Criteria`)

- **`AC-1` (Абсолютная чистота Headless-слоя):** в `PlatformServices`, `EngineContext`, `EngineSandbox` и `EngineRuntime` `0` импортов `SwiftUI`, `0` типов `@Observable`, `0` вызовов `AppStrings` и `0` обращений к `Bundle.main`.
- **`AC-2` (Капсуляция внешних и системных SDK):** `MCP` импортируется только как `internal import MCP` внутри `EngineRuntime/MCP/`; `WebKit`/`AppKit` внутри `EngineSandbox` локализован исключительно в `BrowserSandbox/` (`0` `AppKit` в `MicroVM/`).
- **`AC-3` (Декомпозиция монолитов и `DRY / Zero-Hardcode`):** все бывшие гиганты (`SandboxTokens`, `WorkspaceChangesScanner`, `SessionArtifactStore`, `WorkspaceHarnessScanner`, `DecisionsWireCodec`, `CognitiveNodeChainExecutor`, `SessionCatalogService`, `AgentKernel`, `WorkspaceRuntimeCoordinator`) декомпозированы в когезивные файлы `<500` строк, дублирование цепочки LLM устранено через `LLMModelFailoverChainRunner`, магические числа и строки вынесены в типизированные токены.
- **`AC-4` (Соблюдение `ABOUTME` и чистоты комментариев):** 100% новых исходных и тестовых `.swift`-файлов начинаются с 4-строчного `ABOUTME`-якоря на русском языке без информационного шума.
- **`AC-5` (`Zero-Warnings Clean Build` и мгновенные модульные тесты):** чистая пересборка `swift package clean && swift build --build-tests` завершается с **`0 errors, 0 warnings`**, а все сьюты `PlatformServicesTests`, `EngineContextTests`, `EngineSandboxTests`, `EngineRuntimeTests` (плюс тесты Фазы 1) проходят на 100% без запуска `.app`.

---

## 6. Фактический итог выполнения Фазы 2 (`As-Built Summary`)

### 6.1. Доставленный состав модулей (`142` исходных `.swift`-файла + `1` JSON-ресурс + `32` тестовых `.swift`-файла)
1. **Мостовая дельта `Domain` (`+3` файла, итого `81` файл в `Domain`):**
   - `ValueObjects/AppProfilePreferences.swift` (`AppThemeMode`, `AppLanguageCode`), `ValueObjects/RuntimeDiagnosticCode.swift` (детерминированные коды диагностики без `AppStrings`) и `Contracts/PlatformAndProfileContracts.swift` (`AppProfileStoring`, `@MainActor WorkspaceSystemIntegrating`, `WorkspaceContextGraphScanning`).
2. **`PlatformServices` (`3` файла, макс. `314` строк):**
   - `Keychain/MacOSKeychainService.swift` (`LLMKeychainStoring` поверх `KeychainSecItemBackend`), `Speech/SpeechAnalyzerService.swift` (`@MainActor SpeechTranscribing`), `WorkspaceSystem/WorkspaceSystemService.swift` (`@MainActor WorkspaceSystemIntegrating` с локальным `internal import AppKit`).
3. **`EngineContext` (`9` файлов + датасет `TechStack/Resources/tech-stack-signatures.json` через `Bundle.module`, макс. `283` строки):**
   - `SwiftASTSymbolScanner`, `TechStack/{BundledTechStackCatalogLoader,TechStackManifestDependencyExtractor,WorkspaceTechStackScanner}`, `ObsidianGraphBridgeService` и `GraphScanner/{ContextGraphNodeParser,ContextGraphIntegrityValidator,ContextGraphTokenEstimator,WorkspaceContextGraphScanner}` (`0` обращений к `Bundle.main`).
4. **`EngineSandbox` (`43` файла, макс. `490` строк):**
   - `Boundary/` (`14` файлов: 4 тематических файла токенов вместо `1 060`-строчного монолита, `PathCanonicalizer`, `SafeGitCommandRunner`, `ScratchWorkspaceProvider`, `WorkspaceSafeFileWalker`, `WorkspaceSnapshotService`, `WorkspaceFileDiffProvider`, `WorkspaceChangesRevertService`, декомпозированный `WorkspaceChangesScanner` + `GitStatusOutputParser`, `ShadowWorkspaceDryRunService`).
   - `NetworkGuard/` (`2` файла: `PrivateIPRangeGuard`, `SandboxEgressProxyService`), `ShellInspection/` (`3` файла: `ShellCommandLexer`, `ShellCommandRiskAnalyzer` + `+Rules`).
   - `Persistence/` (`10` файлов: `AppProfileStore` на `MutexBox` без `@MainActor`, каталоги агентов/моделей/проектов, `AgentEventBus`, `SessionBlobStore`, `JSONLSessionEventStore`, `JSONLTelemetryStore`, `SessionArtifactStore` + `+PromptAttachments`).
   - `Seatbelt/` (`5` файлов), `MicroVM/` (`4` файла, `0` импортов `AppKit`), `BrowserSandbox/` (`5` файлов: `Split-Horizon` политика, изолированный DOM-мост, карантин загрузок `0o600`, `@MainActor HardenedWebViewSessionController` и `BrowserSessionRegistry`).
5. **`EngineRuntime` (`84` файла, макс. `480` строк):**
   - `Harness/` (`10` файлов), `Harness/Hooks/` (`3` файла на `RuntimeDiagnosticCode` + `SHA256Digest`), `Harness/SlashCommands/` (`6` файлов), `Harness/AtMentions/` (`3` файла).
   - `LLM/` (`11` файлов, включая единый `DRY`-движок `LLMModelFailoverChainRunner` с инжектируемым `sleepProvider` и `CognitiveStepTelemetryReport`), `Caching/` (`3` файла 5-контурного кэша), `MCP/` (`7` файлов со строгой капсуляцией `internal import MCP`).
   - `Execution/Permissions/` (`2` файла), `Execution/Tools/` (`12` файлов, включая `BrowserToolExecutors` + `+Actions` и `DelegateSubagentToolExecutor`), `Execution/Runners/` (`9` файлов ReAct Loop и когнитивного графа `[THK] ⇄ [DEC] → [EXC]`).
   - `Kernel/Catalog/` (`2` файла), `Kernel/Subagents/` (`7` файлов), `Kernel/` (`5` когезивных файлов актора `AgentKernel`: базовое ядро, `+TurnExecution`, `+EventAndTelemetryRecording`, `+CheckoutAndUndo`, `+SubagentLifecycle`) и `Kernel/Orchestration/` (`4` чистых `nonisolated` фасада: `RuntimeTurnOrchestrator`, `RuntimeMCPManagementService`, `RuntimeSlashAndMentionService`, `RuntimeSandboxPolicyService`).
6. **Модульные тесты Фазы 2 (`32` файла, `121` `@Test` в `31` `@Suite`):**
   - `PlatformServicesTests` (`8` тестов / `2` сьюта), `EngineContextTests` (`8` тестов / `3` сьюта), `EngineSandboxTests` (`35` тестов / `7` сьютов), `EngineRuntimeTests` (`70` тестов / `19` сьютов).
   - Суммарно по пакету `AgenticFactoryKit` (Фазы 0–2): **`219` проходящих тестов в `63` сьютах** (`216` боевых headless-тестов + `3` smoke-таргета будущих UI-фаз), холодная чистая сборка `swift package clean && swift build --build-tests` завершается с **`0 errors, 0 warnings`**.

### 6.2. Ключевые архитектурные решения `As-Built` для стыковки с Фазами 3–4
- **Чистые `@Sendable (...) async -> Void` колбэки стриминга и прогресса:** все замыкания обратной связи в `Execution/Runners/*`, `Kernel/*` и `Subagents/*` объявлены как `nonisolated @Sendable (...) async -> Void` (`0` `@MainActor` в `EngineRuntime` за пределами приватных адаптеров к `BrowserSessionRegistry`). На Фазе 4 `@MainActor @Sendable`-замыкания из `PresentationState` бесшовно передаются в эти параметры благодаря правилам конверсии Swift 6.
- **5-частная декомпозиция `AgentKernel` и детерминированный `Stop`-хук:** из `AgentKernel+TurnExecution.swift` по границе `SRP` выделен `AgentKernel+EventAndTelemetryRecording.swift` (`148` строк), а вызов `dispatchStopHooks` переведён с неструктурированного `Task` в `defer` на детерминированный `await` перед завершением хода.
- **Протокольный мост `HardenedWebViewProviding`:** в `EngineSandbox/BrowserSandbox/HardenedWebViewSessionController.swift` объявлен `@MainActor package protocol HardenedWebViewProviding: HardenedWebViewSessionControlling`, предоставляющий `var webView: WKWebView { get }` для будущего окна takeover-просмотра на Фазе 4 без утечки `import WebKit` в `Domain`.

### 6.3. Зафиксированные инварианты оркестрации для Фаз 3–5
- **Правило `1 слайс = 1 свежий сабагент` (`steps > 60`):** переиспользование тёплого инстанса сабагента поверх уже накопленного контекста (`>60` шагов) приводит к авто-компакции посередине следующего слайса; каждый вертикальный слайс выполняется строго свежим инстансом.
- **AST-фильтрация заголовков (`slice_api_header.md`):** подача сабагенту авто-сгенерированного `.swiftinterface`-среза зависимых модулей полностью устраняет холостые чтения чужих исходников и позволяет собирать таргеты с первой попытки (`0 errors, 0 warnings`).
