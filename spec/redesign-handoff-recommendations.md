# Рекомендации и передача контекста для этапа Визуального Редизайна (`Agent Handoff`)

> **Назначение документа:** Инженерный бортовой журнал и карта подключения для нового агента (Tech Lead / UI Architect), который начинает этап **визуального редизайна MCP Coop: Agentic Factory** в свежем чате с чистого контекста.
> **Формат:** Это **инженерные рекомендации и карта готового фундамента**, а не жёсткая визуальная спека — все эстетические решения, палитра, раскладка окон и UX нового интерфейса проектируются свободно вместе с пользователем.
> **Базовые документы в репозитории:**
> - Общая модульная архитектура (`Blue-Green Migration`): [swift6-modular-architecture-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/swift6-modular-architecture-sdd.md)
> - Выполненные фазы ядра и моста состояния: [phase-1-foundation-domain-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-1-foundation-domain-sdd.md), [phase-2-headless-engine-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-2-headless-engine-sdd.md), [phase-3a-state-and-adapters-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3a-state-and-adapters-sdd.md)

---

## 1. Где мы находимся прямо сейчас (`100%` бэкенда, сторов и боевых адаптеров готовы)

Вся невизуальная часть модульного пакета [Package.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Package.swift) (`Swift 6.2`, `macOS 26`) уже собрана, сшита и проходит **`248/248` тестов за секунды с `0` предупреждений компилятора**:

| Слой / Таргет в `AgenticFactoryKit` | Статус | Что внутри и как с этим работать в редизайне |
| :--- | :---: | :--- |
| `CommonFoundation`, `Domain`, `SystemHarness` | ✅ Готово | Все доменные модели, перечисления, ошибки, контракты и датасеты промптов (`Bundle.module`). UI-модули читают модели напрямую из `Domain`. |
| `PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime` | ✅ Готово | Полный headless-движок (`AgentKernel`, субагенты, ReAct/Graph ранеры, SSE/Decisions LLM, Seatbelt/Micro-VM, Split-Horizon браузер, Git/Diff/Shadow dry-run, MCP SDK, `/` и `@`). **Внимание:** для вёрстки редизайна **НЕ нужно читать файлы `Engine*` и `PlatformServices`** — они уже полностью подключены к сторам через адаптеры! |
| `DesignSystem` *(невизуальное ядро)* | ✅ Готово | Полный словарь `Localizable.xcstrings` (`556` ключей `en`/`ru` через `Bundle.module`), `LanguageManager`, доменная нарезка `AppStrings+*`, базовый `AppAccessibilityIDs` и `AppShortcutsAndFocus`. Визуальные папки (`Tokens/`, `Primitives/`, `Patterns/`, `Shell/`, `AppKitBridges/`, `Gallery/`) пусты и ждут вашего редизайна! |
| `PresentationState` | ✅ Готово | `8` независимых `@Observable`-сторов на `Struct Witnesses` (`*ActionPort`), богатые `.previewMock`-данные и единый контейнер `WorkbenchStateContainer` (`0` импортов `SwiftUI`/`AppKit`/`Engine*`). |
| `AppComposition` + `App/` (`AgenticFactoryApp`) | ✅ Готово | Все боевые гексагональные адаптеры `Engine* <-> PresentationState` и `RuntimeEventStreamBinder` уже работают. Схема `AgenticFactoryApp` в Xcode собирается и рендерит технический `BootstrapSmokeDiagnosticsView`. |
| `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings` | ⏳ Заглушки | Содержат только 4-строчные плейсхолдеры `Feature*Module.swift` — именно здесь будут жить новые экраны и виджеты редизайна. |

