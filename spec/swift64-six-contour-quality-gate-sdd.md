# Спецификация перехода на Swift 6.4, 6-контурного гейта верификации (`10 / 10`) и сквозного рефакторинга `MCP COOP`

> **Статус документа:** Действующий эталон качества и инженерных стандартов репозитория (`Authoritative Quality & Refactoring SDD`)
> **Область действия:** `App/` (`AgenticFactoryApp`), `Packages/AgenticFactoryKit/Sources/` (`17` модульных таргетов), `Packages/AgenticFactoryKit/Tests/` (`10` таргетов `Swift Testing`), `scripts/`, `.xcodeproj`, `.context/`
> **Целевая платформа и тулчейн:** `Swift 6.4+` (`swift-tools-version: 6.4`), `macOS 26.0+` (`arm64`), `.strictMemorySafety()` (`SE-0458`), `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`
> **Связанные документы:**
> - Главная модульная спецификация: [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md)
> - Операционные правила агентов: [AGENTS.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/AGENTS.md)
> - Архитектурный граф и схема `v3.0`: [index.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/index.md), [SCHEMA.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/SCHEMA.md)
> - Бортовая карта передачи и Фазы 5 (`Cutover`): [redesign-handoff-recommendations.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/redesign-handoff-recommendations.md)

---

## 1. Инженерная мотивация: что и зачем мы меняли

После завершения модульной декомпозиции `AgenticFactoryKit` (Фазы 0–4, `17` исходных и `10` тестовых таргетов) базовый скрипт проверки контролировал только верхнеуровневые инварианты: потолок `< 500` строк на файл, шапки `ABOUTME` и базовые границы импортов. При параллельной работе нескольких ИИ-агентов и интенсивном UI-редизайне вскрылись пять системных слепых зон, которые не перехватывались старым контуром:

1. **Отсутствие контроля безопасности памяти на границе C / POSIX / Security (`SE-0458`):**
   низкоуровневые вызовы `Darwin` (`socketpair`, `inet_pton`, `inet_ntop`, `lstat`, `chmod`, `kill`, `read`, `write`), буферы `Compression` / `CryptoKit` и неаннотированные Objective-C свойства `AppKit` (`NSView.window`, `superview`) не имели явной маркировки `unsafe` и строгой локализации небезопасных участков.
2. **Накопление мёртвого кода и завышенной межмодульной видимости (`SE-0409`):**
   типы, свойства, перечисления и вспомогательные методы объявлялись `package` «на вырост», хотя использовались только внутри одного SPM-таргета либо переставали вызываться после редизайна вкладок (`Harness Control Deck`, `Orchestration`, `Diagnostics`).
3. **Размывание читаемости, тестируемости и безопасности внутри методов:**
   в рантайме, песочнице и тестах встречались функции длиннее `80–130` строк с высокой цикломатической сложностью, локальные числовые литералы («магические числа» вне дизайн-токенов и `*Tokens`), принудительные распаковки (`!`, `try!`, `as!`) в тестах и устаревшие модификаторы SwiftUI (`.foregroundColor`, `.cornerRadius`).
4. **Смешение старого монолита и нового модульного пакета в `.xcodeproj`:**
   в проектном файле оставались старые таргеты `agentic-factory*`, настройки iOS/visionOS/Swift 5.0 и неоднозначные схемы сборки, мешавшие быстрому циклу `Cmd+B` / `Cmd+U` и точному построению `IndexStore` для анализа мёртвого кода.
5. **Отсутствие единого детерминированного автоформатирования:**
   разные агенты оформляли отступы, перенос длинных сигнатур, группировку импортов и модификаторы расширений по-разному, порождая лишний шум в Git-диффах.

### Целевое состояние (`10 / 10 Quality Baseline`)
Поднять базовый стандарт репозитория до **Swift 6.4 + macOS 26.0 + `.strictMemorySafety()`**, вынести легаси-монолит за пределы активного репозитория (`../agentic-factory-archive/`), внедрить **6-контурный автоматический гейт верификации (`make verify`)** с нулевой терпимостью (`--strict`, `0` ошибок, `0` предупреждений, `0` обходов линтеров) и привести все `673` Swift-файла к 100% соответствию этим правилам.

---

## 2. Неприкосновенные границы репозитория (`Frozen Archive Boundaries`)

Легаси-монолит перенесён во внешний строго read-only архив `../agentic-factory-archive/`, а внутри активного репозитория действуют следующие границы:

| Директория | Статус | Правило для ИИ-агентов и инструментов |
| :--- | :---: | :--- |
| `App/` | **Активный прод** | Тонкая оболочка входа `@main` (`MCP COOP.app`, `AppRootView <= 60` строк, импорты строго `AppComposition` + Apple-фреймворки) |
| `Packages/AgenticFactoryKit/Sources/` | **Активный прод** | `17` модульных таргетов Swift 6.4 (`544` исходных `.swift` файла, `0` `// periphery:ignore`) |
| `Packages/AgenticFactoryKit/Tests/` | **Активные тесты** | `10` таргетов `Swift Testing` (`126` тестовых `.swift` файлов, `0%` `XCTest`) |
| `UITests/` | **Фундамент E2E** | Точка расширения под будущие живые `XCUITest` поверх `AppAccessibilityIDs` |
| `.context/` | **Живой граф `v3.0`** | `86` узлов архитектурных знаний (`03-context-check.py --strict`: `errors=0 \| warnings=0`) |
| `../agentic-factory-archive/` | **Read-Only Архив** | Внешний архив (`agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/`, `con-old/`) — **СТРОГО ЗАПРЕЩЕНО** редактировать или импортировать |

