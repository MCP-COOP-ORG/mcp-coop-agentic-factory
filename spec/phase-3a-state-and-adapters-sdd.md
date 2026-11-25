# SDD Спецификация Фазы 3A: Невизуальный Мост UI, Реактивные Сторы и Гексагональные Адаптеры (`DesignSystem` Core, `PresentationState`, `AppComposition`)

> **Документ:** Phase 3A Implementation Specification (Pre-Redesign Foundation)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md) (Разделы 3–5, 7–9)
> **Предшествующий фундамент:** [phase-1-foundation-domain-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-1-foundation-domain-sdd.md), [phase-2-headless-engine-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-2-headless-engine-sdd.md)
> **Целевые таргеты:** `DesignSystem` (невизуальное ядро), `PresentationState`, `AppComposition` (новый таргет внутри `AgenticFactoryKit`), `App/` (`AgenticFactoryApp`), `DesignSystemTests`, `PresentationStateTests`, `AppCompositionTests`
> **Статус:** `✅ Completed`

---

## 1. Цель и границы скоупа (`Objective & Scope`)

### 1.1. Инженерная цель
Полностью закрыть невизуальную инфраструктуру интерфейса, реактивный слой состояния `@Observable` и боевые гексагональные адаптеры между готовым headless-движком (`EngineRuntime`, `EngineSandbox`, `EngineContext`, `PlatformServices`) и слоем представления **до начала сильного визуального редизайна**. По завершении Фазы 3A 100% технической начинки приложения протестировано и сшито воедино, а каждый будущий виджет редизайна может верстаться в Xcode `#Preview` за доли секунды поверх готовых `.previewMock`-сторов без написания «одноразовой» вёрстки старого дизайна.

### 1.2. Входит в скоуп (`In Scope`)
- **`DesignSystem` (только невизуальное ядро):**
  - `Localization/Resources/Localizable.xcstrings` (полный словарь переводов `en`/`ru` через `Bundle.module`).
  - `Localization/LanguageManager.swift` (`@Observable` менеджер локали на базе `Domain.AppLanguageCode` и `AppProfileStoring`).
  - Нарезанный по `SRP` каталог `Localization/AppStrings*.swift` (точка входа + локализаторы доменных ошибок, `RuntimeDiagnosticCode`, субагентов, песочницы, моделей/MCP и контуров `/` и `@` без старых экранных лейблов `Sidebar`/`Inspector`).
  - `Accessibility/AppAccessibilityIDs.swift` (корневое пространство имён + идентификаторы технического Smoke-экрана) и `Accessibility/AppShortcutsAndFocus.swift` (хоткеи `AppShortcuts`, `AppWindowFocus` и семантичные протоколы `FocusedValues`).
- **`PresentationState` (`8` независимых `@Observable`-сторов + порты `Struct Witnesses` + `.previewMock`):**
  - `ModalRouter`, `SettingsStore`, `ProjectsStore`, `ChatSessionStore`, `PromptComposerStore` (отделён от `ChatSessionStore` для защиты `AttributeGraph` при печати и свободы компоновки инпута в редизайне), `OrchestrationStore`, `SourceControlStore`, `DiagnosticsStore` и корневой реестр `WorkbenchStateContainer`.
- **`AppComposition` (новый таргет в `Packages/AgenticFactoryKit/Package.swift`):**
  - Внутренняя сборка боевых адаптеров (`package`-доступ ко всем `272` файлам Фаз 1–2 без перекраски в `public`), транслятор фоновых событий `RuntimeEventStreamBinder` и единственная узкая `public`-граница пакета для `App/`: `AppEnvironmentContainer` и компактный технический стенд `BootstrapSmokeDiagnosticsView`.
- **Тонкая оболочка `App/` (`AgenticFactoryApp`):**
  - Обновление `App/Composition/AppBootstrapper.swift` и `App/Entry/AppRootView.swift` для живого запуска параллельного `.app` поверх `AppComposition`.
- **Модульные и интеграционные тесты (`Swift Testing`):**
  - `DesignSystemTests`, `PresentationStateTests`, `AppCompositionTests`.