> [!IMPORTANT]
> **Гигиена контекста для нового агента:**
> 1. **Не читайте код `Sources/Engine*`, `Sources/PlatformServices`, `Sources/SystemHarness`** при проектировании и вёрстке UI — используйте скрипт `python3 scripts/kit-dev-tools.py slice-header --out-dir <scratch> Domain PresentationState DesignSystem`, чтобы за 0 токенов получить компактный `.swiftinterface` всех моделей `Domain` и сторов `PresentationState`.
> 2. **Запрещено модифицировать** старый монолит (`agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/`) и папку `.context/` вплоть до финального `Cutover` (Фаза 5). Старый `agentic-factory/` служит только визуально-поведенческой шпаргалкой, если нужно подсмотреть какую-то деталь старого UX.

---

## 2. Plug-and-Play шпаргалка: как подключать новый UI к готовому ядру

### 2.1. Восемь готовых `@Observable`-сторов в `PresentationState`
Корневой контейнер [WorkbenchStateContainer.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/PresentationState/WorkbenchStateContainer.swift) агрегирует 8 сторов, каждый из которых имеет готовый `.previewMock()` для мгновенного запуска Xcode `#Preview` (`< 1 сек` без диска и сети):
1. **`modalRouter: ModalRouter`** — модальные листы (`settings`, `diffViewer`, `mcpConnectorEditor`, `modelEditor`, `browserTakeover`, `shadowDryRunReview`), FIFO-очередь диалогов эскалации безопасности (команды, хуки, MCP) и глобальные баннеры ошибок.
2. **`settings: SettingsStore`** — тема (`AppThemeMode`), язык (`AppLanguageCode`), режим мышления (`Loop`/`Graph`), `ContextGraph`, `Rate-Limit`, политика песочницы, внешняя IDE, каталог LLM-моделей и статус API-ключей в Keychain.
3. **`projects: ProjectsStore`** — список проектов, `Scratch`- и проектные сессии, пины, архивы, поиск, раскрытые папки и промоушен `Scratch -> Project`.
4. **`chatSession: ChatSessionStore`** — лента сообщений активной сессии, живой стриминг ответа/рассуждений/активного слота `[THK]/[DEC]/[EXC]`, отмена хода, откат по чекпоинтам `Undo`, ответы `/grill-me` и принятие правил `/learn`.
5. **`promptComposer: PromptComposerStore`** — **намеренно отделён от `ChatSessionStore`!** Хранит `draftText`, автодополнение палитр `/` и `@`, чипы `@mention`, файловые вложения и голосовую диктовку `SpeechAnalyzer`. Нажатия клавиш в инпуте никогда не инвалидируют тяжёлую ленту чата в `AttributeGraph`, а сам инпут в редизайне можно расположить где угодно (внизу, плавающей капсулой, сбоку или в `⌘K`).
6. **`orchestration: OrchestrationStore`** — когнитивные цепочки моделей `[THK]/[DEC]/[EXC]`, статусы и память резидентных субагентов, переключатели правил/скиллов/плагинов `Harness`, 3-уровневый `.context/` граф, коннекторы `MCP` и телеметрия токенов/KV-кэша.
7. **`sourceControl: SourceControlStore`** — дерево изменённых файлов Git, непушнутые коммиты, переключение изоляции `Direct Checkout / Git Worktree`, открытый документ диффа и спекулятивный `Shadow CoW dry-run`.
8. **`diagnostics: DiagnosticsStore`** — поток логов рантайма (с фильтрами актора и уровня), карантинные артефакты сессии (`0o600`) и сессия браузера субагента (`<browser_host_facts>` + интерактивный takeover).

### 2.2. Локализация и Accessibility ID под новые экраны
- Базовый словарь [Localizable.xcstrings](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/Resources/Localizable.xcstrings) уже подключён к `Bundle.module`, а доменные перечисления и ошибки уже локализованы в `Sources/DesignSystem/Localization/AppStrings+*.swift`.
- Старые экранные подписи кнопок монолита (`~2 400` строк бывшего Бог-файла) намеренно **не переносились**, чтобы не тащить мусор старого интерфейса. По мере создания новых виджетов добавляйте компактные файлы по `SRP` (`AppStrings+<Feature>.swift` и `AppAccessibilityIDs+<Feature>.swift` `<250` строк) и при добавлении новых ключей в `Localizable.xcstrings` сохраняйте `100%` паритет `en` + `ru` (это автоматически проверяет тест `StringCatalogParityTests`).