Защита архивных директорий обеспечивается автоматически на пяти уровнях:
1. В [kit_audit_engine.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/kit_audit_engine.py) через `PROTECTED_PREFIXES` — любое изменение в `git status` внутри архивных папок немедленно валит Контур 1 с ошибкой `PROTECTED_LEGACY_MODIFIED`.
2. В [.swiftformat](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.swiftformat) через `--exclude agentic-factory,agentic-factoryTests,agentic-factoryUITests,con-old,...`.
3. В [.swiftlint.yml](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.swiftlint.yml) через секцию `excluded:`.
4. В [.periphery.yml](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.periphery.yml) через `index_exclude:` и `report_exclude:`.
5. В [index.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.context/index.md) через `workspace.ignored_dirs`.

> **Правило бережного отношения к файлам:** ИИ-агентам запрещено произвольно удалять существующие `.swift` файлы ради обхода предупреждений линтеров или `Periphery`. При декомпозиции код переносится в когезивные `+Feature.swift` расширения, а удаление файла допустимо только по явному согласованию с техлидом и обязательной синхронизацией `.context/`.

---

## 3. Архитектура сборок и трёх режимов (`Debug` → `Verify` → `Release / Ship`)

Чтобы тяжёлые проверки никогда не замедляли ежедневную разработку в Xcode (`Cmd+B` / `Cmd+R`), сборочный конвейер разделён на три независимых режима:

```mermaid
flowchart LR
    subgraph Dev["1. Контур Debug (Мгновенная разработка)"]
        D1["Схема: AgenticFactoryApp (Debug)"]
        D2["arm64 only, -Onone, 0 мс Run Script"]
        D3["MCP_COOP_DISABLE_KEYCHAIN=1"]
        D4["Cmd+U: 10 таргетов Swift Testing"]
        D1 --> D2 --> D3 --> D4
    end

    subgraph Ver["2. Контур Verify (Финальный гейт 10/10)"]
        V1["Контур 1: kit_audit_engine + PMD CPD + .context/"]
        V2["Контур 2: SwiftFormat --lint (Swift 6.4)"]
        V3["Контур 3: SwiftLint --strict (AST + Сложность)"]
        V4["Контур 4: Swift Testing (10 таргетов параллельно)"]
        V5["Контур 5: Xcode Build + 0 Warnings (SE-0458)"]
        V6["Контур 6: Periphery --strict + SwiftLint Analyze"]
        V1 --> V2 --> V3 --> V4 --> V5 --> V6
    end

    subgraph Rel["3. Контур Release / Ship (Боевая поставка)"]
        R1["Схема: AgenticFactoryApp-Release / make ship"]
        R2["100% PASS всех 6 контуров Verify"]
        R3["Whole-Module (-O) + Dead Code Stripping + Real Keychain"]
        R4["Установка в /Applications/MCP COOP.app"]
        R1 --> R2 --> R3 --> R4
    end

    Dev --> Ver --> Rel
```

### 3.1. Манифест пакета [Package.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Package.swift)
Все `17` исходных и `10` тестовых таргетов собираются с единым базовым набором строгих флагов компилятора Swift 6.4:

```swift
// swift-tools-version: 6.4
let baseSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .strictMemorySafety(),
    .treatAllWarnings(as: .error, .when(configuration: .release))
]
```

| Флаг / Настройка | Стандарт Swift | Что гарантирует на уровне компилятора |
| :--- | :---: | :--- |
| `.macOS(.v26)` | Платформа | Доступ к нативным API macOS 26 (`Virtualization`, `Synchronization`, `SwiftUI` Liquid Glass) без `#available`-заглушек |
| `ExistentialAny` | `SE-0335` | Любой протокол в роли типа обязан писаться как `any Protocol` (заметно отличая динамическую диспетчеризацию от `some Protocol`) |
| `InternalImportsByDefault` | `SE-0409` | Обычный `import Module` не протекает наружу; `package import` разрешён строго там, где тип экспортируется в `package`-сигнатуре |
| `NonisolatedNonsendingByDefault` | `SE-0461` | `nonisolated async` функции наследуют актор вызывающего кода предсказуемо, а выгрузка с `@MainActor` делается явно через `@concurrent` |
| `.strictMemorySafety()` | `SE-0458` | Любая работа с сырыми буферами, C-указателями и неаннотированными ObjC API требует явного `unsafe` без лишнего расширения области |
| `headlessSwiftSettings` vs `uiSwiftSettings` | Изоляция слоёв | `7` доменных и рантайм-таргетов по умолчанию `nonisolated`; `10` UI/State/Composition таргетов по умолчанию изолированы на `@MainActor` |

