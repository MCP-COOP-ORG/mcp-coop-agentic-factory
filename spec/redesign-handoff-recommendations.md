# Передача контекста и инженерный гайд для старта Фазы 4 (`Phase 4 Agent Handoff`)

> **Назначение документа:** Актуальная бортовая карта для нового агента (Tech Lead / Coordinator), который начинает **Фазу 4 (реализация `7` модулей `Feature*` и подключение в `AppComposition`)** в свежем чате с чистого контекста.
> **Базовые спецификации в репозитории:**
> - Главная архитектурная спецификация (`Blue-Green Migration`): [swift6-modular-architecture-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/swift6-modular-architecture-sdd.md)
> - Выполненные фазы 1–3: [phase-1-foundation-domain-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-1-foundation-domain-sdd.md), [phase-2-headless-engine-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-2-headless-engine-sdd.md), [phase-3a-state-and-adapters-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3a-state-and-adapters-sdd.md), [phase-3b-design-system-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3b-design-system-sdd.md)

---

## 1. Где мы находимся прямо сейчас (`Фазы 0, 1, 2, 3A и 3B на 100% завершены`)

Весь бэкенд, реактивные сторы, гексагональные адаптеры, каркас окна `WorkbenchShell`, модульный UI-конструктор `DesignSystem` и хост модалок в [Package.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Package.swift) (`Swift 6.2`, `macOS 26`) уже собраны, покрыты тестами и компилируются с **`0 errors, 0 warnings`**:

| Слой / Таргет в `AgenticFactoryKit` | Статус | Что внутри и как с этим работать в Фазе 4 |
| :--- | :---: | :--- |
| `CommonFoundation`, `Domain`, `SystemHarness` | ✅ Готово | Все доменные модели, перечисления, ошибки, контракты и датасеты промптов (`Bundle.module`). UI-модули читают модели напрямую из `Domain`. |
| `PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime` | ✅ Готово | Полный headless-движок (`AgentKernel`, субагенты, ReAct/Graph ранеры, SSE/Decisions LLM, Seatbelt/Micro-VM, Split-Horizon браузер, Git/Diff/Shadow dry-run, MCP SDK, `/` и `@`). **Внимание:** в Фазе 4 **НЕ нужно читать файлы `Engine*` и `PlatformServices`** — они уже полностью сшиты со сторами через адаптеры! |
| `PresentationState` | ✅ Готово | `8` независимых `@Observable`-сторов на `Struct Witnesses` (`*ActionPort`), богатые `.previewMock()` данные и контейнер `WorkbenchStateContainer` (`0` импортов `SwiftUI`/`AppKit`/`Engine*`). |
| `DesignSystem` | ✅ Готово | Трёхуровневые токены (`ThemePalette` 22 слота + `DSTone`, `LightTheme`, `WarmGraphiteTheme`, `SystemAppearanceObserver`, `DesignSystemScaleTokens`, `AppSymbols`), атомы `Primitives/` (`DSButton`, `DSIconButton`, `DSTextField`, `DSToggle`, `DSSegmentedControl`, `DSSurfaceCard`, `DSBadge`, `DSChip`, `DSDivider`, `DSEmptyState`), паттерны `Patterns/` (`TabbedCardContainer`, `DSInfoTile`, `DSTreeRow`, `DSBanner`, `DSPopoverContainer`, `DSPopoverOptionRow`, `DSModalFrame`), 4-слотовый каркас `Shell/` (`WorkbenchShell`, `WorkbenchHeaderBar`), `Localization/` (`Bundle.module`), `Accessibility/` и `Gallery/DesignSystemGalleryView`. |
| `AppComposition` + `App/` (`AgenticFactoryApp`) | ✅ Готово | Живые адаптеры `Engine* <-> PresentationState`, `RuntimeEventStreamBinder` и `WorkbenchModalHostModifier` (поверх `ModalRouter`). Схема `AgenticFactoryApp` собирает `MCP COOP.app` (окно `1200×760` в `AppRootView.swift`). |
| `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings` | ⏳ Цель Фазы 4 | Сейчас содержат только 4-строчные заглушки `Feature*Module.swift` — в Фазе 4 наполняются функциональными экранами и виджетами, после чего подключаются в `AppComposition`. |