### 2.3. Как устроена узкая `public`-граница между пакетом и `App/`
- Все внутренние модули пакета (`Domain`, `DesignSystem`, `PresentationState`, `Feature*`) используют модификатор видимости **`package`** — не перекрашивайте их типы в `public`!
- Таргет `AgenticFactoryApp` (папка `App/` в `.xcodeproj`) находится снаружи `Package.swift` и видит только `public`-символы из таргета **`AppComposition`**.
- Когда новый каркас окна редизайна будет готов, добавьте зависимости `"FeatureProjects"`, `"FeatureChat"` и остальных `Feature*` в таргет `AppComposition` в [Package.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Package.swift) и замените временный [BootstrapSmokeDiagnosticsView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/BootstrapSmokeDiagnosticsView.swift) на боевую `public struct WorkbenchRootView: View` (использующую внутри `container.workbench` и `container.languageManager`). Сам [AppRootView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/App/Entry/AppRootView.swift) останется на ~25 строк!

### 2.4. Пользовательский бренд `MCP COOP` и параллельный запуск версий (`Xcode ⌘R` vs `Makefile`)
- **Пользовательский бренд новой версии:** для пользователя новое приложение называется строго **`MCP COOP`** (всеми заглавными, **без** `Agentic Factory` и без `Next` — бандл `MCP COOP.app`, заголовки окон/экранов/About тоже должны использовать бренд `MCP COOP`). При этом технические имена файлов, `.xcodeproj`, схемы `AgenticFactoryApp` и пакета `AgenticFactoryKit` в коде намеренно оставлены как есть и переименовывать их не нужно.
- **В Xcode по умолчанию (`⌘R` / `#Preview` / `⌘U`):** дефолтной схемой (`orderHint = 0`) настроена [AgenticFactoryApp.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp.xcscheme), собирающая `MCP COOP.app` (Bundle ID `org.mcp-coop-1.mcp-coop`, с перенесённой иконкой в `App/Resources/Assets.xcassets`, стартом на весь `visibleFrame` экрана и отраслевым минимумом окна `900×600 pt` в `AppRootView.swift`) в `Debug`-режиме.
- **Через терминал (`Makefile` / [install-release.sh](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/install-release.sh)):**
  - `make install` / `make run` — собирает старый контур (`MCP Coop Agentic Factory.app`) в `/Applications`.
  - `make install-new` / `make run-new` (`./scripts/install-release.sh --new --open`) — собирает Release-версию нового редизайна в `/Applications/MCP COOP.app` рядом со старой.

> [!WARNING]
> **Временный флаг отключения macOS Keychain при `⌘R` (`MCP_COOP_DISABLE_KEYCHAIN=1`):**
> На время вёрстки редизайна в схеме [AgenticFactoryApp.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp.xcscheme) (`Edit Scheme -> Run -> Arguments -> Environment Variables`) включена переменная **`MCP_COOP_DISABLE_KEYCHAIN=1`**, заставляющая [RuntimeServiceGraph.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph.swift) использовать `InMemoryKeychainStore` вместо системной связки ключей (чтобы при ad-hoc пересборках `CODE_SIGN_IDENTITY = "-"` macOS не спрашивала пароль Keychain на каждый релоад).
> **Не забудьте при переходе к проверке живых LLM/MCP-запросов в Xcode:** снять галочку `MCP_COOP_DISABLE_KEYCHAIN` в схеме (и при необходимости выставить постоянный `Apple Development` сертификат подписи вместо `"-"`, чтобы Keychain доверял пересборкам без пароля). В Release-сборке `make run-new` этот флаг не выставлен и работает боевой `MacOSKeychainService`.

---

## 3. Рекомендуемая дорожная карта оставшихся работ (`3` этапа)