### 1.3. Вне скоупа (`Out of Scope — STRICTLY FORBIDDEN`)
- Визуальные палитры цветов, типографика, сетка отступов, UI-примитивы (`Primitives/`, `Patterns/`, `Shell/`, `Gallery/`) и экраны `Feature*` — они создаются начисто на следующем этапе **визуального редизайна (Фаза 3B / 4B)**.
- Старый монолит `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и граф `.context/` — **строго `read-only` до Фазы 5**.

---

## 2. Правила компилятора Swift 6.2 для `uiSwiftSettings` (`Zero-Defect Guardrails`)

> [!IMPORTANT]
> В отличие от `nonisolated`-таргетов Фаз 1–2, модули `DesignSystem`, `PresentationState`, `AppComposition` и их тесты используют профиль `uiSwiftSettings` с включённым **`.defaultIsolation(MainActor.self)`** (`SE-0466`).

### 2.1. Специфика `.defaultIsolation(MainActor.self)` и `Struct Witnesses`
1. **Неявный `@MainActor` по умолчанию:** все `class`, `struct`, `enum`, `protocol`, `static let` и `@Suite` внутри `DesignSystem`, `PresentationState`, `AppComposition` и их тестов по умолчанию изолированы на `@MainActor`. Не загромождайте объявления избыточным атрибутом `@MainActor` там, где дефолтная изоляция модуля уже действует.
2. **Шаблон порта `*ActionPort` (`Struct Witness`):**
   - Структуры портов в `PresentationState` остаются в дефолтной изоляции модуля (`@MainActor`), что позволяет `@Observable`-сторам вызывать `try await port.someAction(...)` напрямую без `Sendable`-трения, боевым адаптерам в `AppComposition` — бесшовно делать `await` в фоновые акторы `EngineRuntime`, а юнит-тестам — захватывать обычные локальные переменные в 2 строки без `MutexBox`:
   ```swift
   package struct ProjectsActionPort {
       package var loadCatalog: () async throws -> (projects: [ProjectSpace], standaloneSessions: [AgentSession])
       package var createScratchSession: () async throws -> AgentSession
       // ...
       package init(
           loadCatalog: @escaping () async throws -> (projects: [ProjectSpace], standaloneSessions: [AgentSession]),
           createScratchSession: @escaping () async throws -> AgentSession
       ) {
           self.loadCatalog = loadCatalog
           self.createScratchSession = createScratchSession
       }

       package static let noop = Self(
           loadCatalog: { ([], []) },
           createScratchSession: { ... }
       )
       package static let previewMock = Self(...)
   }
   ```
3. **Строгий `SE-0409` (`InternalImportsByDefault`):**
   - Писать `package import <Module>` **ТОЛЬКО** если типы `<Module>` напрямую присутствуют в `package`-сигнатурах объявлений этого файла.
   - Писать `public import SwiftUI` **ТОЛЬКО** в файле `BootstrapSmokeDiagnosticsView.swift` (чьё свойство `public var body: some View` экспортирует `SwiftUI.View` наружу в `App/`). Во всех остальных файлах избегать лишних `package`/`public` на `import`, чтобы не получить варнинг `UnusedImportAccess`.
4. **Строгий `ExistentialAny` и запрет дублирующего модификатора в `extension`:**
   - Везде писать `any Error`, `any AppProfileStoring`, `any WindowSearchCommandHandling`.
   - Внутри `package extension Foo { ... }` или `public extension Bar { ... }` **запрещено** повторно писать `package` или `public` перед методами и свойствами.
5. **Строгие межмодульные стены:**
   - В **`PresentationState`** запрещены импорты `SwiftUI`, `AppKit`, `WebKit`, `DesignSystem`, `SystemHarness`, `PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime`. Разрешены **только** `Foundation`, `Observation`, `Domain` (+ `CommonFoundation` при необходимости).
   - В **`DesignSystem`** запрещены импорты `Engine*`, `PlatformServices`, `SystemHarness`, `PresentationState`. Локальный `internal import AppKit` разрешён **только** в `AppShortcutsAndFocus.swift` для сброса `NSApp.keyWindow?.makeFirstResponder(nil)`.
   - Во всех SPM-таргетах **строго запрещён `Bundle.main`** — ресурсы читаются исключительно через **`Bundle.module`**.

---

## 3. Стандарты `SRP`, `Zero-Hardcode` и `ABOUTME`

1. **Запрет Бог-файлов (`<400–450` строк, жёсткий потолок `500` строк):**
   - Ни один файл `AppStrings`, стор `PresentationState` или сборщик `AppComposition` не имеет права превращаться в свалку.
   - `AppStrings.swift` выступает исключительно как тонкое корневое пространство имён (`~50` строк) с функцией резолвинга ключа через `LanguageManager` / `Bundle.module`; все переводы разнесены по тематическим доменным файлам `AppStrings+<Contour>.swift` (`<250` строк каждый).
2. **Zero-Hardcode:**
   - Все ключи `.xcstrings`, префиксы `accessibilityIdentifier`, константы лимитов логов/таймаутов и имена переменных окружения выносятся в типизированные `private enum ...Tokens`.
3. **Обязательная 4-строчная шапка `ABOUTME`:**
   Каждый `.swift`-файл в `Packages/AgenticFactoryKit/{Sources,Tests}` обязан начинаться со строк 1–4:
   ```swift
   // ABOUTME: <Target>/<SubfolderOrFile>.swift
   // ROLE: <Одно лаконичное предложение о конкретной функциональной роли файла>.
   // BOUNDARIES: <Что запрещено добавлять сюда>.
   // CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (<Раздел/Слайс>)
   ```

---

## 4. Топологическая карта слайсов (`Implementation Slices`)

### Веха 1: Невизуальная база `DesignSystem` (`Слайс 3A.1`)

#### Подготовка Координатора перед запуском сабагента (`0` токенов LLM)
1. Скопировать `agentic-factory/Localizable.xcstrings` -> `Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/Resources/Localizable.xcstrings`.
2. Обновить таргет `DesignSystem` в `Packages/AgenticFactoryKit/Package.swift`: добавить `resources: [.process("Localization/Resources")]` (убрав `"Localization/Resources/README.md"` из `exclude`, если конфликтует с `.process`, или переместив/оставив корректный `exclude`) и зависимость `"DesignSystem"` + `"Domain"` в `DesignSystemTests`.

#### Состав `Слайса 3A.1` (`9` исходных файлов + `2` тестовых файла)
1. `Sources/DesignSystem/Localization/LanguageManager.swift`:
   - `@Observable package final class LanguageManager`, работающий напрямую с `Domain.AppLanguageCode` (`package typealias AppLanguage = AppLanguageCode`, `DRY`) и опциональным `any AppProfileStoring` (`profileStore?.languageCode`).
   - Вычисляет `activeLocale: Locale`, `resolvedLanguageCode: String` (`en` или `ru` с учётом `Locale.preferredLanguages` в режиме `.system`) и `activeBundle: Bundle` **строго через `Bundle.module.path(forResource: code, ofType: "lproj") ?? Bundle.module`** (`0` `Bundle.main`).
   - Предоставляет `package func localized(_ key: String, defaultValue: String) -> String` (регистрируя чтение `currentLanguage` для `@Observable`) и форматирующий хелпер `localizedFormat(_ key: String, defaultValue: String, _ arguments: any CVarArg...) -> String`.
2. `Sources/DesignSystem/Localization/AppStrings.swift`:
   - Тонкая точка входа `package enum AppStrings` с базовыми хелперами чтения из переданного `LanguageManager` (или статического дефолтного инстанса на `Bundle.module`), названиями языков (`AppLanguageCode.english / .russian / .system`) и под-неймспейсом Smoke-экрана (`AppStrings.Smoke`).
3. Доменные `SRP`-расширения локализации (`<250` строк каждое, используют существующие ключи в `Localizable.xcstrings` с точным английским `defaultValue` фолбэком):
   - `Localization/AppStrings+DomainErrors.swift` — человекочитаемая локализация всех ошибок `Domain/Errors/*` (`LLMRuntimeError`, `SandboxExecutionError`, `AgentToolValidationError`, `BrowserSandboxError`, `SystemHarnessDatasetLoaderError`, `VoiceInputFailureReason`, `AgentArtifactSecurityWarning`).
   - `Localization/AppStrings+RuntimeDiagnostics.swift` — локализация всех `19` кейсов `RuntimeDiagnosticCode` на `en`/`ru`.
   - `Localization/AppStrings+SubagentsAndSandbox.swift` — роли и статусы субагентов (`AgentActorTag`, `SubagentLifecycleState`), тиры `SandboxExecutionTier`, `SandboxRoutingPolicy`, `AgentLocalPermissionMode`, `BrowserNetworkHorizonMode` и причины `BrowserHumanHandoffReason`.
   - `Localization/AppStrings+ModelsAndMCP.swift` — когнитивные слоты `AgentCognitiveNodeKind` (`[THK]/[DEC]/[EXC]`), `AgentEngineeringMode`, `AgentAPIRateLimitMode`, статусы и транспорт `MCP`.
   - `Localization/AppStrings+SlashAndAtMentions.swift` — категории и бейджи `/` слэш-команд и `7` контуров `@`-меншенов.
4. `Sources/DesignSystem/Accessibility/AppAccessibilityIDs.swift`:
   - Компактный корневой `package enum AppAccessibilityIDs` с под-неймспейсом `Smoke` (для технического стенда Фазы 3A) и чистыми билдерами параметризованных ID, готовый к расширению по фичам в редизайне.
5. `Sources/DesignSystem/Accessibility/AppShortcutsAndFocus.swift`:
   - `AppShortcuts` (`KeyEquivalent`-константы глобальных хоткеев), `AppWindowFocus` (`internal import AppKit` для `resignKeyWindowFirstResponder()`), семантичные протоколы фокуса `NavigationSearchCommandHandling` и `BottomDockCommandHandling` (без привязки к слову `Sidebar`) и ключи `@Entry` в `FocusedValues`.
6. Удалить заглушки Фазы 0 `Sources/DesignSystem/DesignSystemModule.swift` и `Tests/DesignSystemTests/DesignSystemTests.swift`.
7. **Тесты `Tests/DesignSystemTests/` (`2` файла):**
   - `StringCatalogParityTests.swift` — загружает сырой JSON `Localizable.xcstrings` (или проверяет скомпилированные `.lproj` бандлы `en` и `ru` в `Bundle.module`), удостоверяясь, что оба языковых бандла присутствуют, непустые и возвращают различающиеся `en`/`ru` переводы.
   - `LanguageManagerAndDiagnosticsLocalizationTests.swift` — проверяет живое переключение `.english <-> .russian <-> .system`, запись в мок `AppProfileStoring`, а также непустую локализацию на обоих языках для всех кейсов `RuntimeDiagnosticCode` и доменных ошибок.

---

### Веха 2: Реактивные сторы и порты `PresentationState` (`Слайсы 3A.2a` и `3A.2b`)

#### Слайс `3A.2a` — Навигация, Настройки, Проекты, Диалог и Инпут (`5` сторов + порты + тесты)
1. `Sources/PresentationState/ModalRouter.swift`:
   - `@Observable package final class ModalRouter`: активный модальный лист `activeSheet: WorkbenchModalDestination?` (`settings`, `diffViewer(sessionID: UUID, initialFilePath: String?)`, `mcpConnectorEditor(MCPServerConfig?)`, `modelEditor(LLMModelConfig?)`, `browserTakeover(sessionID: UUID)`, `shadowDryRunReview(sessionID: UUID)`), стек запросов эскалации прав/хуков `pendingEscalationPrompt: EscalationPromptItem?`, неблокирующий тост/баннер ошибки `activeBanner: WorkbenchAlertBanner?`, методы `present`, `dismiss`, `enqueueEscalation`, `resolveCurrentEscalation`.
2. `Sources/PresentationState/SettingsStore.swift`:
   - `SettingsActionPort` (`loadSettingsSnapshot`, `updateProfilePreference`, `saveModel`, `deleteModel`, `saveAPIKey`, `deleteAPIKey`, `hasAPIKey`, `detectInstalledIDEs`, `pickCustomIDE`) с `.noop` и `.previewMock`.
   - `@Observable package final class SettingsStore`: хранит `themeMode`, `languageCode`, `engineeringMode`, `contextGraphMode`, `apiRateLimitMode`, `sandboxRoutingPolicy`, `autoCleanEmptyScratchSessions`, `externalIDE`, `installedIDEs`, `models: [LLMModelConfig]`, `configuredAPIKeyModelIDs: Set<UUID>`, методы загрузки, сохранения и синхронного переключения режимов.
3. `Sources/PresentationState/ProjectsStore.swift`:
   - `ProjectsActionPort` (`loadCatalog`, `pickAndCreateProject`, `createProjectAtURL`, `removeProject`, `createProjectSession`, `createScratchSession`, `renameSession`, `setSessionPinned`, `setSessionArchived`, `deleteSession`, `promoteScratchSessionToProject`) с `.noop` и `.previewMock`.
   - `@Observable package final class ProjectsStore`: хранит `projects: [ProjectSpace]`, `sessionsByProjectID: [UUID: [AgentSession]]`, `standaloneSessions: [AgentSession]`, `selectedSessionID: UUID?`, `searchQuery: String`, `expandedProjectIDs: Set<UUID>`, вычисляемые отфильтрованные коллекции (закреплённые, активные, архивные) и методы мутации каталога.
4. `Sources/PresentationState/ChatSessionStore.swift`:
   - `ChatSessionActionPort` (`loadSessionTimeline`, `sendTurn`, `cancelActiveTurn`, `rollbackToCheckpoint`, `resolveGrillMeAnswer`) с `.noop` и `.previewMock`.
   - `@Observable package final class ChatSessionStore`: хранит `activeSession: AgentSession?`, `messages: [ConversationMessage]`, `events: [AgentSessionEvent]`, `checkpoints: [WorkspaceCheckpointMetadata]`, `isStreaming: Bool`, `streamingAssistantText: String`, `streamingReasoningText: String`, `activeCognitiveNode: AgentCognitiveNodeKind?`, `lastErrorDescription: String?`, а также чистые приёмники фоновых событий (`applySessionEvent`, `applyStreamingDelta`, `finishStreamingTurn`).
5. `Sources/PresentationState/PromptComposerStore.swift`:
   - `PromptComposerActionPort` (`loadAutocompleteCatalogs`, `resolveAtMentionsPreview`, `startVoiceDictation`, `stopVoiceDictation`, `pickAttachmentFiles`) с `.noop` и `.previewMock`.
   - `@Observable package final class PromptComposerStore`: полностью изолирует ввод текста `draftText: String` от `ChatSessionStore`, управляет `slashQuery: String?`, `filteredSlashCommands: [SlashCommandDescriptor]`, `atMentionQuery: String?`, `filteredAtMentions: [AtMentionCandidate]`, `attachedMentions: [AtMentionSelection]`, `fileAttachments: [PromptContextAttachment]`, `isRecordingVoice: Bool`, `isReadOnlyStickyMode: Bool` и методом `consumeSubmissionPayload() -> PromptSubmissionPayload?`.
6. **Тесты `Tests/PresentationStateTests/` (Часть 1 — `2–3` файла):**
   - Удаление старого `PresentationStateTests.swift`.
   - Юнит-тесты `ModalRouter`, `SettingsStore`, `ProjectsStore`, `ChatSessionStore` и `PromptComposerStore` на `KISS`-замыканиях (фильтрация проектов/чатов, очередь эскалаций, стриминг и откат чекпоинтов, автодополнение `/` и `@`, сброс черновика при отправке).

#### Слайс `3A.2b` — Оркестрация, Git/Diff, Диагностика и Контейнер сторов (`4` файла + тесты)
1. `Sources/PresentationState/OrchestrationStore.swift`:
   - `OrchestrationActionPort` (`loadOrchestrationState`, `assignModelToSlot`, `removeModelFromSlot`, `toggleHarnessBinding`, `refreshContextGraph`, `syncMCPServers`, `saveMCPServerConfig`, `deleteMCPServerConfig`, `saveMCPSecret`, `setSubagentManualOverride`) с `.noop` и `.previewMock`.
   - `@Observable package final class OrchestrationStore`: хранит `activeAgent: AgentManifest?`, привязки моделей к слотам `[THK]/[DEC]/[EXC]`, `subagentStates: [AgentActorTag: SubagentLifecycleState]`, `subagentContexts: [AgentActorTag: SubagentWorkingContextSnapshot]`, `harnessCatalog: HarnessCatalogSnapshot?`, `contextGraphSnapshot: ContextGraphSnapshot?`, `mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot]`, `sessionTelemetry: AgentSessionTelemetrySnapshot` и `telemetryByAgent`.
2. `Sources/PresentationState/SourceControlStore.swift`:
   - `SourceControlActionPort` (`scanWorkspaceChanges`, `loadFileDiff`, `revertFile`, `revertAllChanges`, `switchCheckoutIsolation`, `pushCurrentBranch`, `runShadowDryRun`, `applyShadowDryRun`, `discardShadowDryRun`) с `.noop` и `.previewMock`.
   - `@Observable package final class SourceControlStore`: хранит `changedFiles: [AgentChangeItem]`, `directoryTree: [AgentChangeDirectoryNode]`, `unpushedCommits: [GitUnpushedCommitItem]`, `currentBranchName: String?`, `checkoutMode: WorkspaceCheckoutIsolationMode`, `activeDiffDocument: AgentFileDiffDocument?`, `isScanningOrReverting: Bool` и статус спекулятивного `ShadowWorkspaceDryRun`.
3. `Sources/PresentationState/DiagnosticsStore.swift`:
   - `DiagnosticsActionPort` (`loadLogsAndArtifacts`, `revealArtifactInFinder`, `deleteQuarantinedArtifact`, `setBrowserInteractiveTakeover`, `closeBrowserSession`) с `.noop` и `.previewMock`.
   - `@Observable package final class DiagnosticsStore`: хранит `logs: [AgentSessionEvent]` (newest-first с фильтрацией по `selectedActorFilter: AgentActorTag?` и `minimumSeverity`), `artifacts: [AgentArtifactItem]` (с фильтром категории), `browserHostFacts: BrowserHostFactsSnapshot?`, `isBrowserTakeoverActive: Bool` и методы приёма новых логов/артефактов/фактов браузера в реальном времени.
4. `Sources/PresentationState/WorkbenchStateContainer.swift`:
   - Единый `@Observable package final class WorkbenchStateContainer`, агрегирующий все `8` сторов (`modalRouter`, `settings`, `projects`, `chatSession`, `promptComposer`, `orchestration`, `sourceControl`, `diagnostics`) с фабриками `.noop` и `.previewMock` (наполненной согласованными демо-проектами, чатом, моделями, диффами и логами для мгновенного запуска будущей витрины редизайна).
   - Удаление заглушки `Sources/PresentationState/PresentationStateModule.swift`.
5. **Тесты `Tests/PresentationStateTests/` (Часть 2 — `2` файла):**
   - Юнит-тесты `OrchestrationStore`, `SourceControlStore`, `DiagnosticsStore` и целостности `WorkbenchStateContainer.previewMock`.

---

### Веха 3: Боевые адаптеры `AppComposition` и Smoke-стенд `AgenticFactoryApp` (`Слайс 3A.3` + `Волна 3A.4`)

#### Состав `Слайса 3A.3` (`7` файлов в `AppComposition` + `2` файла в `App/` + тесты)
1. **Обновление `Packages/AgenticFactoryKit/Package.swift`:**
   - Добавить `"AppComposition"` в массив `targets` библиотечного продукта `AgenticFactoryKit`.
   - Добавить `.target(name: "AppComposition", dependencies: ["Domain", "CommonFoundation", "SystemHarness", "PlatformServices", "EngineSandbox", "EngineContext", "EngineRuntime", "PresentationState", "DesignSystem"], exclude: ["README.md"], swiftSettings: uiSwiftSettings)` (+ создать краткий `Sources/AppComposition/README.md` и `Tests/AppCompositionTests/README.md`).
   - Добавить `.testTarget(name: "AppCompositionTests", dependencies: ["AppComposition", "PresentationState", "DesignSystem", "Domain", "EngineRuntime", "EngineSandbox"], exclude: ["README.md"], swiftSettings: uiSwiftSettings)`.
2. **Файлы `Sources/AppComposition/` (`<380` строк каждый):**
   - `RuntimeServiceGraph.swift` — инициализирует боевой граф сервисов Фаз 1–2 (`AppProfileStore`, `MacOSKeychainService`, `SpeechAnalyzerService`, `WorkspaceSystemService`, `ModelCatalogStore`, `AgentCatalogStore`, `ProjectConfigStore`, `AgentEventBus`, `JSONLSessionEventStore`, `JSONLTelemetryStore`, `SessionArtifactStore`, `ScratchWorkspaceProvider`, `WorkspaceSnapshotService`, `WorkspaceChangesScanner`, `WorkspaceFileDiffProvider`, `WorkspaceChangesRevertService`, `ShadowWorkspaceDryRunService`, `SandboxProcessRunner`, `BrowserSessionRegistry`, `WorkspaceContextGraphScanner`, `SessionCatalogService`, `AgentKernel` и 4 оркестрационных фасада `RuntimeTurnOrchestrator`, `RuntimeMCPManagementService`, `RuntimeSlashAndMentionService`, `RuntimeSandboxPolicyService`). Поддерживает кастомный `profileRootURL: URL?` (или переменную окружения `MCP_COOP_PROFILE_ROOT`) и изолированный `UserDefaults` для чистых интеграционных тестов без мусора в `~/.mcp-coop/`.
   - `LiveProjectsAndSettingsPorts.swift` — фабрики боевых `SettingsActionPort` и `ProjectsActionPort` поверх `AppProfileStore`, `ModelCatalogStore`, `MacOSKeychainService`, `WorkspaceSystemService` и `SessionCatalogService`.
   - `LiveChatAndComposerPorts.swift` — фабрики боевых `ChatSessionActionPort` и `PromptComposerActionPort` поверх `AgentKernel`, `RuntimeTurnOrchestrator`, `RuntimeSlashAndMentionService` и `SpeechAnalyzerService`.
   - `LiveOrchestrationAndInspectorPorts.swift` — фабрики боевых `OrchestrationActionPort`, `SourceControlActionPort` и `DiagnosticsActionPort` поверх `RuntimeMCPManagementService`, `RuntimeSandboxPolicyService`, `WorkspaceContextGraphScanner`, `SessionArtifactStore` и `BrowserSessionRegistry`.
   - `RuntimeEventStreamBinder.swift` — подписывается на `AgentEventBus` и координирует переключение активной сессии (`projects.selectedSessionID` -> перезагрузка таймлайна чата, диффов, логов, артефактов и оркестрации в сторах `WorkbenchStateContainer`) с корректной отменой `Task` в `tearDown()`.
   - `AppEnvironmentContainer.swift` — узкий `public final class AppEnvironmentContainer` (`@Observable`), скрывающий внутренний `RuntimeServiceGraph`, `LanguageManager` и `WorkbenchStateContainer`, предоставляющий `public init(profileRootURL: URL? = nil)` и `public func bootstrap() async`.
   - `BootstrapSmokeDiagnosticsView.swift` — компактная `public struct BootstrapSmokeDiagnosticsView: View` (`public import SwiftUI`), отображающая живые метрики из `WorkbenchStateContainer` и `LanguageManager` (число загруженных моделей, проектов и сессий, активную локаль, переключатель `EN / RU` и кнопку создания тестовой `Scratch`-сессии с `AppAccessibilityIDs.Smoke`).
3. **Обновление `App/` (`AgenticFactoryApp`):**
   - `App/Composition/AppBootstrapper.swift` (`~20` строк): хранит `let environment = AppEnvironmentContainer()`.
   - `App/Entry/AppRootView.swift` (`~25` строк): рендерит `BootstrapSmokeDiagnosticsView(container: bootstrapper.environment)` и запускает `.task { await bootstrapper.environment.bootstrap() }`.
4. **Интеграционные тесты `Tests/AppCompositionTests/` (`1–2` файла):**
   - Проверяют инициализацию `AppEnvironmentContainer(profileRootURL: tempDir)` на изолированном `UserDefaults`, первичный `bootstrap()`, создание живой `Scratch`-сессии через `ProjectsStore` -> `SessionCatalogService` / `AgentKernel`, реактивное обновление списка сессий/логов в сторах и живое переключение языка `LanguageManager` (`EN <-> RU`) без обращения к реальному `~/.mcp-coop/`.

---

### Волна `3A.4`: Сквозной финальный гейт Координатора (без сабагентов)
1. `swift package --package-path Packages/AgenticFactoryKit clean && swift build --package-path Packages/AgenticFactoryKit --build-tests` -> **`0 errors, 0 warnings`**.
2. `swift test --package-path Packages/AgenticFactoryKit` -> **100% зелёные тесты** по всем модулям пакета.
3. `xcodebuild -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -configuration Debug build` -> **`BUILD SUCCEEDED` (`0 warnings`)**.
4. Сквозной статический и архитектурный аудит `phase3a_tools.py audit`, обновление статуса SDD и squash-коммит по явному апруву пользователя.

---

## 5. Критерии приёмки Фазы 3A (`Acceptance Criteria`)

- **`AC-1` (Чистота гексагональных границ):** `PresentationState` не содержит ни одного импорта `SwiftUI`, `AppKit`, `DesignSystem` или `Engine*`; `DesignSystem` не зависит от `Engine*` и `PresentationState`; ни один из `272` файлов Фаз 1–2 не загрязнён модификатором `public` ради `App/`.
- **`AC-2` (Автономность `Bundle.module` и `SRP` локализации):** `Localizable.xcstrings` работает строго через `Bundle.module` (`0` `Bundle.main`), `100%` ключей `en`/`ru` валидны, а файлы `AppStrings*` нарезаны по `SRP` (`<250` строк каждый, `0` Бог-файлов).
- **`AC-3` (Изоляция инпута и готовность к `#Preview` редизайна):** все `8` `@Observable`-сторов снабжены `*ActionPort` (`Struct Witnesses`) и богатыми фабриками `.previewMock` (`WorkbenchStateContainer.previewMock`); `PromptComposerStore` полностью отделён от `ChatSessionStore`.
- **`AC-4` (Живая склейка `AppComposition` и сборка `AgenticFactoryApp`):** боевые адаптеры связывают сторы с фасадами `EngineRuntime`, интеграционные тесты во временной песочнице зелёные, а схема `AgenticFactoryApp` собирается через `xcodebuild` с рабочим Smoke-экраном.
- **`AC-5` (`Zero-Warnings Build` и гигиена `<500` строк):** сборка `swift build --build-tests` и `xcodebuild -scheme AgenticFactoryApp` даёт **`0 errors, 0 warnings`**, все файлы `<500` строк и снабжены 4-строчными `ABOUTME`-шапками, `agentic-factory*` и `.context/` не затронуты (`0` изменений).

---

## 6. Сводка фактической реализации (`As-Built Summary`)

- **Объём поставки Фазы 3A:** `39` новых/обновлённых Swift-файлов в `AgenticFactoryKit` (`31` исходный файл + `8` тестовых сьютов) + `Localizable.xcstrings` (`556` ключей, 100% паритет `en`/`ru` в `Bundle.module`) + `3` тонких файла в `App/` (`56` строк суммарно: `AgenticFactoryApp.swift` — `18`, `AppRootView.swift` — `25`, `AppBootstrapper.swift` — `13`).
- **Модули и ключевые результаты:**
  - `DesignSystem` (невизуальное ядро, `10` файлов + `Localizable.xcstrings`, макс. `311` строк): `LanguageManager` на `Bundle.module`, `SRP`-нарезка `AppStrings` (`+DomainErrors`, `+RuntimeDiagnostics`, `+SubagentsAndSandbox`, `+ModelsAndMCP`, `+SlashAndAtMentions`, `+WorkspaceAndSettingsDomain`), `AppAccessibilityIDs` и `AppShortcutsAndFocus` (`8/8` тестов в `2` сьютах).
  - `PresentationState` (`14` файлов, макс. `417` строк, `0` импортов `SwiftUI`/`AppKit`/`DesignSystem`/`Engine*`): `8` независимых `@Observable`-сторов (`ModalRouter`, `SettingsStore`, `ProjectsStore`, `ChatSessionStore`, полностью изолированный `PromptComposerStore`, `OrchestrationStore`, `SourceControlStore`, `DiagnosticsStore`), порты `*ActionPort` (`Struct Witnesses` с явной изоляцией `@MainActor` по `SE-0461`), богатые `.previewMock`-данные и реестр `WorkbenchStateContainer` (`18/18` тестов в `5` сьютах).
  - `AppComposition` (`7` файлов, макс. `408` строк) + `App/` (`3` файла): боевой граф `RuntimeServiceGraph` с полной изоляцией `profileRootURL` / `MCP_COOP_PROFILE_ROOT`, адаптеры всех `7` портов, реактивный `RuntimeEventStreamBinder` поверх `AgentEventBus`, узкая `public`-граница (`AppEnvironmentContainer` + `BootstrapSmokeDiagnosticsView`) без единой `public`-утечки в `272` файла Фаз 1–2 (`5/5` интеграционных тестов в `AppCompositionTests`).
- **Финальные гейты (`Волна 3A.4`):**
  - `swift build --package-path Packages/AgenticFactoryKit --build-tests` — **`0 errors, 0 warnings`**.
  - `swift test --package-path Packages/AgenticFactoryKit` — **`248/248` тестов зелёные (`69` сьютов)**.
  - `xcodebuild -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -configuration Debug build` — **`BUILD SUCCEEDED` (`0 warnings`)**.
  - Статический и архитектурный аудит `phase3a_tools.py audit` — **`0 issues`**, `agentic-factory*`, `.context/` и модули Фаз 1–2 — **`0` изменений**.
