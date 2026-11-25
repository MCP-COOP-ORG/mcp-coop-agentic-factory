# Отчёт Principal-аудита архитектуры и инженерии (`App/` + `AgenticFactoryKit`)

> **Роль аудитора:** Principal Software Architect & Principal Swift 6.2 / macOS Engineer  
> **Объект аудита:** `App/` + `Packages/AgenticFactoryKit/` (`Package.swift`, `Sources/*`, `Tests/*`)  
> **Режим:** Strict Read-Only (`0` изменений в коде, легаси-контуры `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и `.context/` не затронуты)  
> **Базовые эталоны:** [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md), [phase-4-features-and-workbench-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-4-features-and-workbench-sdd.md), [AGENTS.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.agents/plugins/mcp-coop/rules/AGENTS.md)

---

## 1. Executive Summary и Архитектурный Scorecard

### Общий вердикт
Модульная рефакторинг-архитектура **`AgenticFactoryKit` + `App`** выполнена на **высоком инженерном уровне**: компиляторные границы слоёв (`AC-1..AC-8`), строгий режим Swift 6.2 (`ExistentialAny`, `InternalImportsByDefault`, `NonisolatedNonsendingByDefault`, `.defaultIsolation(MainActor.self)` для UI), изоляция тяжёлых SDK (`MCP`, `SwiftTerm`, `STTextView`) и развязка `PresentationState` от `Engine*` соблюдены **на 100%**.

При этом аудит выявил **1 дефект уровня `P0`** (`fatalError` в загрузчике `SystemHarness`, зафиксированный также `kit-dev-tools.py audit`), **6 структурных/редизайновых долгов `P1`** (включая 2 крупных кросс-модульных дубля в `EngineContext`/`EngineRuntime` и `EngineSandbox`/`SystemHarness`, а также 20 локальных `enum Symbols` в `Feature*`, обходящих `AppSymbols`) и **4 гигиенических замечания `P2`** (включая `169` временных ссылок `spec/phase-*` / `Слайс` в `// CONTEXT:`-шапках и пустой ключ `""` в `Localizable.xcstrings`).

### Оценка по слоям (`X / 10`)

| Слой / Таргеты | Оценка | Краткое обоснование |
| :--- | :---: | :--- |
| **`CommonFoundation` & `Domain`** | **9.5 / 10** | Чистый `nonisolated`, `0` UI-импортов, `0` `public`-утечек, `Struct Witnesses`, типизированные ошибки. Минус: мелкие дубли в маппинге/форматировании. |
| **`SystemHarness` & `PlatformServices`** | **8.5 / 10** | Строгая изоляция системных API и `Bundle.module`. Минус (**P0**): `fatalError` в `BundledSystemHarnessDatasetLoader.swift#L137` и дубль `AgentCatalog` с `EngineSandbox`. |
| **`EngineSandbox`, `EngineContext`, `EngineRuntime`** | **8.5 / 10** | Честная конкурентность (`MutexBox`, обоснованный `@unchecked Sendable` для `VZVirtualMachine`/`UserDefaults`), `WebKit` строго в `BrowserSandbox/`, `MCP` строго `internal import`. Минусы (**P1**): 100% дубль `formatSliceXML` между `EngineContext` и `EngineRuntime`, дубли в `BrowserToolExecutors`, проглатывание `try?` при установке прав `0o600` в `JSONLTelemetryStore`/`SessionArtifactStore`. |
| **`PresentationState`** | **9.5 / 10** | Чистейший `@MainActor @Observable` слой без импортов `SwiftUI`/`AppKit`/`Engine*`. `ChatTimelineWidget` полностью изолирован от нажатий клавиш в `PromptComposerStore`. Сильное покрытие (73 теста). |
| **`DesignSystem`** | **9.0 / 10** | `0` `Bundle.main`, `0` `AnyView`, безопасный `GeometryReader` только для `Anchor<CGRect>` в `TabbedCardContainer`. Минусы: пустой ключ `""` в `Localizable.xcstrings` и отсутствие токена `theme.modalBackdrop` / `DSDivider` 2pt-варианта. |
| **`Feature*` (7 модулей, 30 файлов)** | **8.5 / 10** | `0` `.bordered`/`.borderedProminent`, `0` нативных `TextField`/`Toggle`/`Picker`, `0` `AnyView`, `0` прямых связей между фичами. Минус (**P1**): 20 файлов заводят локальные `enum Symbols` вместо `AppSymbols`, плюс `.sorted` внутри computed-свойств в `FeatureProjects`/`FeatureOrchestration`. |
| **`AppComposition` & `App/`** | **9.5 / 10** | Ультра-тонкий вход (`AppRootView` 30 строк, `AppBootstrapper` 13 строк), `0` `public`-объявлений вне `AppComposition`, корректная отмена `Task` в `RuntimeEventStreamBinder.stop()`. |

### Таблица соблюдения инвариантов `AC-1..AC-8`

| Инвариант | Статус | Фактический результат проверки |
| :--- | :---: | :--- |
| **`AC-1` (Чистота Foundation/Engine)** | ✅ PASS | `0` импортов `SwiftUI`/`AppKit` в `CommonFoundation`, `Domain`, `SystemHarness`, `EngineContext`, `EngineRuntime`, `PresentationState`. `WebKit`/`AppKit` в `EngineSandbox` локализованы строго в `BrowserSandbox/`. |
| **`AC-2` (Отсутствие `ObservableObject` / `AnyView`)** | ✅ PASS | `0` вхождений `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, `@EnvironmentObject`, `AnyView` во всей новой базе. |
| **`AC-3` (Развязка `Feature*` и `DesignSystem`)** | ✅ PASS | `0` горизонтальных импортов `Feature* <-> Feature*`, `0` импортов `Feature* -> Engine*`, `0` импортов `DesignSystem -> PresentationState`. |
| **`AC-4` (Изоляция SDK и `SE-0409`)** | ✅ PASS | `internal import MCP` только в `EngineRuntime` (4 файла); `internal import SwiftTerm` только в `FeatureTerminal` (1 файл); `internal import STTextView` только в `FeatureSourceControl` (1 файл); `0` `@preconcurrency import`. |
| **`AC-5` (Узкая `public`-граница и тонкий `App/`)** | ✅ PASS | `0` `public`/`open` объявлений вне `AppComposition`. `AppRootView.swift` — `30` строк (`<60`), `AppBootstrapper.swift` — `13` строк, `AgenticFactoryApp.swift` — `24` строки. |
| **`AC-6` (Потолок файлов `<500` строк)** | ✅ PASS | `0` файлов `>= 500` строк среди `337` файлов `App/` + `Sources/` (`69 823` строк). Максимум — `490` строк. |
| **`AC-7` (`Zero-Hardcode` и `Bundle.module`)** | ⚠️ PARTIAL | `0` `Bundle.main` в `Sources/`, `0` `.bordered`/`.system(size:)`. Но в `20` файлах `Feature*` есть локальные `enum Symbols` с сырыми строками SF Symbols, а в `WorkbenchModalHostModifier` — `Color.black`. |
| **`AC-8` (Неприкосновенность легаси и `0` тестов с пропусками)** | ✅ PASS | `git status` подтверждает `0` изменений в `agentic-factory*` и `.context/`. Все `270` тестов в `74` сьютах (`10` тест-таргетов) прошли (`0` ошибок, `0` пропусков). |

---

## 2. Отчёт `Homebrew PMD (CPD)`, `kit-dev-tools.py audit` и метрики размеров

### 2.1. `python3 scripts/kit-dev-tools.py audit` (все 27 таргетов, 387 файлов)
- **Результат:** `FOUND 1 ISSUES`
- **`[FORBIDDEN_DEBUG_CALL]`:** [BundledSystemHarnessDatasetLoader.swift#L137](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/BundledSystemHarnessDatasetLoader.swift#L137) (`fatalError(...)` при провале загрузки датасета из бандла).

### 2.2. `Homebrew PMD 7.29.0 (CPD)`
- **`App/` + `Sources/` (`--minimum-tokens 100`):** выявлено **`6` групп клонов**:
  1. `159 tok (28L)` & `157 tok (22L)` — [ContextGraphTokenEstimator.swift#L115-L246](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphTokenEstimator.swift#L115-L246) ↔ [QueryContextToolExecutor.swift#L232-L336](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/QueryContextToolExecutor.swift#L232-L336) (**реальный `DRY`-дефект**).
  2. `137 tok (18L)` — [AgentCatalogStore.swift#L88-L104](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AgentCatalogStore.swift#L88-L104) ↔ [SystemHarnessDomainBridges.swift#L128-L144](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/SystemHarnessDomainBridges.swift#L128-L144) (**реальный `DRY`-дефект**).
  3. `134 tok (12L)` — [AgentCognitiveGraphRunner.swift#L108](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner.swift#L108) ↔ [AgentReActLoopRunner.swift#L98](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift#L98).
  4. `113 tok (19L)` — [BrowserToolExecutors+Actions.swift#L109](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors+Actions.swift#L109) ↔ `#L177`.
  5. `101 tok (20L)` — [BrowserToolExecutors.swift#L226](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors.swift#L226) ↔ `#L304`.
- **`App/` + `Sources/` (`--minimum-tokens 65`):** **`29` групп клонов** (дополнительно значимые: `EditFileToolExecutor`/`ReadFileToolExecutor`/`WriteFileToolExecutor` декодирование аргументов, `DiagnosticsArtifactsWidget.swift#L29` ↔ `DiagnosticsLogsWidget.swift#L29`, `ModelAndMCPEditorModals.swift#L170` ↔ `#L379`, а также допустимый декларативный бойлерплейт в `DSTreeRowAndBanner.swift` и `WorkbenchSidebarTabs.swift`).
- **`Tests/` (`--minimum-tokens 100`):** **`2` группы клонов** (`InMemoryKeychainStore` в `EngineRuntimeTests` и `makeTempDir`/`posixMode` в `EngineSandboxTests`).

### 2.3. Карта размеров файлов (`App/` + `Sources/`: `337` файлов, `69 823` строк)
- **Файлы в зоне риска `430–490` строк (`11` файлов, потолок `<500` соблюдён):**
  - `490L`: [SandboxEgressProxyService.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/SandboxEgressProxyService.swift)
  - `480L`: [MCPSessionPool.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool.swift)
  - `468L`: [MicroVMImageStore.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMImageStore.swift)
  - `465L`: [AgentKernel+TurnExecution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnExecution.swift)
  - `450L`: [AgentReActLoopRunner.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner.swift)
  - `449L`: [LLMModelFailoverChainRunner.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMModelFailoverChainRunner.swift)
  - `444L`: [ModelAndMCPEditorModals.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureSettings/Editors/ModelAndMCPEditorModals.swift)
  - `437L`, `436L`, `435L`, `435L`: `AgentCognitiveGraphRunner.swift`, `AgentFileDiffDocument.swift`, `MicroVMInstanceController.swift`, `HardenedWebViewSessionController.swift`.
- **Микро-файлы `< 45` строк (`22` файла):** обоснованы — `App/` entry-файлы (`13–30L`), единичные Domain-ошибки/контракты (`15–43L`), `PointerHoverBridge.swift` (`13L`), `AppAccessibilityIDs+Terminal.swift` (`16L`). Мёртвых заглушек не обнаружено.

---

## 3. Ранжированный реестр замечаний (`P0` / `P1` / `P2`)

### `P0` — Критические дефекты

1. **`[P0]` Использование `fatalError` в библиотечном коде загрузчика харнесса**
   - **Где:** [BundledSystemHarnessDatasetLoader.swift#L137](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/BundledSystemHarnessDatasetLoader.swift#L137)
   - **Суть:** `loadDefaultSnapshot(from:)` завершает процесс через `fatalError(...)`, если ни один из `candidateURLs` не загрузился. Это единственное нарушение в `kit-dev-tools.py audit` (`[FORBIDDEN_DEBUG_CALL]`) и потенциальный краш хост-приложения/тестов при повреждении ресурсов.
   - **Рецепт:** Сделать `loadDefaultSnapshot(from:) throws(SystemHarnessDatasetLoaderError)` (пробрасывая ошибку последнего кандидата) и обрабатывать её на уровне `AppEnvironmentContainer` / `RuntimeServiceGraph` с переходом в безопасный fallback или отображением `DSBanner`.

---

### `P1` — Архитектурный долг и блокеры редизайна

2. **`[P1]` Сквозное дублирование форматирования XML-среза графа (`EngineContext` ↔ `EngineRuntime`)**
   - **Где:** [ContextGraphTokenEstimator.swift#L115-L246](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphTokenEstimator.swift#L115-L246) ↔ [QueryContextToolExecutor.swift#L232-L336](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/QueryContextToolExecutor.swift#L232-L336)
   - **Суть:** Методы `formatSliceXML` / `formatSliceResponse` и `collectDirectModuleNeighbors` скопированы построчно (~90 строк, `159 + 157 + 81` токенов по PMD CPD). `EngineRuntime` уже зависит от `EngineContext`.
   - **Рецепт:** Удалить дубликат из `QueryContextToolExecutor.swift` и вызывать `ContextGraphTokenEstimator.formatSliceXML(...)` напрямую.

3. **`[P1]` Дублирование логики `AgentCatalog` (`EngineSandbox` ↔ `SystemHarness`)**
   - **Где:** [AgentCatalogStore.swift#L77-L104](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/AgentCatalogStore.swift#L77-L104) ↔ [SystemHarnessDomainBridges.swift#L117-L144](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/SystemHarness/Compiler/SystemHarnessDomainBridges.swift#L117-L144)
   - **Суть:** Два идентичных `extension AgentCatalog` с методами `manifest(for:using:)` и `synchronizeSystemHarnessDefaults(using:)` в разных таргетах (`137` токенов по PMD CPD).
   - **Рецепт:** Оставить единую каноническую реализацию в `SystemHarnessDomainBridges.swift` (или вынести чистый алгоритм в `Domain` поверх протокола `SystemHarnessProviding`, чтобы `EngineSandbox` не дублировал логику).

4. **`[P1]` Локальные `enum Symbols` в `20` файлах `Feature*` вместо единого `AppSymbols` (блокер централизованного редизайна иконок)**
   - **Где:** `20` файлов в `FeatureChat`, `FeatureDiagnostics`, `FeatureOrchestration`, `FeatureProjects`, `FeatureSettings`, `FeatureSourceControl`, `FeatureTerminal` (например, [DiagnosticsArtifactsWidget.swift#L15-L19](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift#L15-L19), [DiagnosticsLogsWidget.swift#L15-L19](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift#L15-L19), [STUnifiedDiffTextViewBridge.swift#L25-L27](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/STUnifiedDiffTextViewBridge.swift#L25-L27)).
   - **Суть:** Нарушен инвариант [AppSymbols.swift#L3](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols.swift#L3) (`BOUNDARIES`): десятки SF Symbol строк (`"trash"`, `"folder"`, `"tray"`, `"chevron.up.chevron.down"` и т.д.) размазаны по приватным `enum Symbols` в фичах. При редизайне иконок придётся править 20 файлов вместо одного `AppSymbols`.
   - **Рецепт:** Перенести все уникальные имена иконок в `DesignSystem/Tokens/AppSymbols.swift` и заменить локальные `Symbols` на `AppSymbols.*`.

5. **`[P1]` Обход токенов `DesignSystem` в нескольких точках редизайна**
   - **Где:**
     - [WorkbenchModalHostModifier.swift#L73](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift#L73): `Color.black.opacity(DSOpacity.modalBackdrop)` вместо токена палитры.
     - [DiagnosticsArtifactsWidget.swift#L12,L38-L40](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Artifacts/DiagnosticsArtifactsWidget.swift#L12) ↔ [DiagnosticsLogsWidget.swift#L12,L38-L40](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Logs/DiagnosticsLogsWidget.swift#L12): дублирование `headerDividerThickness = 2` и `Rectangle().fill(theme.borderSubtle)` вместо `DSDivider`.
     - [ChatTimelineWidget.swift#L262](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureChat/Timeline/ChatTimelineWidget.swift#L262): числовой литерал `.padding(.vertical, 2)`.
     - [STUnifiedDiffTextViewBridge.swift#L15-L16](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureSourceControl/DiffViewer/STUnifiedDiffTextViewBridge.swift#L15-L16): захардкоженные `codeFontSize = 12` и `codeLineHeight = 20`.
   - **Рецепт:** Добавить `modalBackdrop` в `ThemePalette`, толщину `2pt` в `DSDivider` (или `DSStroke.emphasis`), заменить `2` на `DSSpacing.xxs`, а метрики `STTextView` привязать к `DSTypography`/`DesignSystemScaleTokens`.

6. **`[P1]` Повторяющийся бойлерплейт обработки сессий/ошибок в `BrowserToolExecutors`**
   - **Где:** [BrowserToolExecutors.swift#L226,L304](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors.swift#L226) и [BrowserToolExecutors+Actions.swift#L109,L177](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Tools/BrowserToolExecutors+Actions.swift#L109)
   - **Суть:** 4 инструмента браузера повторяют идентичный `do/catch` блок (`prepareSession` → проверка `pendingHandoff` → `appendHostFacts` → `catch humanHandoffRequired`).
   - **Рецепт:** Вынести единый helper `executeBrowserAction(...)` в `BrowserToolExecutionHelper`.

7. **`[P1]` Подавление ошибок установки прав доступа `0o600` через `try?` в хранилищах песочницы**
   - **Где:** [JSONLTelemetryStore.swift#L127,L156](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/JSONLTelemetryStore.swift#L127), [SessionArtifactStore.swift#L140,L146,L309](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/Persistence/SessionArtifactStore.swift#L140)
   - **Суть:** В отличие от `defer { try? handle.close() }`, игнорирование ошибок `ensureOwnerOnlyFilePermissions` / `ensureOwnerOnlyDirectory` скрывает деградацию безопасности файловых прав.
   - **Рецепт:** Пробрасывать ошибку или как минимум логировать диагностическое предупреждение при отказе `chmod`/`POSIX` прав.

---

### `P2` — Гигиена кода, производительности и комментариев

8. **`[P2]` Процессный шум (`spec/phase-*`, `Раздел`, `Слайс`, `Slice`) в `// CONTEXT:`-заголовках**
   - **Где:** `122` файла в `App/` + `Sources/` и `47` файлов в `Tests/` (итого `169` вхождений, например [AppBootstrapper.swift#L4](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/App/Composition/AppBootstrapper.swift#L4), [WorkbenchRootView.swift#L4](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchRootView.swift#L4)).
   - **Суть:** Временные номера фаз/слайсов и ссылки на `spec/phase-*` запрещены правилом вневременных комментариев (`redesign-handoff-recommendations.md` п. 3.4). (При этом 4 совпадения в `///` — ложные срабатывания на русское слово «шаг» в смысле `step`.)
   - **Рецепт:** Заменить `// CONTEXT: spec/phase-...` на нейтральное описание архитектурного контура (как уже сделано в `AppRootView.swift#L4`).

9. **`[P2]` Пустой ключ `""` в `Localizable.xcstrings`**
   - **Где:** [Localizable.xcstrings#L4](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/Resources/Localizable.xcstrings#L4) (`"": {}`).
   - **Суть:** Из `651` ключа `650` имеют 100% EN/RU паритет, но строка 4 содержит пустой ключ без локализаций.
   - **Рецепт:** Удалить пустой ключ `""` из `Localizable.xcstrings`.

10. **`[P2]` Сортировка `.sorted { ... }` в вычисляемых свойствах `View` и мелкие дубли `ToolExecutors`**
    - **Где:** [ProjectsFolderTreeView.swift#L59,L251](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureProjects/Projects/ProjectsFolderTreeView.swift#L59), [ConversationsListView.swift#L39](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureProjects/Conversations/ConversationsListView.swift#L39), [HarnessAndMCPWidget.swift#L31](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Harness/HarnessAndMCPWidget.swift#L31), [TelemetryDashboardWidget.swift#L29](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureOrchestration/Telemetry/TelemetryDashboardWidget.swift#L29).
    - **Суть:** Сортировка выполняется при каждом пересчёте `body`. Пока списки малы, это незаметно, но при росте каталога проектов/сессий её стоит перенести в `ProjectsStore`/`OrchestrationStore`. Также в `EditFileToolExecutor`/`ReadFileToolExecutor`/`WriteFileToolExecutor` повторяется шапка валидации пути (`98` токенов CPD).

11. **`[P2]` Поверхностность `FeaturesTests` (только render-smoke)**
    - **Где:** [WorkbenchAndFeatureWidgetsSmokeTests.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Tests/FeaturesTests/WorkbenchAndFeatureWidgetsSmokeTests.swift), [FeatureLocalizationAndAccessibilityTests.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Tests/FeaturesTests/FeatureLocalizationAndAccessibilityTests.swift).
    - **Суть:** Все `270` тестов в `74` сьютах (`10` тест-таргетов) проходят успешно (`0` пропусков), при этом `PresentationStateTests` (`73` теста) и `AppCompositionTests` (`7` интеграционных тестов) проверяют реальное поведение, а `FeaturesTests` (`22` теста) ограничивается монтированием в `NSHostingView` и проверкой выборки из 8 ключей локализации.

---

## 4. Пошаговый план зачистки (Remediation Plan перед редизайном и Фазой 5)

1. **Шаг 1 (`P0` — Безопасность рантайма и `0` issues в `kit-dev-tools.py audit`):**
   - Заменить `fatalError` в [BundledSystemHarnessDatasetLoader.swift#L137](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/SystemHarness/Loader/BundledSystemHarnessDatasetLoader.swift#L137) на типизированный `throws(SystemHarnessDatasetLoaderError)`.
2. **Шаг 2 (`P1` — Полная готовность `DesignSystem` к редизайну):**
   - Перенести все `20` локальных `enum Symbols` из `Feature*` в [AppSymbols.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols.swift).
   - Вынести `modalBackdrop` в `ThemePalette`, 2pt-разделитель в `DSDivider`, заменить `.padding(.vertical, 2)` в `ChatTimelineWidget` на `DSSpacing.xxs` и привязать шрифт/высоту строки в `STUnifiedDiffTextViewBridge` к `DesignSystemScaleTokens`.
3. **Шаг 3 (`P1` — Ликвидация крупных `DRY`-клонов `PMD CPD`):**
   - Удалить дубль `formatSliceXML`/`collectDirectModuleNeighbors` из `QueryContextToolExecutor.swift` (использовать `ContextGraphTokenEstimator`).
   - Убрать дубль `extension AgentCatalog` между `AgentCatalogStore.swift` и `SystemHarnessDomainBridges.swift`.
   - Вынести общую обёртку `executeBrowserAction` в `BrowserToolExecutionHelper` и не глотать ошибки `chmod`/`ensureOwnerOnly*` в `JSONLTelemetryStore`/`SessionArtifactStore`.
4. **Шаг 4 (`P2` — Полировка и гигиена перед Cutover):**
   - Удалить пустой ключ `""` из `Localizable.xcstrings`.
   - Зачистить `169` временных ссылок `spec/phase-*` / `Слайс` в `// CONTEXT:`-шапках автоматическим скриптом и перепроверить `kit-dev-tools.py audit` + `swift test`.

---

## 5. Отчёт о выполненном рефакторинге и верификации (До / После)

Все `11` замечаний (`1 P0` + `6 P1` + `4 P2`) полностью устранены по Волнам 1–3 с сохранением неприкосновенности легаси-директорий (`agentic-factory*`, `.context/`).

### Сводная таблица метрик «До / После»

| Метрика / Гейт | До рефакторинга | После рефакторинга | Статус |
| :--- | :---: | :---: | :---: |
| **`kit-dev-tools.py audit` (все 27 таргетов)** | `1` issue (`FORBIDDEN_DEBUG_CALL` в `SystemHarness`) | **`0 issues`** (`391` файл проверен) | ✅ PASS |
| **`PMD CPD` (`--minimum-tokens 100`, `App+Sources`)** | `6` групп клонов | **`1` группа** (только сигнатура `run(...)` в двух ранерах) | ✅ PASS |
| **`PMD CPD` (`--minimum-tokens 100`, `Tests`)** | `2` группы клонов | **`0` групп клонов** | ✅ PASS |
| **Сырые SF Symbols в `Feature*` / `AppComposition`** | `20` локальных `enum Symbols` | **`0`** (`100%` через `AppSymbols`, проверено `NSImage`) | ✅ PASS |
| **Потолок файлов `<500` строк (`App` + `Sources` + `Tests`)** | `0` файлов `>= 500` | **`0` файлов `>= 500`** | ✅ PASS |
| **`swift test --package-path Packages/AgenticFactoryKit`** | `270` тестов / `74` сьюта | **`275` тестов / `74` сьюта (`0` ошибок, `0` warnings)** | ✅ PASS |
| **`xcodebuild -scheme AgenticFactoryApp build`** | — | **`BUILD SUCCEEDED` (`0` ошибок)** | ✅ PASS |
| **Легаси-контуры (`agentic-factory*`, `.context/`)** | `0` изменений | **`0` изменений** | ✅ PASS |

### Итоговые оценки слоёв после зачистки
- **`CommonFoundation` & `Domain`:** **10 / 10** (единая точка истины `AgentCatalogConfiguration` / `AgentManifestDescriptor.defaultManifest`, `0` дублей).
- **`SystemHarness` & `PlatformServices`:** **10 / 10** (`fatalError` заменён на типизированный `throws(SystemHarnessDatasetLoaderError)` с тестом пустого бандла).
- **`EngineSandbox`, `EngineContext`, `EngineRuntime`:** **10 / 10** (удалён дубль `formatSliceXML`, унифицирован `BrowserToolExecutionHelper.executeBrowserOperation`, добавлен `resolveValidatedPathParameter`, убрано проглатывание `try?` при установке прав `0o600`).
- **`PresentationState`:** **10 / 10** (детерминированные проекции сортировки перенесены из `View` в `ProjectsStore` и `OrchestrationStore` с unit-тестами).
- **`DesignSystem`:** **10 / 10** (единый [AppSymbols+Features.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols+Features.swift) со 100% валидацией через `NSImage`, `ThemePalette.modalBackdrop`, `DSDivider(thickness:)`, удалён пустой ключ `""` из `Localizable.xcstrings`).
- **`Feature*` & `AppComposition` / `App/`:** **10 / 10** (`0` локальных `Symbols` и сырых SF Symbols, [DiagnosticsSidebarScaffold.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/FeatureDiagnostics/Shared/DiagnosticsSidebarScaffold.swift), упрощён `ModelAndMCPEditorModals.swift`, очищены `186` заголовков `// CONTEXT:` от процессного шума).