### Этап 1 (Фаза 3B): Визуальная `DesignSystem` и интерактивный Storybook (`#Preview`)
1. **Проработка концепции редизайна с пользователем (`/grill-me`):** перед написанием кода выровнять визуальный характер (типографика, плотность интерфейса, темы Light/Dark, степень использования *Liquid Glass* на macOS 26 Tahoe — строго на навигационном/тулбарном слое без наложения стекла на скролл чата, компоновка оконных слотов).
2. **Токены и чистые примитивы (`Sources/DesignSystem/`):**
   - `Tokens/` — цветовые палитры тем, шрифтовая шкала, сетка отступов/радиусов, анимации и типизированные иконки.
   - `Primitives/` и `Patterns/` — 12–15 базовых атомов и молекул поверх `.buttonStyle(.plain)`, `.textFieldStyle(.plain)`, `.focusEffectDisabled()`, `.contentShape(.rect)`, принимающих простые POD-параметры без зависимости от бизнес-логики.
   - `AppKitBridges/` — точечные `NSViewRepresentable`-капсулы (`NSCursor`/ховер, сдвиг светофора окна `🔴🟡🟢` под кастомный хедер, при необходимости — богатый `NSTextView` для чипов `@mention` и перехвата `Enter` vs `Shift+Enter`).
   - `Shell/` — гибкий слотовый каркас окна (например, `WorkbenchShell`), позволяющий менять раскладку панелей без переписывания фич.
   - `Gallery/DesignSystemGalleryPreview.swift` — единая витрина всех компонентов в Light и Dark темах + тесты палитр/токенов в `DesignSystemTests`.

### Этап 2 (Фаза 4): Сборка `7` смысловых модулей `Feature*` и подключение в `App`
Каждый модуль собирается из кирпичиков `DesignSystem` поверх сторов `PresentationState` (удаляя заглушку `Feature*Module.swift` при наполнении модуля):
1. **`FeatureProjects`** — навигация по проектам, сессиям, пинам, архивам и поиску (`ProjectsStore`).
2. **`FeatureChat`** — лента диалога, аккордеоны шагов/инструментов агента, карточка `/grill-me`, чекпоинты `Undo` (`ChatSessionStore`) + промпт-композер с палитрами `/` и `@`, чипами вложений и голосом (`PromptComposerStore`).
3. **`FeatureOrchestration`** — виджеты когнитивного пайплайна `[THK]/[DEC]/[EXC]`, карточек субагентов, правил/скиллов `Harness`, графа `.context/`, `MCP`-коннекторов и телеметрии (`OrchestrationStore`).
4. **`FeatureSourceControl`** — дерево изменённых файлов Git, переключатель `Direct / Worktree`, ревью `Shadow dry-run` и быстрый TextKit 2 Diff Viewer (единственный таргет, импортирующий `internal import STTextView`).
5. **`FeatureTerminal`** — встроенный PTY-терминал (единственный таргет, импортирующий `internal import SwiftTerm`).
6. **`FeatureDiagnostics`** — панель логов, карантинных артефактов и окно браузера субагента с режимом интерактивного перехвата (`DiagnosticsStore`).
7. **`FeatureSettings`** — окно настроек профиля, каталога моделей/API-ключей и внешних IDE (`SettingsStore`).
8. **Сборка в `AppComposition` + `FeaturesTests`:** компоновка готовых фич в корневом окне `AgenticFactoryApp` — теперь старое и новое приложения можно запустить на Mac бок о бок и визуально сверить все сценарии!