### 3.2. Конфигурация [project.pbxproj](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/project.pbxproj) и 3 общие схемы Xcode
Проектный файл очищен до единственного нативного таргета `AgenticFactoryApp`:
- `MACOSX_DEPLOYMENT_TARGET = 26.0`, архитектура `arm64`.
- `OTHER_SWIFT_FLAGS` включает `-strict-memory-safety`.
- `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES` активирован в конфигурациях `Verify` и `Release`.
- **`ENABLE_USER_SCRIPT_SANDBOXING = NO`** на таргете `AgenticFactoryApp` — критическая настройка, позволяющая фазе сборки [xcode-quality-gate.sh](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/xcode-quality-gate.sh) сканировать исходники `Packages/AgenticFactoryKit/Sources` и запускать `SwiftFormat` / `SwiftLint` в режимах `Verify` и `Release`. В режиме `Debug` (или при запуске из `make verify` с `MCP_COOP_SKIP_XCODE_SCRIPT=1`) скрипт завершается на первой строке за `0 мс`.

| Схема Xcode (`xcshareddata/xcschemes/`) | Конфигурация | Переменные окружения | Назначение |
| :--- | :---: | :--- | :--- |
| [AgenticFactoryApp.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp.xcscheme) | `Debug` | `MCP_COOP_DISABLE_KEYCHAIN=1` | Быстрый запуск `Cmd+R` без системных запросов пароля связки ключей macOS и прогон всех `10` модульных тест-сьютов по `Cmd+U` |
| [AgenticFactoryApp-Verify.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp-Verify.xcscheme) | `Verify` | `MCP_COOP_DISABLE_KEYCHAIN=1` | Ручной запуск строгого гейта прямо из интерфейса Xcode с подсветкой ошибок прямо в редакторе (`--reporter xcode`) |
| [AgenticFactoryApp-Release.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp-Release.xcscheme) | `Release` | Без dev-заглушек (боевой Keychain) | Сборка финального оптимизированного бандла `-O` со stripping для `/Applications/MCP COOP.app` |

### 3.3. Фундамент для будущей итерации живых `XCUITest`
Написание самих сценариев `XCUITest` сознательно вынесено в отдельную будущую задачу, но кодовая база уже полностью подготовлена к приходу агента UI-тестирования:
1. В [AppBootstrapper.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/App/Composition/AppBootstrapper.swift) задокументирован контракт launch-переменных окружения:
   - `MCP_COOP_PROFILE_ROOT=/tmp/<test-uuid>` — изолирует `JSONL`-историю сессий, конфиги проектов, слепки и телеметрию во временной директории теста;
   - `MCP_COOP_DISABLE_KEYCHAIN=1` — заменяет системный Keychain на `InMemoryKeychainStore`;
   - встроенный офлайн-режим слэш-команд (`UITestSlashMockBootstrap`) позволяет проверять стриминг и карточки тулов без внешних LLM API.
2. В [AppAccessibilityIDsIntegrityTests.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Tests/DesignSystemTests/AppAccessibilityIDsIntegrityTests.swift) через рефлексию проверяется, что все идентификаторы `AppAccessibilityIDs` непусты, не содержат пробелов и `100%` уникальны по всему приложению.

---

## 4. Полная спецификация 6 контуров верификации (`make verify`)

Команда `make verify` (оркестратор [kit-dev-tools.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/kit-dev-tools.py)) последовательно выполняет 6 независимых проверок и печатает итоговый паспорт верификации. Любой статус кроме **`PASS`** во всех шести строках означает `exit code 1`.

### 4.1. Контур 1 — Архитектурный аудит (`kit_audit_engine.py`), `PMD CPD` и граф `.context/`

Анализатор [kit_audit_engine.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/kit_audit_engine.py) за `~1.5–2 сек` проверяет все `673` `.swift` файлов (`App` + `17` `Sources` + `10` `Tests`), каталог локализации и клоны кода, после чего `kit-dev-tools.py` запускает `scripts/03-context-check.py --strict`:

| Категория инварианта | Коды диагностик `kit_audit_engine.py` | Точное правило |
| :--- | :--- | :--- |
| **Потолок размера файлов** | `LINE_CEILING >500`, `APP_ROOT_VIEW_CEILING >60` | Каждый `.swift` файл строго `<= 500` физических строк (`AppRootView.swift` строго `<= 60` строк); файлы `450..500` строк выводятся в отчёт `Near-ceiling` для раннего контроля |
| **Семантические шапки** | `MISSING_ABOUTME`, `PROCESS_NOISE_IN_CONTEXT` | Первые 4 строки каждого файла в `Sources/` и `Tests/` обязаны иметь формат `// ABOUTME:`, `// ROLE:`, `// BOUNDARIES:`, `// CONTEXT:` на русском языке без временного мусора (`Phase`, `Фаза`, `Slice`, `spec/phase-*`) |
| **Ацикличность и слои DAG** | `FORBIDDEN_IMPORT_IN_APP`, `FORBIDDEN_IMPORT_IN_FOUNDATION`, `..._DOMAIN`, `..._ENGINE`, `..._RUNTIME`, `..._STATE`, `..._DS`, `..._FEATURE`, `HORIZONTAL_FEATURE_IMPORT`, `FORBIDDEN_MAINACTOR_RUN_IN_ENGINE` | Железная гексагональная граница: `CommonFoundation` -> `Domain` -> `Engine*` (`0` вызовов `MainActor.run` в `Engine*`); параллельно `PresentationState` и `DesignSystem` -> `7` изолированных `Feature*` -> склейка в `AppComposition`; `App/` импортирует только `AppComposition` + Apple-фреймворки |
| **Инкапсуляция внешних SDK** | `MISSING_INTERNAL_IMPORT`, `MCP_OUTSIDE_ENGINE_RUNTIME`, `CONTAINERIZATION_OUTSIDE_ENGINE_SANDBOX`, `SWIFTTERM_OUTSIDE_TERMINAL`, `STTEXTVIEW_OUTSIDE_SOURCE_CONTROL`, `CHARTS_OUTSIDE_TELEMETRY`, `WEBKIT_OUTSIDE_BROWSER_SANDBOX`, `APPKIT_IN_FORBIDDEN_SUBMODULE` | Сторонние пакеты импортируются только через `internal import` строго в своём модуле (`MCP` в `EngineRuntime`, `Containerization` в `EngineSandbox`, `SwiftTerm` в `FeatureTerminal`, `STTextView` в `FeatureSourceControl`, `Charts` в `FeatureOrchestration/Telemetry`, `WebKit` в `EngineSandbox/BrowserSandbox`) |
| **Контроль видимости `package`** | `FORBIDDEN_PUBLIC_OUTSIDE_COMPOSITION`, `REDUNDANT_PACKAGE_IN_EXT`, `EXCESSIVE_PACKAGE_TYPE` | `0` `public`-символов вне `AppComposition`; запрет повтора `package` у методов внутри `package extension`; запрет `package`-типов, не используемых ни в одном другом таргете (учитываются сигнатуры `package`-членов и dot-shorthand кейсы `package enum`) |
| **Современный стек Swift 6.4 & Zero-Bypass** | `LEGACY_SWIFTUI_API`, `LEGACY_SWIFTUI_MODIFIER`, `LEGACY_CONCURRENCY_PRIMITIVE`, `FORBIDDEN_DISPATCH_SEMAPHORE`, `FORBIDDEN_COMBINE_IMPORT`, `FORBIDDEN_PRECONCURRENCY_IMPORT`, `FORBIDDEN_XCTEST_IN_UNIT_TESTS`, `FORBIDDEN_PERIPHERY_IGNORE`, `FORBIDDEN_SWIFTLINT_DISABLE` | Запрещены `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, `@EnvironmentObject`, `AnyView`, `.foregroundColor(`, `.cornerRadius(`, `.id(UUID())`, `DispatchQueue.main/global`, `DispatchSemaphore`, `NSLock`, `os_unfair_lock`, `Task.sleep(nanoseconds:)`, `Combine`, `@preconcurrency import`, `XCTest`, а также любые `// periphery:ignore` и обходы `swiftlint:disable` для правил качества |
| **Дисциплина `DesignSystem`** | `RAW_COLOR_OUTSIDE_DS`, `RAW_COLOR_BW_IN_UI`, `LOCAL_ENUM_SYMBOLS`, `RAW_SF_SYMBOL_LITERAL`, `FORBIDDEN_BORDERED_BUTTON_STYLE` | Запрещены сырые RGB/HSL цвета (`Color(red:...)`, `NSColor(red:/calibratedRed:/srgbRed:/white:...)`, `#colorLiteral`), `Color.black`/`Color.white` в UI, локальные `enum Symbols`, строковые `Image(systemName:)` и системные стили кнопок `.bordered` / `.borderedProminent`. Мост `NSColor(theme.*)` из токена `ThemePalette` в AppKit разрешён |
| **Локализация `EN / RU`** | `MISSING_XCSTRINGS`, `XCSTRINGS_EMPTY_KEY`, `XCSTRINGS_TEMP_KEY`, `XCSTRINGS_MISSING_EN`, `XCSTRINGS_MISSING_RU` | Все `1069` ключей в `DesignSystem/Localization/Resources/Localizable.xcstrings` обязаны иметь непустой перевод и на английский (`en`), и на русский (`ru`), без временных ключей `smoke.*` / `placeholder.*` |
| **Чистота рантайма и `DRY`** | `FORBIDDEN_BUNDLE_MAIN`, `FORBIDDEN_DEBUG_CALL`, `COMMENT_MARKER`, `CPD_CLONE_SOURCES`, `CPD_CLONE_TESTS` | Запрещены `Bundle.main` в пакете (использовать `Bundle.module`), `print` / `NSLog` / `fatalError`, комментарии `TODO` / `FIXME` / `HACK` / `XXX` и любые дубликаты кода `PMD CPD >= 100` токенов (кроме единственной задокументированной пары стриминговых раннеров `ReAct` / `CognitiveGraph`) |
| **Граф знаний `.context/`** | `03-context-check.py --strict` | Проверяет все `7` контуров `SCHEMA.md v3.0`: валидность YAML-шапок, `100%` трекинг `547/547` исходных и `126/126` тестовых файлов, отсутствие битых или текстовых `[[wikilinks]]`, лимит `<= 50` непустых строк в `mod-*.md`, `errors=0 \| warnings=0` |

> **Критическое правило Hub-модулей для `.context/`:** сканер [01-context-scan.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/01-context-scan.py) считает любой SPM-таргет с `> 15` файлами и `>= 2` подпапками **узлом-хабом (`Hub`)**, у которого поле `source_files` обязано быть пустым (`[]`), а все файлы распределены по дочерним подпапкам-модулям (`mod-<target>-<submod>.md`). Класть `.swift`-файл прямо в корень такого таргета запрещено — `03-context-check.py --strict` сразу выдаст ошибку несоответствия покрытия (именно поэтому `OrchestrationDeckWidget.swift` перенесён в `Sources/FeatureOrchestration/Pipeline/OrchestrationDeckWidget.swift`).

### 4.2. Контур 2 — Детерминированное форматирование (`SwiftFormat --lint`)
Проверяет `App/`, `Sources/` и `Tests/` по правилам [.swiftformat](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.swiftformat) (`~0.3 сек`):
- `--swiftversion 6.4`, `--indent 4`, `--max-width 120`, `--smart-tabs enabled`;
- `--extension-acl on-extension` (модификатор `package` выносится на `package extension Type`, а не дублируется на методах);
- `--import-grouping access-control,alpha` (сначала `package import` по алфавиту, затем обычные `import`, затем `internal import`);
- `--some-any true`, `--strip-unused-args closure-only`, `--type-body-marks preserve`, `--header ignore`.

### 4.3. Контур 3 — Строгий AST-линтер (`SwiftLint --strict`)
Проверяет синтаксическое дерево всех `673` файлов по [.swiftlint.yml](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.swiftlint.yml) за `~0.2–0.3 сек` в режиме `strict: true`:
1. **Запрет аварийных операторов (`Zero Crash`):** `force_unwrapping`, `force_try`, `force_cast`, `implicitly_unwrapped_optional`, `fatal_error_message`, `non_optional_string_data_conversion`.
2. **Жёсткие метрики компактности и сложности (`SRP`):**
   - `function_body_length`: предупреждение (блокирующее в `--strict`) от **`55` строк**, ошибка от `75`;
   - `closure_body_length`: предупреждение от **`45` строк**, ошибка от `65`;
   - `cyclomatic_complexity`: предупреждение от **`10`** (`ignores_case_statements: true`), ошибка от `14`;
   - `function_parameter_count`: предупреждение от **`6`** (`ignores_default_parameters: true`), ошибка от `8`;
   - `nesting`: вложенность типов `<= 2`, вложенность управляющих конструкций в функциях `<= 3`;
   - `large_tuple`: максимум **`3` элемента** в кортеже (при `>= 4` создаётся именованная `struct`).
3. **Идиоматичность и чистота Swift 6.4:** `async_without_await`, `redundant_sendable`, `discouraged_optional_boolean`, `redundant_nil_coalescing`, `empty_count`, `first_where`, `contains_over_filter_count`, `contains_over_filter_is_empty`, `contains_over_first_not_nil`, `contains_over_range_nil_comparison`, `unused_closure_parameter`, `unused_control_flow_label`, `unused_enumerated`, `unused_optional_binding`, `unused_setter_value`.
4. **Запрет магических чисел (`no_magic_numbers`):** вне файлов `Sources/DesignSystem/Tokens/**`, `**/*Tokens.swift`, `**/*Constants.swift`, `App/Entry/AppRootView.swift` и `Tests/**` разрешены только числа `0`, `1`, `2`, `100`. Любые другие константы выносятся в профильные перечисления `*Tokens` / `*Constants`.

### 4.4. Контур 4 — Модульные тесты (`Swift Testing`, `10` таргетов)
Выполняет параллельный прогон `swift test --package-path Packages/AgenticFactoryKit --parallel`:
- Охватывает все слои от криптографии, `MutexBox`, парсеров, `AST`/`ContextGraph`, `Seatbelt` / `MicroVM` / `EgressProxy` и `AgentKernel` (`ReAct` + `CognitiveGraph` + `MCP` + `Undo`) до `@Observable`-сторов `PresentationState`, токенов `DesignSystem`, UI-виджетов `Feature*` и интеграционной сборки `AppComposition`.
- Асинхронные тесты с фоновыми задачами обязаны использовать явное ожидание условия (`waitUntil` с запасом таймаута и кооперативным `Task.yield()` / `Task.sleep(for:)`), а не хрупкие фиксированные задержки в единицы миллисекунд, ломающиеся под параллельной нагрузкой `swift test --parallel`.

### 4.5. Контур 5 — Сборка `AgenticFactoryApp` и `0` ворнингов Swift 6.4 (`SE-0458`)
Собирает приложение через `xcodebuild -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -configuration Debug -derivedDataPath /tmp/mcp-coop-verify build-for-testing` (с `COMPILER_INDEX_STORE_ENABLE=YES`) и объединяет все предупреждения компилятора из Контура 4 и Контура 5:
- Любое предупреждение компилятора первого лица (`#StrictMemorySafety`, `#UnnecessaryUnsafe`, `#ExistentialAny`, неиспользуемые переменные/импорты, предупреждения изоляции акторов) немедленно переводит Контур 5 в **`FAIL`**.

### 4.6. Контур 6 — Поиск мёртвого кода (`Periphery --strict` + `SwiftLint Analyze`)
Запускает `periphery scan --strict --index-store-path /tmp/mcp-coop-verify/Index.noindex/DataStore --skip-build` по правилам [.periphery.yml](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.periphery.yml):
- Гарантирует отсутствие мёртвых классов/структур/методов/свойств, `assign-only` полей и неиспользуемых параметров протоколов в боевом графе `MCP COOP.app`.
- Сохраняет справочные каталоги дизайн-системы (`Localization/**`, `Accessibility/**`, `Tokens/**`) через `retain_files`.
- Придерживается **Zero-Bypass Policy**: `0` `// periphery:ignore` в `App/` и `Sources/` (устаревший или мёртвый код удаляется, а не глушится).

---

## 5. Карта выполненного рефакторинга по слоям (`502` → `673` файлов)

В рамках приведения репозитория к стандарту `10 / 10` были переработаны более `350` существующих файлов и выделены **`29` новых когезивных файлов** (`+Feature.swift` расширений и модульных тестов) без потери единой пользовательской функции:

| Архитектурный слой | Новые выделенные файлы и ключевые изменения рефакторинга |
| :--- | :--- |
| **`1. Foundation & Domain`** (`CommonFoundation`, `Domain`) | В `SHA256Digest.swift` и `MutexBox.swift` выверена минимальная разметка `unsafe` (`SE-0458`) и строгая типизация `sending` для `Synchronization.Mutex`; в `Domain` вынесены именованные константы лимитов и сужена видимость внутренних моделей с `package` до `internal`. |
| **`2. Context, Platform & Sandbox`** (`PlatformServices`, `EngineContext`, `EngineSandbox`) | Выделены расширения [ContextGraphIntegrityValidator+Validation.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineContext/GraphScanner/ContextGraphIntegrityValidator+Validation.swift), [HardenedWebViewSessionController+Delegates.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Delegates.swift), [MicroVMImageStore+Models.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMImageStore+Models.swift), [MicroVMInstanceController+FrameCodec.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/MicroVMInstanceController+FrameCodec.swift), [SandboxEgressProxyService+NetworkIO.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineSandbox/NetworkGuard/SandboxEgressProxyService+NetworkIO.swift). В `SandboxProcessRunner.swift` некопируемый `Mutex` обёрнут в `Sendable`-контейнер `CaptureStateBox`; все C/POSIX/Keychain/Compression вызовы размечены минимальным `unsafe`. |
| **`3. EngineRuntime`** (`Kernel`, `Execution`, `Harness`, `LLM`, `MCP`) | Разгружены центральные координаторы ядра и раннеров через 7 когезивных расширений: [AgentKernel+TurnModels.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnModels.swift), [AgentKernel+TurnRunnerBridge.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/AgentKernel+TurnRunnerBridge.swift), [RuntimeTurnOrchestrator+SquadAndResolution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Kernel/Orchestration/RuntimeTurnOrchestrator+SquadAndResolution.swift), [AgentCognitiveGraphRunner+ToolExecution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner+ToolExecution.swift), [AgentReActLoopRunner+ToolExecution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/AgentReActLoopRunner+ToolExecution.swift), [CognitiveNodeChainExecutor+Streaming.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/Execution/Runners/CognitiveNodeChainExecutor+Streaming.swift), [LLMModelFailoverChainRunner+Models.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/LLM/LLMModelFailoverChainRunner+Models.swift), [MCPSessionPool+Connection.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/EngineRuntime/MCP/MCPSessionPool+Connection.swift). |
| **`4. DesignSystem & PresentationState`** | Выделены [AppStrings+BrowserHorizon.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+BrowserHorizon.swift), [AppStrings+DomainErrorsSystemFallbacks.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/AppStrings+DomainErrorsSystemFallbacks.swift), [DSButtonPrimitives+IconSlotAndModifiers.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Primitives/DSButtonPrimitives+IconSlotAndModifiers.swift), [ChatSessionStore+InteractiveActions.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/PresentationState/ChatSessionStore+InteractiveActions.swift) и [PresentationPreviewSeeds+Telemetry.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/PresentationState/PresentationPreviewSeeds+Telemetry.swift). Устранены все устаревшие `.foregroundColor` / `.cornerRadius`. |
| **`5. Features & AppComposition`** | Виджет `OrchestrationDeckWidget.swift` перенесён в поддиректорию `FeatureOrchestration/Pipeline/` под правило Hub-модулей `.context/`. В `AppComposition` крупные фабрики портов и графа сервисов разделены на [LiveChatAndComposerPorts+Execution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts+Execution.swift), [LiveOrchestrationAndInspectorPorts+Inspector.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts+Inspector.swift), [LivePorts+ChatExecution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+ChatExecution.swift) и [RuntimeServiceGraph+Bootstrap.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph+Bootstrap.swift). |
| **`6. Модульные сьюты Swift Testing`** | Крупные сьюты разделены на когезивные части (`GitChangesDiffAndShadowTests+ShadowDryRun.swift`, `MicroVMPoolAndBackendTests+Mocks.swift`, `CommandContextAndDispatcherToolsTests+WebViewAndDispatcher.swift`, `ProjectsStoreSearchAndArchiveTests.swift`, `SourceControlStoreTests.swift`, `AppAccessibilityIDsIntegrityTests.swift`); устранены все `!`/`try!`, гонки таймингов и предупреждения `SE-0458` / `ExistentialAny`. |

---

## 6. Обязательные стандарты написания кода Swift 6.4 (Шпаргалка для агентов)

Ниже зафиксированы практические правила, нарушение которых гарантированно завалит один из 6 контуров `make verify`:

### 6.1. Минимальная область `unsafe` (`SE-0458` — `.strictMemorySafety()`)
Безопасные методы стандартной библиотеки (`withUnsafeBytes`, `withUnsafeBufferPointer`, `withCString`) сами по себе безопасны — ключевое слово `unsafe` ставится **только** непосредственно перед обращением к указателю или C-функции внутри замыкания:

```swift
// ЗАПРЕЩЕНО (#UnnecessaryUnsafe на внешнем вызове + #StrictMemorySafety внутри):
let hash = unsafe data.withUnsafeBytes { rawBuffer in
    SHA256.hash(data: rawBuffer)
}

// ОБЯЗАТЕЛЬНЫЙ СТАНДАРТ:
let hash = data.withUnsafeBytes { rawBuffer in
    // Безопасность памяти: буфер валиден синхронно внутри замыкания withUnsafeBytes.
    unsafe SHA256.hash(data: rawBuffer)
}

// Для POSIX stat / lstat в прод-коде и тестах:
var fileStat = Darwin.stat()
let status = unsafe Darwin.lstat(fileURL.path, &fileStat)
```

### 6.2. Работа с `Synchronization.Mutex` (`~Copyable`) в `async` и замыканиях
Поскольку `Mutex<T>` в Swift 6.4 является некопируемым типом (`~Copyable`), его **нельзя** одновременно захватывать в escaping `@Sendable` замыкание и передавать параметром по значению во вспомогательные `async`-функции:

```swift
// ЗАПРЕЩЕНО (ошибка parameter of noncopyable type 'Mutex<...>' must specify ownership):
let state = Mutex<[Item]>([])
func verifyItems(state: Mutex<[Item]>) async throws { ... }

// ОБЯЗАТЕЛЬНЫЙ СТАНДАРТ (использовать MutexBox из CommonFoundation или локальный Sendable-класс в тестах):
let state = MutexBox<[Item]>([])
func verifyItems(state: MutexBox<[Item]>) async throws { ... }
```

### 6.3. Экзистенциалы (`SE-0335`) и импорты (`SE-0409`)
- Любой протокол в позиции типа параметра (включая значения по умолчанию в тестовых фабриках!), свойства или коллекции обязан иметь префикс `any`:
  `func makeKernel(hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher()) -> AgentKernel`
- По умолчанию пишется обычный `import Domain`. Модификатор `package import Domain` ставится **только** в том файле, где тип из `Domain` присутствует в сигнатуре `package`-типа/метода/свойства этого файла; иначе компилятор или анализатор выдаст предупреждение о лишнем уровне доступа импорта.
- Сторонние SDK (`MCP`, `SwiftTerm`, `STTextView`, `Charts`, `WebKit`) всегда импортируются явно как `internal import <SDK>` исключительно в разрешённом модуле.

### 6.4. Правила декомпозиции под `SwiftLint` (`<= 55` строк метода и `<= 500` строк файла)
При разбиении крупного файла `FooService.swift` на `FooService.swift` + `FooService+Execution.swift`:
1. **Проверяйте `private` в базовом файле:** в Swift `private`-свойства и методы видны только в пределах **одного файла**. Если вынесенный метод в `FooService+Execution.swift` обращается к полю или хелперу `FooService`, снимите `private` (оставив `internal` по умолчанию), но **не ставьте `package`**, если символ не нужен другим таргетам.
2. **Сразу проверяйте возвращаемые значения вынесенных хелперов:** если из длинного теста или метода выносится кусок кода `verifyStep(...)`, обязательно верните из него локальные переменные, которые используются ниже по тексту вызывающей функции.
3. **Группируйте параметры (`<= 5–6` аргументов):** если выделенный хелпер требует `7+` параметров, объедините связанные поля в локальную `private struct ...Context` вместо раздувания списка аргументов.

### 6.5. Цвета, модификаторы и AppKit-мосты
- В SwiftUI всегда используйте `.foregroundStyle(...)` вместо `.foregroundColor(...)` и `.clipShape(.rect(cornerRadius: ...))` вместо `.cornerRadius(...)`.
- Все кнопки вне `DesignSystem` строятся на примитивах `DSButton` / `DSIconButton` или `.buttonStyle(.plain)` — системные `.bordered` и `.borderedProminent` запрещены.
- В AppKit-компонентах (`NSTextView`, `TerminalView`, `NSPanel`) запрещены `NSColor(red:...)` / `NSColor(calibratedWhite:...)` — цвет всегда прокидывается из семантического слота `ThemePalette` через `NSColor(theme.surfaceElevated)`.

---

## 7. Операционный протокол для ИИ-агентов: SDD и скоростная воронка проверки

Главный процессный вывод из этого рефакторинга: **никогда не запускайте массовые правки без спецификации и никогда не используйте полный `make verify` (~65 сек) как цикл пошаговой отладки компиляции.**

### 7.1. Скоростная воронка верификации (`Fast Verification Funnel`)

Агенты обязаны проверять свои изменения строго по нарастающей стоимости команд:

| Этап | Команда | Длительность | Цель этапа |
| :---: | :--- | :---: | :--- |
| **1. Разведка API** | `make prep MODULE=<Target>` | `~0.5s` | Прочитать точные `package`-сигнатуры модуля и токены `DesignSystem` без загрузки десятков исходников в контекст |
| **2. Сплошная компиляция** | `swift build --package-path Packages/AgenticFactoryKit --build-tests -Xswiftc -continue-building-after-errors` | `~3–6s` | Одним быстрым инкрементальным проходом вскрыть **все** ошибки типов, видимости и ворнинги `SE-0458` сразу во всех `17 + 10` таргетах |
| **3. Таргетные тесты** | `swift test --package-path Packages/AgenticFactoryKit --filter <SuiteOrTarget>` | `~2–5s` | Мгновенно проверить логику затронутого тест-сьюта в изоляции |
| **4. Полный прогон тестов** | `swift test --package-path Packages/AgenticFactoryKit --parallel` | `~8–15s` | Убедиться, что все `10` тест-таргетов проходят параллельно с `0` предупреждений компилятора |
| **5. Быстрый статический гейт** | `make format && make audit && swiftlint --strict --quiet` | `~2–3s` | Автоформатирование + проверка шапок `ABOUTME`, потолка `500` строк, границ DAG, `xcstrings`, `PMD CPD` и всех правил `SwiftLint` |
| **6. Синхронизация `.context/`** | `python3 scripts/01-context-scan.py && python3 scripts/02-context-sync.py && python3 scripts/03-context-check.py --strict` | `~2s` | Обновить списки файлов и рёбра графа при добавлении/перемещении файлов и подтвердить `errors=0 \| warnings=0` |
| **7. Финальный паспорт `10/10`** | `make verify` | `~60–70s` | **Запускается ровно 1 раз в конце**, когда этапы 2–6 уже полностью зелёные, для подтверждения `Xcode Build` и `Periphery --strict` (`6/6 PASS`) |
| **8. Релизная поставка** | `make ship` / `make ship-open` | `~90s` | По запросу пользователя выполняет `verify` и устанавливает свежий `Release` в `/Applications/MCP COOP.app` |

### 7.2. Правила SDD и координации субагентов при крупных задачах

1. **Сначала SDD-спецификация в `spec/`:** перед любым кросс-модульным рефакторингом или крупной фичей создаётся/обновляется спецификация в `spec/` с явным перечнем затрагиваемых таргетов, точных сигнатур контрактов `*ActionPort`, новых файлов `+Feature.swift` и критериев приёмки.
2. **Послойный порядок при изменении сигнатур:** если меняются типы нижних уровней (`CommonFoundation` / `Domain` / `Engine*`), сначала стабилизируются и компилируются нижние уровни, и только затем правятся верхние (`PresentationState`, `Feature*`, `AppComposition`), чтобы не править зависимые модули вслепую.
3. **Запрет конкурирующих сборок и циклов `make verify` у воркеров:** при параллельной работе роя воркеры редактируют строго свои изолированные директории и проверяют синтаксис точечно, а единую сборку с `-continue-building-after-errors` и финальный `make verify` запускает один ответственный агент по скоростной воронке `7.1`.
4. **Проверка фактов перед отчётом пользователю:** запрещено называть причину сбоя или конкретный рецепт исправления по тексту одной строки лога, не открыв сам файл и не проверив сигнатуру функции (`sync` / `async`, захваты замыканий, акторную изоляцию).

---

## 8. Сводный реестр команд и конфигурационных файлов

| Артефакт / Скрипт | Роль в системе качества `MCP COOP` |
| :--- | :--- |
| [Makefile](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Makefile) | Единый интерфейс команд: `make prep`, `make format`, `make audit`, `make deadcode`, `make verify`, `make install`, `make run`, `make ship`, `make ship-open` |
| [Package.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Package.swift) | Манифест `Swift 6.4` / `.macOS(.v26)` со строгими настройками безопасности памяти (`SE-0458`), экзистенциалов (`SE-0335`), импортов (`SE-0409`) и изоляции (`SE-0461`) |
| [.swiftformat](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.swiftformat) | Конфигурация автоформатирования кода под Swift 6.4 (`120` символов, сортировка импортов, защита шапок и архива) |
| [.swiftlint.yml](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.swiftlint.yml) | Строгие AST-правила отказа от `!`/`try!`/`as!`, ограничения длины функций (`<= 55`), сложности (`<= 10`) и запрета магических чисел |
| [.periphery.yml](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/.periphery.yml) | Конфигурация графового анализатора мёртвого кода `Periphery --strict` с удержанием канонических каталогов `DesignSystem` |
| [kit-dev-tools.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/kit-dev-tools.py) | CLI-оркестратор подготовки API-шапок (`prepare`), автоформатирования, поиска мёртвого кода и 6-контурного финального паспорта `verify` |
| [kit_audit_engine.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/kit_audit_engine.py) | Движок проверки архитектурного DAG `17` модулей, инкапсуляции SDK, видимости `package`, `Localizable.xcstrings` (`en/ru`), шапок `ABOUTME` и `PMD CPD` |
| [xcode-quality-gate.sh](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/xcode-quality-gate.sh) | Скрипт фазы сборки Xcode для конфигураций `Verify` и `Release` (`0 мс` накладных расходов в `Debug`) |
| [install-release.sh](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/install-release.sh) | Скрипт чистой `Release`-сборки схемы `AgenticFactoryApp-Release` и установки готового приложения в `/Applications/MCP COOP.app` |
| [01-context-scan.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/01-context-scan.py) / [02-context-sync.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/02-context-sync.py) / [03-context-check.py](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/scripts/03-context-check.py) | Автоматический конвейер сканирования, синхронизации и 7-контурной строгой валидации архитектурного графа `.context/` (`SCHEMA.md v3.0`) |