> [!IMPORTANT]
> **Важная вводная по дизайну для Фазы 4:**
> Пользователь планирует позже самостоятельно провести глубокий визуальный редизайн внешнего вида компонентов. Поэтому главная архитектурная задача Фазы 4 — **собрать все `7` фич строго из готовых токенов (`ThemePalette`, `DSSpacing`, `DSRadius`, `DSStroke`, `DSTypography`, `AppSymbols`), атомов `Primitives/` и паттернов `Patterns/` из `DesignSystem`** (без системных `.bordered`/`.borderedProminent`, без хардкода hex-цветов и без размазывания стилей по фичам). Тогда последующая перекраска `DesignSystem` автоматически обновит весь интерфейс приложения!
> При этом текущий размер окна (`1200×760` в [AppRootView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/App/Entry/AppRootView.swift)) и внешний каркас `WorkbenchShell` + `TabbedCardContainer` уже утверждены пользователем — их геометрию менять не нужно.

---

## 2. Карта подключения `Feature*` к готовому каркасу и сторам

### 2.1. Четыре слота `WorkbenchShell` и вкладки `TabbedCardContainer`
В [WorkbenchSidebarTabs.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Shell/WorkbenchSidebarTabs.swift) уже заведены канонические перечисления вкладок всех 4 слотов главного окна:
1. **`leadingSidebar` (`WorkbenchLeadingSidebarTab`: `.projects`, `.conversations`)** → виджеты из **`FeatureProjects`** поверх `workbench.projects`.
2. **`centerMain` (`WorkbenchCenterMainTab`: `.chat`, `.pipeline`, `.harness`, `.context`, `.telemetry`)**:
   - `.chat` → лента диалога, шаги инструментов, чекпоинты `Undo`, карточки `/grill-me` и `/learn` из **`FeatureChat`** поверх `workbench.chatSession`;
   - `.pipeline`, `.harness`, `.context`, `.telemetry` → виджеты когнитивного графа `[THK]/[DEC]/[EXC]`, субагентов, правил/скиллов, 3-уровневого графа `.context/`, коннекторов `MCP` и телеметрии из **`FeatureOrchestration`** поверх `workbench.orchestration`.
3. **`centerBottom` (`WorkbenchCenterBottomTab`: `.prompt`, `.terminal`)**:
   - `.prompt` → композер ввода промпта с селектором ветки/`Worktree` (или компактной шапкой), палитрами `/` и `@`, чипами вложений и голосовой диктовкой из **`FeatureChat`** поверх `workbench.promptComposer`;
   - `.terminal` → интерактивный PTY-терминал из **`FeatureTerminal`** (`internal import SwiftTerm` изолирован строго здесь!).
4. **`trailingSidebar` (`WorkbenchTrailingSidebarTab`: `.logs`, `.changes`, `.artifacts`)**:
   - `.logs` и `.artifacts` → панели логов и карантинных артефактов из **`FeatureDiagnostics`** поверх `workbench.diagnostics`;
   - `.changes` → дерево изменений Git, непушнутые коммиты и селектор `Direct / Worktree` из **`FeatureSourceControl`** поверх `workbench.sourceControl`.

### 2.2. Модальные маршруты в `WorkbenchModalHostModifier` (`AppComposition`)
В [WorkbenchModalHostModifier.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift) уже работает реактивный перехват `ModalRouter`:
- Верхние баннеры (`router.activeBanner`) и FIFO-очередь диалогов эскалации безопасности (`router.pendingEscalation`) **уже полностью готовы**.
- В `sheetModal(_ destination: WorkbenchModalDestination)` сейчас стоят заглушки маршрутов — по мере готовности фич туда напрямую подключаются боевые экраны:
  - `.settings`, `.modelEditor`, `.mcpConnectorEditor` → из **`FeatureSettings`**;
  - `.diffViewer` и `.shadowDryRunReview` → мультифайловый Diff Viewer из **`FeatureSourceControl`** (`internal import STTextView` изолирован строго здесь!);
  - `.browserTakeover` → окно изолированного браузера `[SA-4]` из **`FeatureDiagnostics`**.

### 2.3. Узкая `public`-граница и финальная замена `BootstrapSmokeDiagnosticsView`
- Все внутренние модули (`Domain`, `DesignSystem`, `PresentationState`, `Feature*`) имеют строго видимость **`package`** (`0` `public`-объявлений внутри `Feature*`!).
- Когда все `7` модулей `Feature*` будут собраны, добавьте их в `dependencies` таргета `AppComposition` в [Package.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Package.swift), подключите их слоты в корневую `public View` внутри `AppComposition` (заменив временный [BootstrapSmokeDiagnosticsView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/BootstrapSmokeDiagnosticsView.swift)) и при уборке временного Smoke-экрана удалите временные ключи `smoke.*` / `ds.mode.*` / `ds.modal.placeholder.*`.
- Пользовательский бренд приложения — строго **`MCP COOP`** (`MCP COOP.app`, Bundle ID `org.mcp-coop-1.mcp-coop`; технические имена таргетов `AgenticFactoryApp` и `AgenticFactoryKit` не переименовываются).

