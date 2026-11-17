# SDD Спецификация: Модульная архитектура Swift 6, декомпозиция ядра и слотовый UI-каркас (`AgenticFactoryKit`)

> **Документ:** Architecture & Refactoring Specification (SDD)
> **Продукт и бренд:** **`MCP COOP`** (`MCP COOP.app`, Bundle ID `org.mcp-coop-1.mcp-coop`; технические имена схемы/пакета `AgenticFactoryApp` и `AgenticFactoryKit` неизменны)
> **Целевой стек:** macOS 26+, Xcode 27.1+, Swift 6.2–6.4 (`SwiftLanguageMode.v6`), Swift Package Manager (Single Multi-Target Package: `17` модулей + `10` тест-таргетов)
> **Статус:** `Active — Фазы 0–4, Principal-рефакторинг, двухфазный Bootstrap и миграция .context/ v3.0 завершены (276/276 тестов, 66 узлов графа, 0 audit/context issues); впереди UI-редизайн/стабилизация и финальная Фаза 5 (Cutover)`
> **Дата:** `2026-11-12` (обновлено `2026-11-17`)

---

## 1. Резюме и цели архитектуры (Executive Summary)

Текущая версия приложения доказала жизнеспособность продуктовой концепции, однако на уровне системы сборки Xcode 27 проект представляет собой **единый монолитный таргет компиляции**, в котором смешаны фоновый агентный движок (`AgentKernel`, `Seatbelt`, `Micro-VM`, `MCP`) и пользовательский интерфейс (`SwiftUI` / `AppKit`), а корневой экран `ContentView.swift` разросся до **764 строк** ручной маршрутизации замыканий.

Настоящая спецификация определяет целевую модульную архитектуру приложения и пошаговый план безопасного рефакторинга по стандартам **Swift 6.2–6.4** и **Xcode 27+**.

### Четыре главные цели рефакторинга
1. **Жёсткие границы слоёв на уровне компилятора:** вынос кода из монолитного таргета в единый локальный пакет `AgenticFactoryKit` (`Package.swift`) с использованием модификатора доступа `package`, запрещающего утечку UI-фреймворков в домен и рантайм.
2. **Честная конкурентность без «MainActor Creep»:** разделение настроек `Approachable Concurrency` по типу таргетов — строгий `nonisolated` по умолчанию для фонового движка (`Engine*`, `Domain`) и автоматический `.defaultIsolation(MainActor.self)` для UI-таргетов (`DesignSystem`, `Feature*`).
3. **Готовность к полному редизайну интерфейса (UI как конструктор LEGO):** ликвидация двусмысленной папки `Core/`, выделение изолированной дизайн-системы (`DesignSystem` с `#Preview`-витриной по формуле `90% SwiftUI / 10% AppKit`) и замена монолитного `ContentView` на слотовый геометрический каркас `WorkbenchShell`, в ячейки которого можно свободно вставлять и менять местами независимые функциональные виджеты.
4. **Кратный рост скорости сборки, превью и тестов:** параллельная компиляция `Engine*` и `Feature*`, изоляция тяжёлых SDK (`MCP`, `SwiftTerm`, `STTextView`) ровно в трёх конкретных модулях и запуск модульных `Swift Testing` тестов за миллисекунды без сборки и запуска host-приложения (`.app`).

---

## 2. Аудит текущего состояния (`As-Is`) и корневые проблемы

Перед проектированием новой структуры зафиксированы **5 реальных архитектурных узких мест** текущей кодовой базы:

| № | Узкое место (`As-Is`) | Где проявляется в проекте | Почему это мешает развитию и редизайну |
| :--- | :--- | :--- | :--- |
| **1** | **Ловушка шаблона Xcode 27 (`MainActor Creep` + `Swift 5.0`)** | `agentic-factory.xcodeproj/project.pbxproj` (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_VERSION = 5.0`, плюс рудименты `IPHONEOS_DEPLOYMENT_TARGET` и `XROS_DEPLOYMENT_TARGET`) | Поскольку весь проект собирается в одном UI-таргете, любая структура, парсер AST, кодек JSONL или сервис в `Domain/` и `Core/` без явного ключевого слова `nonisolated` неявно привязывается к главному потоку `@MainActor`. Строгий языковой режим Swift 6 не включён принудительно. |
| **2** | **Монолитный таргет сборки и медленный `TEST_HOST`** | Таргет `agentic-factory` + `agentic-factoryTests` (`BUNDLE_LOADER = $(TEST_HOST)`) | Компилятор не проверяет границы между `Domain`, `Core` и `Features`. Внешние зависимости (`SwiftTerm`, `STTextView`, `MCP`) видны во всём приложении. Запуск даже простейшего теста парсера требует полной сборки и старта `MCP Coop Agentic Factory.app`. |
| **3** | **Смешение несовместимых миров внутри папки `Core/`** | `agentic-factory/Core/*` (`Theme`, `Components`, `Localization` лежат рядом с `Sandbox`, `Persistence`, `Runtime`, `Speech`, `System`) | Размытое название `Core` привело к смешению UI-примитивов и системного бэкенда. Бэкенд `Core/Runtime` напрямую тянет UI-модуль `Core/Localization`, а в `Core/Components` базовые кнопки лежат вперемешку со сложными доменными таблицами (`AppModelCatalogTableView`). |
| **4** | **Корневой `ContentView.swift` на 764 строки («Callback Spaghetti»)** | `agentic-factory/ContentView.swift` (~20 строк вёрстки и ~700 строк ручной перевязки `coordinator.onX = { vm.applyX }`) | Императивные одиночные колбэки превратили корень окна в «телефонную станцию» с жёстким Prop Drilling. Любая попытка переставить панели местами или изменить структуру главного окна требует ручной перепайки десятков замыканий. |
| **5** | **Привязка модулей `Features/` к старым экранным местам** | `Features/Sidebar`, `Features/Inspector`, перегруженный контейнер `Features/Workspace` | `Sidebar` и `Inspector` описывают *позицию на экране*, а `Workspace` склеивает в себе сразу пайплайны агентов, чат, промпт и терминал. При полном редизайне (например, отказе от классического `Workspace` или переносе логов вниз) текущие границы фич рассыпаются. |

---

## 3. Ключевые архитектурные решения (`To-Be`)

### 3.1. Гибрид «Thin App + Единый локальный `Package.swift` (Multi-Target)»
Вместо дробления проекта на десятки отдельных `Package.swift` (что убивает индексацию Xcode и заставляет делать все типы `public`) используется индустриальный стандарт крупных Swift 6 приложений:
- **`.xcodeproj` хранит только тонкую оболочку `App/` и `UITests/`** на базе **Buildable Folders** (`PBXFileSystemSynchronizedRootGroup`, ноль merge-конфликтов при добавлении файлов).
- **Весь код домена, движка, дизайн-системы и фич живёт в одном локальном пакете `Packages/AgenticFactoryKit/Package.swift`**, разбитом на когезивные таргеты.
- Между таргетами внутри `AgenticFactoryKit` используется модификатор видимости **`package`** (Swift 5.9+): модули безопасно делятся контрактами и типами внутри пакета, не открывая внутренности как `public`.

### 3.2. Разделение названия `Core` на однозначные слои (отказ от свалки `Common`)
Мы полностью отказываемся от двусмысленного названия `Core/` и не создаём единый свалочный модуль `Common` (который неизбежно втянул бы `SwiftUI` в бэкенд). Вместо этого вводятся **5 чётких контуров**:
1. **Фундамент и Домен (`CommonFoundation` + `Domain`)** — общие утилиты, крипто/форматтеры, бизнес-сущности, ошибки и протоколы-контракты. Строго `nonisolated`, импортирует только `Foundation` (и системные `CryptoKit`/`Synchronization`).
2. **Ядро агента и платформы (`SystemHarness` + `PlatformServices` + `EngineSandbox` + `EngineContext` + `EngineRuntime`)** — весь headless-движок без единой строки `SwiftUI`. Строго `nonisolated` по умолчанию, многопоточность строится на акторах (`AgentKernel`), `Synchronization.Mutex` и явном `@concurrent`.
3. **Реактивный мост состояния (`PresentationState`)** — лёгкий `@MainActor` слой `@Observable`-сторов сессии, проектов, диффов и модального роутинга, зависящий **только от `Domain`**.
4. **Единая дизайн-система (`DesignSystem`)** — все визуальные токены, локализация UI, `AccessibilityIDs`, базовые атомы, составные паттерны, слотовый каркас окна `WorkbenchShell` и капсулы `AppKit`. Строго `@MainActor`, **не знает про `Engine*`**.
5. **Независимые функциональные виджеты (`Feature*`)** — автономные смысловые кубики интерфейса (`Projects`, `Orchestration`, `Chat`, `Terminal`, `SourceControl`, `Diagnostics`, `Settings`), собираемые из `DesignSystem` + `PresentationState` + `Domain`.

> [!IMPORTANT]
> **Почему слой `PresentationState` критически важен:** благодаря ему ни один UI-модуль `Feature*` **не импортирует `EngineRuntime` или `EngineSandbox` напрямую**. Движок (`Engine*`) и интерфейс (`DesignSystem` + `Feature*`) компилируются в Xcode 27 **полностью параллельно**, изменение кода в `AgentKernel` пересобирает 0 UI-фич, а `#Preview` любого виджета открывается за доли секунды на лёгких in-memory сторах без подъёма песочницы и MCP.

### 3.3. Направленный граф зависимостей модулей (DAG)

```mermaid
flowchart TD
    App["App (Thin macOS Entry: ~67 строк на весь таргет)"] --> AC["AppComposition (DI Graph, Live Ports, WorkbenchRootView, ModalHost)"]

    subgraph Features["4. Виджеты-фичи (@MainActor, SwiftUI + точечный AppKit)"]
        FProj["FeatureProjects"]
        FOrch["FeatureOrchestration"]
        FChat["FeatureChat"]
        FTerm["FeatureTerminal (+ SwiftTerm)"]
        FSC["FeatureSourceControl (+ STTextView)"]
        FDiag["FeatureDiagnostics"]
        FSet["FeatureSettings"]
    end

    subgraph SharedUI["3. Общий UI и Стейт (@MainActor)"]
        DS["DesignSystem (Tokens, Primitives, Patterns, WorkbenchShell, Localization)"]
        PS["PresentationState (8 @Observable Stores & ModalRouter)"]
    end

    subgraph Engine["2. Фоновое ядро / Headless Engine (nonisolated, 0% SwiftUI)"]
        ERun["EngineRuntime (+ MCP SDK)"]
        ECtx["EngineContext (AST & Graph Scanner)"]
        ESbx["EngineSandbox (Seatbelt, Micro-VM, Browser, Git, JSONL)"]
        Plat["PlatformServices (Speech, Finder/IDE, Keychain)"]
        SHar["SystemHarness (Bundled Prompts & Topologies)"]
    end

    subgraph Base["1. Фундамент (nonisolated, Pure Foundation)"]
        Dom["Domain (Entities, Value Objects, Typed Errors, Contracts)"]
        CFnd["CommonFoundation (Mutex, Crypto, Extensions, Formatters)"]
    end

    AC --> Features
    AC --> SharedUI
    AC --> Engine

    FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet --> DS
    FProj & FOrch & FChat & FTerm & FSC & FDiag & FSet --> PS
    DS --> Dom
    PS --> Dom

    ERun --> ECtx
    ERun --> ESbx
    ERun --> SHar
    ERun --> Plat
    ECtx --> Dom
    ESbx --> Dom
    Plat --> Dom
    SHar --> Dom
    Dom --> CFnd
```

---

## 4. Полная целевая структура папок приложения

Ниже приведена чистая файловая структура **исключительно самого Apple/Xcode-приложения** (внешние каталоги репозитория наподобие документации или конфигураций вне сборки намеренно вынесены за скобки):

```text
agentic-factory.xcodeproj                        # Проект Xcode 27+ (macOS-only, Swift 6.0, Buildable Folders)
│
├── App/                                         # [Target: AgenticFactoryApp] Ультра-тонкая оболочка (~67 строк кода, собирает MCP COOP.app)
│   ├── Entry/
│   │   ├── AgenticFactoryApp.swift              # @main, WindowGroup (1200×760), точка входа приложения
│   │   └── AppRootView.swift                    # Монтирование WorkbenchRootView из AppComposition (30 строк, 0 колбэков)
│   ├── Composition/
│   │   └── AppBootstrapper.swift                # Тонкий делегат инициализации AppEnvironmentContainer (13 строк)
│   └── Resources/
│       ├── Assets.xcassets                      # AppIcon и системный AccentColor
│       ├── Info.plist                           # Метаданные бандла MCP COOP (org.mcp-coop-1.mcp-coop)
│       └── agentic-factory.entitlements         # Hardened Runtime, Virtualization, Audio Input
│
├── Packages/
│   └── AgenticFactoryKit/                       # Единый локальный SPM-пакет приложения
│       ├── Package.swift                        # Манифест Swift 6.2+ (package access, изоляция таргетов и внешних SDK)
│       │
│       ├── Sources/
│       │   │
│       │   │  ══ 1. ФУНДАМЕНТ И ДОМЕН (Swift 6, nonisolated, только Foundation, 0% UI) ══
│       │   ├── CommonFoundation/                # [Target] Базовые утилиты без бизнес-специфики
│       │   │   ├── Concurrency/                 # Обёртки Synchronization.Mutex, лимитеры, async-хелперы
│       │   │   ├── Crypto/                      # Вычисление SHA-256 дайджестов и канонизация байтов
│       │   │   └── Formatting/                  # Чистые форматтеры дат, размеров байтов и токенов
│       │   │
│       │   ├── Domain/                          # [Target] Сердце бизнес-модели и контрактов
│       │   │   ├── Entities/                    # Сессии, проекты, агенты, субагенты, модели LLM, артефакты
│       │   │   ├── ValueObjects/                # Когнитивные узлы [THK]/[DEC]/[EXC], диффы, AST, телеметрия, права
│       │   │   ├── Errors/                      # Типизированные Sendable-ошибки (переводятся в текст только в UI!)
│       │   │   └── Contracts/                   # Протоколы и Sendable Struct Witnesses для связи слоёв
│       │   │
│       │   │  ══ 2. ЯДРО АГЕНТА И ОС-СЕРВИСЫ (Swift 6, nonisolated, 0% SwiftUI) ══
│       │   ├── SystemHarness/                   # [Target] Системный харнесс по умолчанию
│       │   │   ├── Resources/Dataset/           # Markdown-промпты и JSON-манифесты субагентов (Bundle.module)
│       │   │   ├── Loader/                      # Загрузчик встроенного датасета
│       │   │   └── Compiler/                    # Компилятор топологий и системных инструкций
│       │   │
│       │   ├── PlatformServices/                # [Target] Тонкие адаптеры к системным фреймворкам macOS
│       │   │   ├── Keychain/                    # MacOSKeychainService (хранение API-ключей и OAuth токенов)
│       │   │   ├── Speech/                      # On-device голосовая диктовка (SpeechAnalyzer)
│       │   │   └── WorkspaceSystem/             # Интеграция с Finder, Pasteboard, NSOpenPanel и внешними IDE
│       │   │
│       │   ├── EngineSandbox/                   # [Target] Граница безопасности, изоляция процессов и хранилища
│       │   │   ├── Boundary/                    # PathCanonicalizer, защита путей, Git/Worktree и APFS clonefile
│       │   │   ├── Seatbelt/                    # Генератор SBPL-профилей и потоковый раннер процессов
│       │   │   ├── MicroVM/                     # Пул Linux Micro-VM (Virtualization.framework + VirtioFS)
│       │   │   ├── BrowserSandbox/              # Изолированный контроллер WKWebView, Split-Horizon и карантин загрузок
│       │   │   ├── NetworkGuard/                # Локальный HTTP/CONNECT прокси и защита от SSRF (PrivateIPRangeGuard)
│       │   │   ├── ShellInspection/             # Быстрый лексер и анализатор рисков shell-команд
│       │   │   └── Persistence/                 # JSONL-сторы событий/телеметрии, блобы, конфиги проектов и моделей
│       │   │
│       │   ├── EngineContext/                   # [Target] Движок кодового и архитектурного контекста
│       │   │   ├── GraphScanner/                # Парсер YAML/Markdown графа, 4-контурный валидатор, оценка токенов
│       │   │   ├── SwiftAST/                    # Лексический сканер символов Swift с #L-якорями строк
│       │   │   ├── TechStack/                   # Детектор стека проекта + Resources/tech-stack-signatures.json
│       │   │   └── ObsidianBridge/              # Генерация конфигурации графа и deep-links для Obsidian
│       │   │
│       │   ├── EngineRuntime/                   # [Target] Исполнительное ядро агентов (единственный с MCP swift-sdk)
│       │   │   ├── Kernel/                      # Актор AgentKernel, реестр отмены ходов и оркестрация субагентов
│       │   │   ├── Execution/                   # ReAct Loop, когнитивный граф [THK]⇄[DEC]→[EXC], исполнители тулов
│       │   │   ├── LLM/                         # SSE-стриминг, Decisions API, кодеки OpenAI/Anthropic, Rate-Limit
│       │   │   ├── Caching/                     # 5-контурный KV-кэш, кэш чтения SHA-256 и маскирующая компакция
│       │   │   ├── MCP/                         # Пул сессий MCP, OAuth 2.1 + PKCE, Progressive Disclosure
│       │   │   └── Harness/                     # Сканер локальных/глобальных правил и скиллов, хуки, `/` и `@` движки
│       │   │
│       │   │  ══ 3. МОСТ СОСТОЯНИЯ И ЕДИНАЯ ДИЗАЙН-СИСТЕМА (Swift 6, @MainActor) ══
│       │   ├── PresentationState/               # [Target] 8 @Observable сторов для @Environment (зависит только от Domain)
│       │   │   ├── ProjectsStore.swift          # Проекты, чаты, пины, архивы, поиск и отсортированные проекции
│       │   │   ├── ChatSessionStore.swift       # Активный диалог, стриминг, чекпоинты Undo, карточки /grill-me и /learn
│       │   │   ├── PromptComposerStore.swift    # Изолированный ввод промпта (нажатия клавиш не перерисовывают ленту чата!)
│       │   │   ├── OrchestrationStore.swift     # Пайплайн, субагентов, моделей, харнесса, граф .context/ и телеметрия
│       │   │   ├── SourceControlStore.swift     # Изменённые файлы Git, ветка/Worktree, коммиты и Shadow Delta
│       │   │   ├── DiagnosticsStore.swift       # Поток логов, карантинные артефакты и сессия браузера субагента
│       │   │   ├── SettingsStore.swift          # Настройки профиля, каталог моделей и MCP-коннекторов
│       │   │   ├── ModalRouter.swift            # Единый роутер модальных окон, баннеров и FIFO-очереди эскалаций
│       │   │   └── WorkbenchStateContainer.swift # Агрегатор всех сторов и моков .previewMock()
│       │   │
│       │   ├── DesignSystem/                    # [Target] UI-конструктор (90% SwiftUI + 10% AppKit капсулы)
│       │   │   ├── Tokens/                      # ThemePalette (23 слота), Light/WarmGraphite, ScaleTokens, AppSymbols (+Features)
│       │   │   ├── Localization/                # Resources/Localizable.xcstrings (Bundle.module, 650 ключей), AppStrings+*, LanguageManager
│       │   │   ├── Accessibility/               # AppAccessibilityIDs+*, AppShortcuts и ключи FocusedValues
│       │   │   ├── Primitives/                  # Чистые атомы на .plain-стилях (DSButton, DSChip, DSTextField, DSDivider...)
│       │   │   ├── Patterns/                    # Молекулы (TabbedCardContainer, DSTreeRow, DSInfoTile, DSBanner, DSPopover, DSModalFrame)
│       │   │   ├── Shell/                       # Каркас раскладки окна: WorkbenchShell (4 слота), WorkbenchHeaderBar, WorkbenchSidebarTabs
│       │   │   ├── AppKitBridges/               # Капсулы NSViewRepresentable (курсор/ховер PointerHoverBridge)
│       │   │   └── Gallery/                     # DesignSystemGalleryView.swift (#Preview-витрина всех компонентов в 2 темах)
│       │   │
│       │   │  ══ 4. НЕЗАВИСИМЫЕ ВИДЖЕТЫ-ФИЧИ И СБОРКА ГРАФА (Swift 6, @MainActor) ══
│       │   ├── FeatureProjects/                 # [Target] Вкладки проектов и чатов (вставляются в любой слот)
│       │   ├── FeatureOrchestration/            # [Target] Автономные вкладки Pipeline, Harness, Context, Telemetry
│       │   ├── FeatureChat/                     # [Target] Лента диалога, тул-аккордеоны, композер промпта, палитры `/` и `@`
│       │   ├── FeatureTerminal/                 # [Target] Встроенный PTY-терминал (единственный таргет со SwiftTerm)
│       │   ├── FeatureSourceControl/            # [Target] Изменения Git, Worktree и Diff Viewer (единственный с STTextView)
│       │   ├── FeatureDiagnostics/              # [Target] Панели логов, артефактов и окно браузера субагента [SA-4]
│       │   ├── FeatureSettings/                 # [Target] Модалка настроек и редакторы моделей/MCP-коннекторов
│       │   └── AppComposition/                  # [Target] Единственная узкая public-граница: DI граф, Live*Ports, WorkbenchRootView, ModalHost
│       │
│       └── Tests/                               # 10 изолированных тест-таргетов (275 тестов Swift Testing, 0 TEST_HOST)
│           ├── CommonFoundationTests/
│           ├── DomainTests/
│           ├── PlatformServicesTests/
│           ├── EngineSandboxTests/
│           ├── EngineContextTests/
│           ├── EngineRuntimeTests/
│           ├── PresentationStateTests/
│           ├── DesignSystemTests/
│           ├── AppCompositionTests/
│           └── FeaturesTests/
│
└── UITests/                                     # [Target: XCUITest] Сквозные UI-тесты поверх собранного .app
```

### Таблица точного маппинга текущих папок (`As-Is -> To-Be`)

| Текущий путь в `agentic-factory/` | Новый таргет и путь в `AgenticFactoryKit` / `App` | Что меняется при переносе |
| :--- | :--- | :--- |
| `agentic_factoryApp.swift`, `ContentView.swift`, `Assets.xcassets`, `Info.plist` | `App/Entry/*`, `App/Composition/AppBootstrapper.swift`, `App/Resources/*` | Из `ContentView` убираются 700 строк колбэков в `AppBootstrapper`; сам `AppRootView` собирает слоты `WorkbenchShell`. |
| `Domain/*` | `Sources/Domain/*` (+ чистые утилиты в `CommonFoundation/*`) | Выставляется видимость `package`, убирается неявный `@MainActor`. |
| `SystemHarness/*` | `Sources/SystemHarness/*` | Файлы `Dataset/` загружаются через `Bundle.module` вместо `Bundle.main`. |
| `Core/Speech/*`, `Core/System/*`, `Core/Persistence/ModelStore/MacOSKeychainService.swift` | `Sources/PlatformServices/*` | Системные адаптеры macOS изолированы за протоколами `Domain`. |
| `Core/Sandbox/*`, остальной `Core/Persistence/*` | `Sources/EngineSandbox/*` | Чистый `nonisolated` таргет безопасности и хранения. |
| `Core/Runtime/ContextGraph/*` | `Sources/EngineContext/*` | Выделен в самостоятельный быстрый модуль анализа кода и графа. |
| Остальной `Core/Runtime/*` (`Kernel`, `LLM`, `MCP`, `Harness`, `Hooks`, `Tools`, `Cache`, `SlashCommands`, `AtMentions`, `Permissions`) | `Sources/EngineRuntime/*` | Строго `nonisolated`; `MCP` SDK виден только здесь; ошибки возвращаются кодами `Domain`, а не строками `AppStrings`. |
| `Core/Theme/*`, `Core/Localization/*` (`+ Localizable.xcstrings`), `Core/Accessibility/*`, `Core/Navigation/*`, базовые элементы `Core/Components/*` | `Sources/DesignSystem/*` | Единый UI-конструктор; специфичные доменные вьюхи (например, `AppModelCatalogTableView`) переезжают в свою фичу (`FeatureSettings`). |
| `Features/Sidebar/*` | `Sources/FeatureProjects/*` | Переименован по смыслу, отвязан от позиции сбоку экрана. |
| Верхняя часть `Features/Workspace/*` (колонки `Pipeline`, `Harness`, `Context`, `Telemetry`, поповеры моделей/MCP, карточки субагентов) | `Sources/FeatureOrchestration/*` | Отделена от чата — при редизайне можно легко превратить в компактный хедер, дровер или отдельный экран. |
| `Features/AgentOutput/*` + `Features/PromptComposer/*` + инлайн-баннеры из `Workspace/Components/*` | `Sources/FeatureChat/*` | Полноценный самодостаточный модуль диалога и ввода, 5 старых баннеров схлопываются в единый `DSBanner` из `DesignSystem`. |
| `Features/WorkspaceTerminal/*` | `Sources/FeatureTerminal/*` | Изолирует зависимость `SwiftTerm` в одном крошечном модуле. |
| `Features/AgentChanges/*` + `WorkspaceCheckoutSelectorView` | `Sources/FeatureSourceControl/*` | Изолирует зависимость `STTextView` (TextKit 2 Diff Viewer). |
| `Features/AgentLogs/*` + `Features/AgentArtifacts/*` + `Workspace/BrowserViewer/*` (без жёсткой обёртки `Features/Inspector/*`) | `Sources/FeatureDiagnostics/*` | Три независимых диагностических виджета, которые можно вставлять в правую панель, вниз к терминалу или в модалки. |
| `Features/Settings/*` (+ `AppModelCatalogTableView`) | `Sources/FeatureSettings/*` | Модалка настроек читает `SettingsStore` напрямую без прокидывания 25 пропсов. |

---

## 5. Эталонная конфигурация `Package.swift` (Swift 6.2–6.4)

Ниже приведён базовый шаблон `Packages/AgenticFactoryKit/Package.swift`, закрепляющий строгий режим Swift 6 и разную изоляцию акторов для движка и UI:

```swift
// swift-tools-version: 6.2
import PackageDescription

// 1. Общие строгие настройки для ВСЕХ таргетов пакета
let baseSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),           // Явный `any Protocol` везде
    .enableUpcomingFeature("InternalImportsByDefault"), // Запрет транзитивной утечки импортов наружу
    .enableUpcomingFeature("NonisolatedNonsendingByDefault") // Approachable Concurrency без лишних прыжков по потокам
]

// 2. Настройки для фоновых и доменных таргетов (строго nonisolated по умолчанию!)
let headlessSwiftSettings: [SwiftSetting] = baseSwiftSettings

// 3. Настройки для UI-таргетов (все View, стили и @Observable сторы по умолчанию на @MainActor)
let uiSwiftSettings: [SwiftSetting] = baseSwiftSettings + [
    .defaultIsolation(MainActor.self)
]

let package = Package(
    name: "AgenticFactoryKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)], // Или актуальный минимальный деплоймент-таргет проекта (macOS 15 / 26 / 27)
    products: [
        // В наружный таргет App экспортируется единая зонтичная библиотека сборки
        .library(
            name: "AgenticFactoryKit",
            targets: [
                "CommonFoundation", "Domain",
                "SystemHarness", "PlatformServices", "EngineSandbox", "EngineContext", "EngineRuntime",
                "PresentationState", "DesignSystem",
                "FeatureProjects", "FeatureOrchestration", "FeatureChat",
                "FeatureTerminal", "FeatureSourceControl", "FeatureDiagnostics", "FeatureSettings",
                "AppComposition"
            ]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.2.0"),
        .package(url: "https://github.com/krzyzanowskim/STTextView", from: "2.0.0"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk", from: "0.12.1")
    ],
    targets: [
        // ── 1. ФУНДАМЕНТ (nonisolated) ──
        .target(name: "CommonFoundation", swiftSettings: headlessSwiftSettings),
        .target(name: "Domain", dependencies: ["CommonFoundation"], swiftSettings: headlessSwiftSettings),

        // ── 2. ЯДРО / ENGINE (nonisolated) ──
        .target(
            name: "SystemHarness",
            dependencies: ["Domain"],
            resources: [.copy("Resources/Dataset")],
            swiftSettings: headlessSwiftSettings
        ),
        .target(name: "PlatformServices", dependencies: ["Domain"], swiftSettings: headlessSwiftSettings),
        .target(name: "EngineSandbox", dependencies: ["Domain", "CommonFoundation"], swiftSettings: headlessSwiftSettings),
        .target(
            name: "EngineContext",
            dependencies: ["Domain", "CommonFoundation"],
            resources: [.process("TechStack/Resources")],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "EngineRuntime",
            dependencies: [
                "Domain", "CommonFoundation", "SystemHarness", "PlatformServices", "EngineSandbox", "EngineContext",
                .product(name: "MCP", package: "swift-sdk") // MCP SDK изолирован строго здесь!
            ],
            swiftSettings: headlessSwiftSettings
        ),

        // ── 3. СОСТОЯНИЕ И ДИЗАЙН-СИСТЕМА (@MainActor) ──
        .target(name: "PresentationState", dependencies: ["Domain"], swiftSettings: uiSwiftSettings),
        .target(
            name: "DesignSystem",
            dependencies: ["Domain"],
            resources: [.process("Localization/Resources")], // Localizable.xcstrings
            swiftSettings: uiSwiftSettings
        ),

        // ── 4. НЕЗАВИСИМЫЕ ВИДЖЕТЫ-ФИЧИ (@MainActor) ──
        .target(name: "FeatureProjects", dependencies: ["Domain", "PresentationState", "DesignSystem"], swiftSettings: uiSwiftSettings),
        .target(name: "FeatureOrchestration", dependencies: ["Domain", "PresentationState", "DesignSystem"], swiftSettings: uiSwiftSettings),
        .target(name: "FeatureChat", dependencies: ["Domain", "PresentationState", "DesignSystem"], swiftSettings: uiSwiftSettings),
        .target(
            name: "FeatureTerminal",
            dependencies: [
                "Domain", "PresentationState", "DesignSystem",
                .product(name: "SwiftTerm", package: "SwiftTerm") // SwiftTerm изолирован строго здесь!
            ],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureSourceControl",
            dependencies: [
                "Domain", "PresentationState", "DesignSystem",
                .product(name: "STTextView", package: "STTextView") // STTextView изолирован строго здесь!
            ],
            swiftSettings: uiSwiftSettings
        ),
        .target(name: "FeatureDiagnostics", dependencies: ["Domain", "PresentationState", "DesignSystem"], swiftSettings: uiSwiftSettings),
        .target(name: "FeatureSettings", dependencies: ["Domain", "PresentationState", "DesignSystem"], swiftSettings: uiSwiftSettings),
        .target(
            name: "AppComposition",
            dependencies: [
                "Domain", "CommonFoundation", "SystemHarness", "PlatformServices",
                "EngineSandbox", "EngineContext", "EngineRuntime",
                "PresentationState", "DesignSystem",
                "FeatureProjects", "FeatureOrchestration", "FeatureChat",
                "FeatureTerminal", "FeatureSourceControl", "FeatureDiagnostics", "FeatureSettings"
            ],
            swiftSettings: uiSwiftSettings
        ),

        // ── 5. БЫСТРЫЕ МОДУЛЬНЫЕ ТЕСТЫ (10 тест-таргетов Swift Testing, без запуска .app) ──
        .testTarget(name: "CommonFoundationTests", dependencies: ["CommonFoundation"], swiftSettings: headlessSwiftSettings),
        .testTarget(name: "DomainTests", dependencies: ["Domain", "SystemHarness"], swiftSettings: headlessSwiftSettings),
        .testTarget(name: "PlatformServicesTests", dependencies: ["PlatformServices", "Domain"], swiftSettings: headlessSwiftSettings),
        .testTarget(name: "EngineSandboxTests", dependencies: ["EngineSandbox"], swiftSettings: headlessSwiftSettings),
        .testTarget(name: "EngineContextTests", dependencies: ["EngineContext"], swiftSettings: headlessSwiftSettings),
        .testTarget(name: "EngineRuntimeTests", dependencies: ["EngineRuntime", "Domain", "EngineSandbox", "EngineContext", "SystemHarness", "CommonFoundation"], swiftSettings: headlessSwiftSettings),
        .testTarget(name: "PresentationStateTests", dependencies: ["PresentationState", "Domain"], swiftSettings: uiSwiftSettings),
        .testTarget(name: "DesignSystemTests", dependencies: ["DesignSystem", "Domain"], swiftSettings: uiSwiftSettings),
        .testTarget(name: "AppCompositionTests", dependencies: ["AppComposition", "PresentationState", "DesignSystem", "Domain", "EngineRuntime", "EngineSandbox", "PlatformServices", "EngineContext", "SystemHarness"], swiftSettings: uiSwiftSettings),
        .testTarget(name: "FeaturesTests", dependencies: ["FeatureProjects", "FeatureOrchestration", "FeatureChat", "FeatureTerminal", "FeatureSourceControl", "FeatureDiagnostics", "FeatureSettings", "AppComposition", "Domain", "PresentationState", "DesignSystem"], swiftSettings: uiSwiftSettings)
    ],
    swiftLanguageModes: [.v6]
)
```

---

## 6. Архитектура UI-конструктора (`DesignSystem` + `WorkbenchShell`) под редизайн

### 6.1. Принципы построения `DesignSystem` (чтобы при редизайне не возникла «каша»)
1. **Сброс системной мишуры macOS один раз на уровне атомов:** все интерактивные примитивы (`DSButton`, `DSIconButton`, `DSInput`, `DSToggle`) внутри `DesignSystem/Primitives` строятся поверх `.buttonStyle(.plain)`, `.textFieldStyle(.plain)`, `.focusEffectDisabled()` и `.contentShape(.rect)`. Разработчику фичи больше никогда не нужно воевать с серыми бейзелами AppKit, «дырявыми» кликами по пустому месту строки или системным синим кольцом фокуса.
2. **Запрет бизнес-моделей внутри `Primitives` и `Patterns`:** компоненты дизайн-системы принимают простые POD-параметры (`title: String`, `subtitle: String?`, `icon: AppSymbol`, `tone: DSStatusTone`, `isSelected: Bool`). Благодаря этому одна и та же строка дерева `DSTreeRow` переиспользуется в проектах, контекстном графе и списке изменённых файлов Git, сохраняя 100% визуальную консистентность.
3. **Формула гибрида `90% SwiftUI / 10% AppKit`:**
   - **90% (SwiftUI):** вся вёрстка, темизация, карточки, табы, анимации, плавающие палитры `/` и `@` и эффекты *Liquid Glass* (строго на верхнем слое навигации/тулбаров, без наложения стекла на скроллящийся контент чата).
   - **10% (капсулы AppKit `NSViewRepresentable`):** `STTextView` в диффах, `SwiftTerm` в терминале, единый мост курсора/ховера `NSCursor`, опциональное ядро `NSTextView` внутри карточки промпта (для инлайн-чипов `@mention` и точного перехвата `Enter` vs `Shift+Enter`), а также мини-модификатор сдвига кружков окна `🔴🟡🟢` под высоту кастомной шапки.
4. **Витрина `DesignSystemGalleryPreview` (встроенный Storybook):** один файл в `DesignSystem/Gallery/`, рендерящий рядом все 12–15 базовых элементов в Light и Dark теме. При старте редизайна сначала на этом стенде за пару вечеров оттачивается новый визуальный язык, после чего он автоматически применяется ко всем экранам.

### 6.2. Слотовый каркас окна (`WorkbenchShell`) вместо 764 строк `ContentView.swift`
Вместо жёстко прибитых друг к другу панелей и десятков колбэков корневое окно строится как чистая геометрическая сетка слотов (`@ViewBuilder`), а все виджеты сами берут данные через `@Environment`:

```swift
// App/Entry/AppRootView.swift (~35 строк вместо бывших 764 строк!)
import SwiftUI
import AgenticFactoryKit

struct AppRootView: View {
    @Environment(WorkbenchLayoutStore.self) private var layout
    @Bindable var modalRouter: ModalRouter

    var body: some View {
        WorkbenchShell(
            configuration: layout.configuration,
            header: {
                // Кастомная шапка окна (выбор проекта, статус агентов, быстрые действия)
                WorkbenchHeaderBar()
            },
            leading: {
                // В левую ячейку можно вставить проекты, оркестрацию или скрыть её
                ProjectsCatalogWidget()
            },
            centerPrimary: {
                // Главная сцена — например, чистый диалог или табы (Чат / Пайплайн / Диффы)
                ChatWorkspaceWidget()
            },
            centerBottom: {
                // Нижний выдвижной док — легко переключается между Терминалом и Логами!
                BottomDockSwitcher( TerminalWidget(), DiagnosticsLogsWidget() )
            },
            trailing: {
                // Правая ячейка — диффы, оркестрация или полностью отключена (EmptyView)
                SourceControlChangesWidget()
            }
        )
        .modifier(AppModalHostModifier(router: $modalRouter))
    }
}
```

> [!TIP]
> **Что это даёт при редизайне:** если завтра вы решите полностью отказаться от трёхколоночного экрана и сделать, например, минималистичный одноколоночный режим фокуса с выезжающими палитрами — вы просто заменяете `WorkbenchShell` на `FocusModeShell` в `AppRootView.swift` за 10 минут, не переписывая ни единой строчки внутри `FeatureChat`, `FeatureProjects` или `EngineRuntime`.

---

## 7. Пошаговая стратегия миграции: Параллельная сборка и переключение точки входа (`Blue-Green Parallel Run`)

Поскольку рефакторинг архитектуры совмещается с грядущим полным редизайном интерфейса, вместо болезненного вырезания модулей «по живому» внутри старого монолита применяется стратегия **параллельной модульной сборки с атомарным переключением точки входа в финале (`Blue-Green Migration`)**.

> [!WARNING]
> **Четыре железных правила параллельной миграции:**
> 1. **Feature Freeze старого контура:** текущие папки `agentic-factory*` переводятся в режим эталонного рабочего референса («живой шпаргалки») — в них не пишется новый функционал, чтобы избежать двойной поддержки кода (*code drift*).
> 2. **Запрет кросс-импорта между старым таргетом и новым пакетом:** пакет `AgenticFactoryKit` **не линкуется** к старому таргету `agentic-factory`, чтобы компилятор Swift никогда не столкнулся с конфликтом дублирующихся имён типов (`Ambiguous type name`).
> 3. **Игнорирование `README.md` в `Package.swift`:** поскольку в каждой директории новой структуры лежат документационные `README.md`, в описании таргетов `Package.swift` указывается `exclude: ["README.md"]` (и вложенные `README.md`), чтобы SwiftPM не выдавал предупреждений о необработанных ресурсах.
> 4. **Заморозка старого `.context/` до Фазы 5:** на протяжении Фаз 1–4 директория `.context/` остаётся неприкосновенной `read-only` картой legacy-кода; контекст новых модулей фиксируется в пофазных SDD (`spec/phase-*-sdd.md`), авто-индексах сигнатур и `ABOUTME`-шапках файлов, а единая чистая пересборка `.context/` под новую архитектуру выполняется один раз на Фазе 5.

### ✅ Фаза 0. Инициализация автономного пакета `AgenticFactoryKit` и параллельного таргета `App` *(Выполнено — `cb783a1`)*
- **Что делаем:**
  1. Фиксируем текущую схему `agentic-factory` в неприкосновенном рабочем состоянии.
  2. Создаём манифест `Packages/AgenticFactoryKit/Package.swift` с настроенными профилями `headlessSwiftSettings` (`nonisolated`) и `uiSwiftSettings` (`@MainActor`).
  3. Добавляем в `.xcodeproj` параллельный чистый macOS-таргет нового приложения (смотрящий строго в папку `App/` через `Buildable Folders`, с `SWIFT_VERSION = 6.0` и без шаблонных рудиментов `iOS`/`visionOS`).
- **Критерий готовности фазы:** старая схема по-прежнему собирает текущее приложение, а новая схема `AgenticFactoryKit` проходит `swift build` с нуля предупреждений.

### ✅ Фаза 1. Копирование и очистка фундамента (`CommonFoundation`, `Domain`, `SystemHarness`) *(Выполнено, детальная спека: [phase-1-foundation-domain-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-1-foundation-domain-sdd.md))*
- **Что делаем:**
  1. Копируем и адаптируем под строгий Swift 6 (`nonisolated`, модификатор `package`, явные `package init`) базовые утилиты (SHA-256, форматтеры, `Mutex`-примитивы) в `CommonFoundation`, а доменные модели и контракты — в `Domain`.
  2. Сразу разрываем старую связку ошибок рантайма с `AppStrings`: ошибки в `Domain/Errors` хранят типизированные `Sendable`-коды и метаданные без зависимости от локализации UI.
  3. Копируем датасеты промптов и компиляторы топологий в `SystemHarness`, переводя чтение ресурсов с `Bundle.main` на **`Bundle.module`**.
  4. Переносим и адаптируем юнит-тесты в `Tests/CommonFoundationTests` и `Tests/DomainTests`.
- **Критерий готовности фазы:** `swift test` для фундамента и домена выполняется автономно за доли секунды без запуска `.app` (`0` импортов `SwiftUI`/`AppKit`).

### ✅ Фаза 2. Сборка чистого Headless-движка (`PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime`) *(Выполнено, детальная спека: [phase-2-headless-engine-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-2-headless-engine-sdd.md))*
- **Что делаем:**
  1. Копируем и причёсываем под `Domain`-контракты системные адаптеры (`MacOSKeychainService`, `SpeechAnalyzer`, `WorkspaceSystemService`) в `PlatformServices`.
  2. Переносим копию песочницы и локальных `JSONL`/карантин-сторов в `EngineSandbox` (оставляя точечный `@MainActor` только на `WKWebView`-контроллере в `BrowserSandbox/`).
  3. Выделяем сканер `.context/`, `SwiftASTSymbolScanner` и детектор стека (с `tech-stack-signatures.json` через `Bundle.module`) в независимый таргет `EngineContext`.
  4. Собираем в `EngineRuntime` ядро `AgentKernel`, ReAct/Graph ранеры, SSE/Decisions клиенты, 5-контурный кэш, харнесс и изолированный `MCP` SDK (`internal import MCP`).
  5. Подключаем модульные тесты ядра в `Tests/Engine*Tests`.
- **Критерий готовности фазы:** 100% агентного бэкенда компилируется и проходит тесты в `AgenticFactoryKit` полностью автономно в режиме Swift 6 (`nonisolated`), пока старое приложение продолжает работать рядом без единого изменения.

### ✅ Фаза 3A. Невизуальное ядро `DesignSystem`, реактивные сторы `PresentationState` и боевые адаптеры `AppComposition` *(Выполнено, детальная спека: [phase-3a-state-and-adapters-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3a-state-and-adapters-sdd.md))*
- **Что сделано до старта визуального редизайна (нулевой перерасход на старую вёрстку):**
  1. В `DesignSystem` перенесён словарь `Localizable.xcstrings` (`Bundle.module`, `556` ключей `en`/`ru`), реализован `LanguageManager`, модульная `SRP`-нарезка доменных `AppStrings+*`, базовый `AppAccessibilityIDs` и `AppShortcutsAndFocus`.
  2. В `PresentationState` собраны `8` независимых `@Observable`-сторов (`ModalRouter`, `SettingsStore`, `ProjectsStore`, `ChatSessionStore`, изолированный `PromptComposerStore`, `OrchestrationStore`, `SourceControlStore`, `DiagnosticsStore`) на `Struct Witnesses` (`*ActionPort`) с готовыми `.previewMock` и реестром `WorkbenchStateContainer`.
  3. В новом таргете `AppComposition` внутри `AgenticFactoryKit` сшиты боевые гексагональные адаптеры ко всем фасадам Фазы 2 и `AgentEventBus` (`0` перекрасок `package -> public` в ядре), а параллельная схема `AgenticFactoryApp` выводит живой диагностический `BootstrapSmokeDiagnosticsView` (`248/248` тестов пакета зелёные, `0 warnings`).

### ✅ Фаза 3B. Создание визуальной `DesignSystem`, `WorkbenchShell`, хоста `ModalRouter` и `#Preview` Storybook *(Выполнено — `86e19fb`, детальная спека: [phase-3b-design-system-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3b-design-system-sdd.md))*
- **Что сделано:**
  1. В `DesignSystem/Tokens/` заложена трёхуровневая система токенов без старого `any ThemePalette` и Бог-файла `ThemeDimensions`: 23-слотовая value-структура `ThemePalette` (включая `modalBackdrop`) + `DSTone` и мапперы `Domain`, пресеты `LightTheme` и `WarmGraphiteTheme`, `SystemAppearanceObserver`, единые шкалы `DesignSystemScaleTokens` (`DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSControlMetrics`, `DSTypography`, `DSAnimation`) и централизованный реестр иконок `AppSymbols` + `AppSymbols+Features` + `AppSystemDefaults`.
  2. Собраны чистые атомы `Primitives/` поверх `.buttonStyle(.plain)` и `.pointingHandCursor()` (`DSButtonPrimitives`, `DSInputAndSelectionPrimitives`, `DSSurfaceAndBadgePrimitives`), составные молекулы `Patterns/` (`TabbedCardContainer`, `DSInfoTile`, `DSTreeRowAndBanner`, `DSPopoverAndModal`) и четырёхслотовый каркас окна `Shell/` (`WorkbenchShell`, `WorkbenchHeaderBar`, `WorkbenchLayoutState`, `WorkbenchSidebarTabs`, `AppBackgroundPatternView`).
  3. Добавлена интерактивная витрина `Gallery/DesignSystemGalleryView.swift` (`#Preview` Light/Warm Graphite + живой режим Showcase) и реактивный модификатор `WorkbenchModalHostModifier` в `AppComposition` поверх `ModalRouter` (`activeBanner`, FIFO `pendingEscalation`, `activeSheet`), все модульные тесты пакета и сборка `MCP COOP.app` проходят с `0 warnings`.

### ✅ Фаза 4 + Principal Audit & Hardening. Сборка всех `7` модулей `Feature*`, `WorkbenchRootView` и чистовая полировка архитектуры *(Выполнено — `6c497d6` + рефакторинг аудита, спеки: [phase-4-features-and-workbench-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-4-features-and-workbench-sdd.md), [architecture-principal-audit-report.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/architecture-principal-audit-report.md))*
- **Что сделано:**
  1. Поверх готовых сторов `PresentationState`, боевых адаптеров `AppComposition` и кирпичиков `DesignSystem` собраны все `7` независимых смысловых модулей (`31` файл в `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal` с изолированным `SwiftTerm`, `FeatureSourceControl` с изолированным `STTextView`, `FeatureDiagnostics`, `FeatureSettings`), а также `16` доменных расширений `AppStrings+*` / `AppAccessibilityIDs+*` (`650` боевых ключей в `Localizable.xcstrings` со 100% EN/RU паритетом).
  2. Все слоты `WorkbenchShell` подключены в боевом [WorkbenchRootView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchRootView.swift), все `6` модальных маршрутов подключены в [WorkbenchModalHostModifier.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift), временный `BootstrapSmokeDiagnosticsView` и заглушечные ключи полностью удалены.
  3. Проведён сквозной Principal-аудит (`kit-dev-tools.py audit` + `Homebrew PMD CPD`) и полный рефакторинг всех `11` найденных замечаний (`P0`–`P2`): убран `fatalError` из `BundledSystemHarnessDatasetLoader`, ликвидированы кросс-модульные `DRY`-клоны в `Domain` / `EngineContext` / `EngineRuntime` / `EngineSandbox`, все `20` локальных `enum Symbols` из фич консолидированы в единый `AppSymbols` (со 100% проверкой существования иконок через `NSImage(systemSymbolName:)`), сортировки вынесены из `View` в `PresentationState`, очищены все `// CONTEXT:` заголовки.
- **Фактический статус готовности:** `STATIC AUDIT PASSED: 0 issues` (`27` таргетов, `391` файл), `0` файлов `>= 500` строк, **`275 / 275` unit-тестов зелёные** (`10` тест-таргетов), `xcodebuild -scheme AgenticFactoryApp` — **`BUILD SUCCEEDED`**. Старое (`make run`) и новое (`make run-new`) приложения запускаются параллельно.

### ⏳ Фаза 5. Атомарное переключение точки входа (`Cutover`) и удаление старого монолита *(Единственная оставшаяся фаза миграции)*
- **Когда запускать:**
  - **Рекомендуемый порядок:** сначала выполнить запланированный визуальный **UI-редизайн `DesignSystem` / экранов и вычистку живых продуктовых багов** в `MCP COOP.app` (пока старый `agentic-factory` ещё лежит рядом и при необходимости запускается через `make run` для быстрой сверки поведения), и сразу после этого провести финальный `Cutover`. *(Либо запустить Фазу 5 раньше, если запуск старого монолита для сверки больше не требуется.)*
- **Что делаем:**
  1. Снимаем отладочный флаг `MCP_COOP_DISABLE_KEYCHAIN=1` в схеме Xcode (или оставляем отдельный dev-профиль), переключаем основную схему проекта, `Makefile` (`make run` / `make install`) и релизный скрипт `./scripts/install-release.sh` на новый таргет `MCP COOP` из папки `App/`, а сквозные UI-тесты — на папку `UITests/`.
  2. Одним чистым коммитом удаляем устаревшие монолитные директории `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/`, архив `con-old/` и старые таргеты/схемы из `.xcodeproj`.
  3. *(Основная миграция `.context/` на `SCHEMA.md v3.0` уже выполнена: `66` узлов)* — убираем `agentic-factory*` из `index.md -> workspace.ignored_dirs` и запускаем `01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict` для привязки перенесённых `UITests/`.
- **Критерий готовности фазы:** чистая Release-сборка (`make install`), модульные `swift test` (`AgenticFactoryKit`) и сквозные `UITests` проходят на 100%, в репозитории остаётся только новая модульная архитектура с нулём мёртвого легаси-кода.

---

## 8. Технические подводные камни миграции и рецепты решения

Чтобы при выполнении фаз 1–5 не тратить время на отладку типовых особенностей SwiftPM и Swift 6, ниже зафиксированы готовые инженерные решения:

| Подводный камень | Почему возникает при переезде в `Package.swift` | Проверенное решение |
| :--- | :--- | :--- |
| **Потеря ресурсов (`Localizable.xcstrings`, промпты `SystemHarness`, JSON сигнатур)** | В монолитном приложении код искал файлы в `Bundle.main`, а внутри SPM-таргета ресурсы упаковываются в отдельный `.bundle` этого таргета. | В `SystemHarness`, `EngineContext` и `DesignSystem` всегда использовать сгенерированный компилятором **`Bundle.module`**. В `LanguageManager` при резолвинге `.lproj` для живой смены языка искать под-бандл внутри `Bundle.module`, а не `Bundle.main`. |
| **Синтезированные `init` у `struct` становятся `internal`** | В Swift даже у `package struct User` автоматический почленный `init` по умолчанию имеет уровень `internal` и не виден из соседнего таргета. | Для межмодульных структур в `Domain` и `PresentationState` всегда явно объявлять `package init(...)`. |
| **Утечка сторонних SDK через публичные сигнатуры (`InternalImportsByDefault`)** | Включение флага SE-0409 делает обычный `import MCP` или `import SwiftTerm` приватным для модуля (что отлично для инкапсуляции). | Использовать `internal import MCP` / `internal import SwiftTerm` / `internal import STTextView` внутри обёрток, а наружу в соседние модули выставлять только собственные типы/вьюхи (`package struct TerminalWidget: View`). |
| **`WKWebView` внутри `nonisolated` таргета `EngineSandbox`** | В `EngineSandbox` дефолтная изоляция — `nonisolated`, но класс `WKWebView` из WebKit строго требует главного потока. | Пометить конкретно `HardenedWebViewSessionController` и его делегаты явным атрибутом `@MainActor` на уровне объявления типа — остальной `EngineSandbox` останется фоновым. |
| **Проброс `@Environment` в модальные `.sheet` и `.popover` на macOS** | На macOS новое окно `.sheet` или `NSPanel` иногда создаёт отдельную ветку окружения и может потерять кастомную тему или локаль, если модификатор навешен ниже корня. | Централизовать показ всех модальных окон в единственном `WorkbenchModalHostModifier` на корневом уровне и прокидывать единое окружение темы и локали внутрь контейнера модалки. |
| **Стартовый фриз окна (Beachball) из-за `SE-0461 NonisolatedNonsendingByDefault` в `AppComposition`** | В Swift 6.2 при вызове из `@MainActor`-замыканий `Live*Ports` любые синхронные и `nonisolated async` функции обычных структур/классов (`scanHarness`, `scanContextGraph` AST, `buildAtMentionCatalog`, `changesScanner` Git, `Keychain`) выполняются прямо на главном потоке UI, если явно не помечены `@concurrent`. | 1) Выносить тяжёлый I/O, Git, Keychain и AST-сканеры в `@concurrent` хелперы (`LivePorts+BackgroundExecution.swift`); 2) Использовать **двухфазный старт**: `Frame 0` pre-seed темы/языка из `UserDefaults`, параллельный подъём каталога проектов и настроек, и фоновая гидратация прошлой сессии (`bootstrap(awaitSessionHydration: false)`) с переиспользованием уже отсканированных `harnessCatalog`/`contextGraph` в `PromptComposer`. |

---

## 9. Критерии приёмки архитектуры (`Acceptance Criteria`)

Рефакторинг считается полностью завершённым и успешным при выполнении всех `8` проверяемых инвариантов:

- **`AC-1` (Чистота слоёв и запрет UI в ядре):** таргеты `CommonFoundation`, `Domain`, `SystemHarness`, `EngineSandbox`, `EngineContext` и `EngineRuntime` не содержат ни одной директивы `import SwiftUI` и компилируются в языковом режиме **Swift 6 (`.v6`)** с дефолтной изоляцией `nonisolated` и `0` предупреждений конкурентности.
- **`AC-2` (Ликвидация папки `Core/`):** размытая директория `Core/` полностью удалена; 100% её кода распределено между `Engine*`, `PlatformServices` и `DesignSystem`.
- **`AC-3` (Параллельная независимость `Engine*` и `Feature*`):** ни один таргет `Feature*` не зависит напрямую от `EngineRuntime`, `EngineSandbox` или `EngineContext`; взаимодействие идёт исключительно через `Domain` и `PresentationState`.
- **`AC-4` (Изоляция сторонних пакетов):** пакет `MCP` слинкован только с `EngineRuntime`, `SwiftTerm` — только с `FeatureTerminal`, `STTextView` — только с `FeatureSourceControl`.
- **`AC-5` (Тонкий корень и слотовый конструктор):** файл `AppRootView.swift` (бывший `ContentView.swift`) содержит **не более 60 строк кода**, не содержит замыканий ручной перевязки сервисов и строит интерфейс через заменяемые `@ViewBuilder`-слоты `WorkbenchShell`.
- **`AC-6` (Готовность `DesignSystem` к редизайну):** все 12–15 базовых примитивов и паттернов собраны в `DesignSystem`, не зависят от бизнес-логики рантайма и отображаются на едином интерактивном стенде `DesignSystemGalleryPreview` в светлой и тёмной темах.
- **`AC-7` (Мгновенные модульные тесты без `TEST_HOST`):** все юнит-тесты в `Packages/AgenticFactoryKit/Tests/` успешно выполняются через `swift test` и Xcode без запуска бандла `MCP Coop Agentic Factory.app`.
- **`AC-8` (Отсутствие продуктовых регрессий):** сборка Release-версии через `./scripts/install-release.sh` и все сквозные `XCUITest`-сценарии в `UITests/` проходят на 100%.