### Этап 3 (Фаза 5): Атомарный `Cutover`, удаление монолита и обновление `.context/`
1. Переключить основную схему сборки в `agentic-factory.xcodeproj` и релизный скрипт [install-release.sh](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/install-release.sh) на новый модульный таргет `App/`.
2. Перенести/актуализировать сквозные `XCUITest`-сценарии в `UITests/` под новые `AppAccessibilityIDs`.
3. Одним чистым коммитом удалить старые директории `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и старый таргет из `.xcodeproj`.
4. Выполнить единую чистую пересборку архитектурного графа `.context/` под финальную структуру `App/` + `Packages/AgenticFactoryKit/`.

---

## 4. Боевые правила Swift 6.2 и оркестрации сабагентов (выжимка опыта Фаз 1–3A)

1. **Тонкость `SE-0461` (`NonisolatedNonsendingByDefault`) в UI-таргетах (`uiSwiftSettings`):**
   - Все UI-таргеты компилируются с `.defaultIsolation(MainActor.self)` (`SE-0466`), поэтому `struct`, `class`, `enum` и `View` изолированы на `@MainActor` по умолчанию (не захламляйте их лишними атрибутами `@MainActor`).
   - **НО!** Неаннотированные типы `async`-замыканий внутри структур/свойств вида `(Foo) async throws -> Bar` в Swift 6.2 выводятся как `nonisolated(nonsending)`, а не `@MainActor`. Всегда явно пишите **`@MainActor (Foo) async throws -> Bar`** для любых UI/стор async-колбэков — это экономит десятки шагов на ошибках `Sending`!
2. **Строгий `SE-0409` (`InternalImportsByDefault`):**
   - Пишите `package import <Module>` только если типы этого модуля светятся в `package`-сигнатурах данного файла (иначе обычный `import <Module>`, чтобы не ловить варнинг `UnusedImportAccess`).
   - Сторонние и системные фреймворки инкапсулируйте внутри модуля: `internal import AppKit`, `internal import SwiftTerm`, `internal import STTextView`. `public import SwiftUI` допустим только на единственной публичной корневой `View` в `AppComposition`.
3. **Стандарты качества кода (`AGENTS.md` + скиллы `swift`, `swiftui`, `macos`):**
   - Потолок файла — мягкий `~400–450` строк, жёсткий `< 500` строк (`SRP`, никаких Бог-файлов, никаких магических чисел/строк — выносите константы в `private enum Tokens` / `Layout`).
   - Обязательная 4-строчная русская шапка `// ABOUTME: ... / // ROLE: ... / // BOUNDARIES: ... / // CONTEXT: ...` в каждом `.swift`-файле пакета.
   - `0` обращений к `Bundle.main` в SPM-таргетах (только `Bundle.module`), `0` `print`/`fatalError`/`TODO`.
   - **Нулевая терпимость к варнингам:** каждый слайс сдаётся строго с `0 errors, 0 warnings`.
4. **Проверенный конвейер оркестрации сабагентов (`Hydrogen Medium`):**
   - **Координатор (Tech Lead) не делает двойную работу:** перед запуском сабагента Координатор генерирует `slice_api_header.md` через [kit-dev-tools.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/kit-dev-tools.py), проверяет только компактный `slice_toc.md` и сразу запускает сабагента, не вычитывая сигнатуры глазами в своё окно.
   - **Размер слайса под горячее окно (`0` компакшенов):** `8–10` файлов на одного свежего сабагента (`60–115` шагов до финиша вместе со сборкой и тестами), без искусственных лимитов на количество `write_file` за ход.
   - **Быстрые инкрементальные сборки:** используйте `swift build --package-path Packages/AgenticFactoryKit --target <Target>` и `swift test --filter <Suite>` без лишних холодных `swift package clean`.
   - **Обязательная телеметрия после каждого слайса:** проверяйте точное число шагов сабагента командой `python3 scripts/kit-dev-tools.py gauge <subagent_conversation_id>`, запускайте статический аудит `python3 scripts/kit-dev-tools.py audit <Target>` и присылайте пользователю структурный отчёт на русском языке с количеством шагов.
   - **Дисциплина Git и обсуждений:** вопросы пользователя всегда трактуйте как инженерную дискуссию (с объяснением компромиссов и `(Recommended)` вариантом), а чекпоинты и squash-коммиты (в семантическом формате без слов `Phase / Slice / Milestone`) делайте только по явному подтверждению пользователя.