> [!WARNING]
> **Временный флаг `MCP_COOP_DISABLE_KEYCHAIN=1` в Xcode (`⌘R`):**
> В схеме [AgenticFactoryApp.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp.xcscheme) включён `MCP_COOP_DISABLE_KEYCHAIN=1` (`InMemoryKeychainStore` в `RuntimeServiceGraph`), чтобы при ad-hoc пересборках macOS не просила пароль от связки ключей. Для живой проверки реальных API-ключей LLM/MCP снимите этот флаг в схеме (в Release-сборке `make run-new` всегда работает боевой `MacOSKeychainService`).

---

## 3. Железные правила разработки и оркестрации (опыт Фаз 1–3B)

1. **Защищённые контуры (`read-only` до Фазы 5):**
   - Категорически запрещено изменять файлы в `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и `.context/` до финального `Cutover` (Фаза 5). Старые файлы `agentic-factory/Features/*` можно точечно подсматривать только ради сверки мелких деталей UX-поведения, не копируя старую монолитную вёрстку слепо.
2. **Гигиена контекста и `Zero Double-Work` для Координатора:**
   - Перед запуском кодового исполнителя генерируйте срез API через `python3 scripts/kit-dev-tools.py slice-header --out-dir <scratch> ...` и проверяйте только оглавление `slice_toc.md`.
   - **Координатор НЕ перечитывает тела файлов**, написанных сабагентом, если `python3 scripts/kit-dev-tools.py audit <Targets>` и `swift test` прошли на `0 issues` / `0 warnings` — не дублируйте работу и не раздувайте контекст Координатора!
3. **Модели и нарезка работы под `Gemini 4 Hydrogen (Medium)` (`0` компактов):**
   - Если Координатор запущен на `Carbon`, а пользователь просит исполнителей на `Hydrogen Medium`: обычный `invoke_subagent` принимает только общие тиры (`inherit/flash/pro`), поэтому спавните последовательных воркеров через **`swarm(action: "add", model: "gemini-4-hydrogen-medium", workspace: "inherit")`** (строго по одному последовательному исполнителю на логический контур `8–12` файлов, ~`60–120` шагов, завершая воркера через `swarm(action: "kill")` после приёмки).
   - В начале каждого задания исполнитель **обязан** первым ходом прочитать [swift6-modular-architecture-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/swift6-modular-architecture-sdd.md), [AGENTS.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.agents/plugins/mcp-coop/rules/AGENTS.md) и профильные скиллы (`swift`, `swiftui`, `macos`), плюс спеку своей фазы и `slice_api_header.md`.
   - После каждого этапа замеряйте шаги через `python3 scripts/kit-dev-tools.py gauge <conv_id>` и выводите их в отчёте пользователю.
4. **Чистота комментариев и стандартов кода (`AGENTS.md`):**
   - Потолок файлов — `<500` строк (`SRP`, связные модули по `150–420` строк без Бог-файлов и без искусственного микро-дробления на файлы по 40 строк).
   - **Вневременные комментарии:** в шапках `// ABOUTME:` (включая `// CONTEXT:`) и `///` doc-комментариях внутри `.swift`-файлов **запрещено** писать номера фаз, слайсов, шагов или ссылки на временные `spec/phase-*` — комментарии должны отражать только архитектурную суть, роль файла и поток данных!
   - Не добавляйте временные заглушечные ключи в боевой `Localizable.xcstrings`; для постоянных ключей фич строго держите `100%` паритет `en` + кириллического `ru` (проверяется `StringCatalogParityTests`).
   - В Swift 6.2 (`uiSwiftSettings`: `.defaultIsolation(MainActor.self)` + `SE-0461`) явно аннотируйте `async`-замыкания в структурах как `@MainActor (...) async throws -> ...`, а `Shape.path(in:)` — как `nonisolated func`.
   - Любые инкрементальные сборки запускайте без `swift package clean`. Вопросы пользователя трактуйте как инженерное обсуждение (`Rule #2 Anti-Sycophancy`), а коммиты (чистый Conventional Commits на английском без слов `Phase / Slice / Milestone`) делайте только по прямой команде пользователя.
