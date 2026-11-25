# SDD Спецификация Фазы 1: Фундамент, Домен и Системный Харнесс (`CommonFoundation`, `Domain`, `SystemHarness`)

> **Документ:** Phase 1 Implementation Specification (Agentic SDD 2026)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md) (Разделы 3–5, 7–9)
> **Связанные узлы графа:** `.context/entities/modules/mod-domain.md`, `.context/entities/modules/mod-system-harness.md`
> **Целевые таргеты:** `CommonFoundation`, `Domain`, `SystemHarness`, `CommonFoundationTests`, `DomainTests`
> **Статус:** `✅ Completed (2026-11-14) — 0 errors, 0 warnings, 95/95 tests passing`

---

## 1. Цель и границы скоупа (`Objective & Scope`)

### 1.1. Бизнес- и инженерная цель
Сформировать в локальном пакете `Packages/AgenticFactoryKit` эталонный, свободный от UI и локализации фундамент приложения (`CommonFoundation`, `Domain`, `SystemHarness`) на базе строгого **Swift 6.2–6.4 (`nonisolated`)**, выполнив в процессе переноса глубокую декомпозицию монолитных моделей, унификацию повторяющихся структур и устранение бойлерплейта по продакшен-практикам 2026 года.

### 1.2. Входит в скоуп (`In Scope`)
- `Packages/AgenticFactoryKit/Sources/CommonFoundation/{Concurrency,Crypto,Formatting}`
- `Packages/AgenticFactoryKit/Sources/Domain/{Errors,ValueObjects,Entities,Contracts}`
- `Packages/AgenticFactoryKit/Sources/SystemHarness/{Loader,Compiler,Resources/Dataset}`
- `Packages/AgenticFactoryKit/Tests/{CommonFoundationTests,DomainTests}`
- Точечное обновление `Packages/AgenticFactoryKit/Package.swift` на Волне `1.4` (подключение ресурсов `SystemHarness` и зависимости `SystemHarness` в `DomainTests`).
- Удаление стартовых заглушек Фазы 0 (`CommonFoundationModule.swift`, `DomainModule.swift`, `SystemHarnessModule.swift`) на Волне `1.4` после наполнения модулей реальными типами.

### 1.3. Вне скоупа (`Out of Scope — STRICTLY FORBIDDEN`)
- Старый монолитный контур `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` — используется **исключительно в режиме `read-only` как эталон бизнес-логики**. Любые правки в нём запрещены.
- Таргеты Фаз 2–4 (`PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime`, `PresentationState`, `DesignSystem`, `Feature*`) и оболочка `App/`.

---

## 2. Технический стек и инварианты компилятора (`Technical Constraints`)

1. **Языковой режим и изоляция:**
   - `SwiftLanguageMode.v6`, macOS 26+, профиль `headlessSwiftSettings`:
     - `ExistentialAny` — все протокольные экзистенциалы **MUST** объявляться явно (`any SomeProtocol`).
     - `InternalImportsByDefault` (SE-0409) — обычный `import` приватен для файла/таргета. Если сигнатура `package`-типа раскрывает типы из `Foundation`, `CommonFoundation` или `Domain` (`UUID`, `Date`, `URL`, `Data`, `Locale`, доменные модели), в начале файла **MUST** использоваться явный `package import Foundation` / `package import CommonFoundation` / `package import Domain`.
     - `NonisolatedNonsendingByDefault` — все типы в этих трёх таргетах по умолчанию `nonisolated`. Не замусоривать объявления структур и перечислений избыточным префиксом `nonisolated`, который был нужен только в старом UI-таргете.
   - Атрибут `@MainActor` в `Domain` допустим **только** на протоколах системно-привязанных сессий (`SpeechTranscribing`, `HardenedWebViewSessionControlling`). С чистых доменных фабрик и демо-каталогов старые пометки `@MainActor` **MUST** быть сняты.
2. **Разрешённые системные импорты по слоям:**
   - `CommonFoundation`: **только** `Foundation`, `Synchronization`, `CryptoKit`.
   - `Domain`: **только** `Foundation` и `CommonFoundation`.
   - `SystemHarness`: **только** `Foundation` и `Domain` (доступ к встроенному датасету строго через `Bundle.module`, никогда через `Bundle.main`).
   - **Жёсткий запрет:** `0` импортов `SwiftUI`, `AppKit`, `WebKit`, `Combine` и `0` обращений к `AppStrings` во всех таргетах Фазы 1.
3. **Модификаторы доступа и инициализаторы:**
   - Межмодульные типы, свойства, кейсы и методы внутри `AgenticFactoryKit` **MUST** использовать уровень видимости `package` (`public` используется только там, где тип напрямую вызывается из тонкой оболочки `App/`).
   - Поскольку компилятор Swift синтезирует почленный `init` у структур как `internal`, каждая межмодульная `package struct` **MUST** содержать явный `package init(...)`.
   - Все значимые типы, ошибки и DTO в Фазе 1 **MUST** конформить `Sendable`.

---

## 3. Стандарты инженерии, декомпозиции и комментирования 2026 (`Code & Context Standards`)

### 3.1. Актуальные практики декомпозиции и борьбы с бойлерплейтом (2026)
При переносе кода из `agentic-factory/` **запрещено** механически копировать крупные файлы «как есть». Разработчик **MUST** применять современные паттерны Swift 6 (2026):
- **Когезивная модульность (`SRP` + мягкий потолок `~500` строк):**
  - Разделять пассивные модели данных (`Entities` / `ValueObjects`) и чистые вычислительные алгоритмы, парсеры, билдеры или стейт-машины (`+Builder`, `+Parser`, отдельные файлы алгоритмов вроде Myers Diff или сканеров триггеров).
  - Выделять пространства имён констант и синтаксических токенов в отдельные типизированные `enum ...Tokens` / `...Constants` (uninhabited enums без кейсов), не смешивая сотни строк констант с бизнес-сущностями в одном гигантском файле.
- **Агрессивная унификация и `DRY / KISS / YAGNI / SSOT`:**
  - Выявлять и схлопывать повторяющийся бойлерплейт (однотипные `Codable`-обёртки, ручной подсчёт `SHA-256` хексов, форматирование размеров/дат/токенов, повторяющиеся паттерны идентификаторов, метаданных ошибок и фильтрации/группировки списков) в лаконичные переиспользуемые примитивы, протоколы с дефолтными реализациями и generic value-типы.
  - **Zero-Hardcode:** никаких магических чисел (таймаутов, лимитов строк/байтов, весов ранжирования) и рассыпанных строковых литералов в логике — все пороговые значения и протокольные ключи живут в единых типизированных настройках и перечислениях (`SSOT`).
- **Языковой стандарт:**
  - Весь код, имена типов, свойств, методов и системные/протокольные литералы — строго на **английском языке**.
  - Шапки файлов и функциональные док-комментарии — на **русском языке**.

### 3.2. Стандарт комментирования кода под ИИ-контекст (`Context Anchors / ABOUTME 2026`)

#### А. Обязательная шапка каждого `.swift`-файла (`ABOUTME` Context Anchor)
В самом начале каждого файла (строки 1–4) **MUST** располагаться компактный машиночитаемый контекстный якорь из 4 строк. Никаких шаблонных шапок Xcode (`Created by...`) и никаких свалок аббревиатур в скобках (`(SDD AC-4 / Clean Architecture / 100% DRY / SRP)`):

```swift
// ABOUTME: <Target>/<Subfolder>/<FileName>.swift
// ROLE: <Одно чёткое предложение: какую конкретную функциональную роль выполняет файл>.
// BOUNDARIES: <Что запрещено добавлять сюда (например: без I/O, UI/AppStrings и мутабельных сервисов)>.
// CONTEXT: <Точный указатель на узел .context/ или контракт, например: .context/entities/modules/mod-domain.md>.
```

#### Б. Правила комментариев внутри файла (`Zero Noise, Functional Signal Only`)
- **Только суть функционала:** док-комментарии `///` ставятся на `package`/`public` типах и нетривиальных методах/алгоритмах, лаконично объясняя **функциональное назначение, инвариант или граничное условие**.
- **Полный запрет на информационный шум и мусор:**
  - **NEVER** комментировать очевидные свойства, дублируя их имя словами (запрещено писать `/// Идентификатор элемента` над `package let id: UUID` или `/// Название` над `package let title: String`).
  - **NEVER** оставлять закомментированный код, историю правок, номера старых задач/AC в докстрингах или декоративные ASCII-разделители.
  - `// MARK: -` использовать умеренно (только для смысловой навигации в файлах >120 строк, без лозунгов и воды).

---

## 4. Карта архитектуры и маршрутизации файлов (`As-Is -> To-Be`)

### 4.1. `CommonFoundation` (выделение общих низкоуровневых утилит без бизнес-специфики)
| Целевая папка | Что создаётся и унифицируется (`SSOT`) | Источники эталонной логики (`read-only`) |
| :--- | :--- | :--- |
| `CommonFoundation/Concurrency/` | Типобезопасные `Sendable`-обёртки и хелперы вокруг `Synchronization.Mutex`, коалесцирующие/лимитирующие примитивы без `NSLock` и `@unchecked Sendable`. | Паттерны `Mutex` в `agentic-factory/Core/{Runtime,Sandbox,Persistence}` |
| `CommonFoundation/Crypto/` | Единый `SHA256Digest` / канонизатор байтов и строк (`hex`, `shortHex`, потоковое/файловое хеширование на `CryptoKit`) — убирает дублирование `SHA256.hash` по всему проекту. | Дубликаты `SHA256` в `LLMPromptCacheWirePolicy.swift`, `SandboxTokens.swift`, `MicroVMImageStore.swift`, `SessionBlobStore.swift` |
| `CommonFoundation/Formatting/` | Чистые `nonisolated` форматтеры размеров байтов, счётчиков токенов, длительностей и дат (`ISO-8601`) без обращения к локализации UI. | Чистые форматтеры метрик/дат из `Domain` и `Core` |

### 4.2. `Domain` (декомпозиция и очистка 44 файлов `agentic-factory/Domain/`)
| Целевая папка | Назначение и правила размещения | Исходные файлы референса и обязательные точки декомпозиции |
| :--- | :--- | :--- |
| `Domain/Errors/` | Единый типизированный каталог доменных ошибок (`Sendable`, `Equatable`, структурированные коды и метаданные **без `LocalizedError` на базе `AppStrings`**). Перевод кодов в локализованный текст выполняется позже строго на уровне `DesignSystem`. | Вычленить и унифицировать ошибки из `LLMModelDomainModels.swift` (`LLMRuntimeError`), `SandboxExecutionModels.swift` (`SandboxExecutionError`), `BrowserSandboxModels.swift` (`BrowserSandboxError`), `SpeechTranscriptionModels.swift` (`VoiceInputFailureReason`), `AgentArtifactModels.swift` (`AgentArtifactSecurityWarning`), `BundledSystemHarnessDatasetLoader.swift` + базовые коды ошибок рантайма/инструментов. |
| `Domain/ValueObjects/` | Неизменяемые структурно сравниваемые значимые типы (`Equatable`, `Hashable`, `Sendable`), синтаксические токены, парсеры контента, сканеры триггеров, AST-узлы, дифф-сегменты и алгоритмы расчёта, когнитивные узлы, права и телеметрические метрики. | `AgentActorModels.swift`, `WorkspaceBottomInputMode.swift`, `SpeechTranscriptionModels.swift`, `ComposerTriggerScanner.swift`, `ConversationContentParser.swift`, `SwiftASTDomainModels.swift`, `TechStackDomainModels.swift`, `LocalPermissionDomainModels.swift`, `SandboxExecutionModels.swift`, `ShadowExecutionModels.swift`, значимые части и алгоритмы из `AgentFileDiffModels.swift` (`740` строк — **MUST** разделить модели ханков/документа и алгоритм `Anchored Myers Diff`), `InfoTileDomainModels.swift` (`589` строк — **MUST** разделить токены/теги/аксессуары и generic `InfoTileListState`), `AgentTelemetryDomainModels.swift` (`653` строки — **MUST** разделить токены/ключи кэша и агрегаты телеметрии), `AgentToolDomainModels.swift` (`486` строк — отделить токены/схемы параметров от вызовов) и `AgentCognitiveToolDomainModels.swift`. |
| `Domain/Entities/` | Доменные сущности с идентичностью, агрегаты сессий, событий, проектов, манифестов, харнесса, моделей LLM, коннекторов MCP, команд, меншенов, изменений и артефактов. | `ConversationMessageModels.swift`, `AgentLogModels.swift`, `AgentArtifactModels.swift`, `ExternalIDEModels.swift`, `InspectorDomainModels.swift`, `InspectorSampleCatalogs.swift` (убрать `@MainActor`, сократить бойлерплейт UUID-таблиц), `AgentChangeModels.swift` (`504` строки — разделить сущности изменений/коммитов и группировку по дереву), `AgentSessionEventModels.swift` (`725` строк — **MUST** разделить `AgentSessionEvent`/`Payload`, `SubagentContextSlice` и снапшоты `AgentSessionManifest`), `WorkspaceAuthorityModels.swift` (`498` строк — разделить `WorkspaceAuthority` и `ProjectResourceConfig`), `LLMModelDomainModels.swift` (`537` строк — **MUST** разделить дескрипторы моделей/роутинга и сообщения/стриминг чата), `LLMModelCatalogConfiguration.swift`, `LLMDecisionsDomainModels.swift`, `ContextGraphDomainModels.swift`, `HarnessDomainModels.swift` (`679` строк — **MUST** разделить токены/скоупы, `HarnessEntityDescriptor` и `HarnessCatalogSnapshot`), `AgentManifestDomainModels.swift`, `SubagentOrchestrationModels.swift`, `AgentHookModels.swift`, `MCPConnectorDomainModels.swift`, `SlashCommandDomainModels.swift` (`492` строки — разделить токены/дескрипторы команд и payload-модели `/grill-me`, `/learn`, `/compact`), `AtMentionDomainModels.swift`, `BrowserSandboxModels.swift` (модели отдельно от протокола и ошибок). |
| `Domain/Contracts/` | Чистые протоколы-порты и лёгкие `Sendable`-контракты взаимодействия слоёв без реализаций. | `RuntimeContracts.swift`, `AgentToolContracts.swift`, `SystemHarnessContracts.swift`, `SessionTelemetryContracts.swift`, `SlashCommandRuntimeContracts.swift`, `AtMentionRuntimeContracts.swift`, `MCPRuntimeContracts.swift`, `SpeechTranscribing.swift` + протокол `HardenedWebViewSessionControlling` из `BrowserSandboxModels.swift`. |

### 4.3. `SystemHarness` (встроенный датасет и компилятор топологий)
| Целевая папка | Что переносится и рефакторится | Источники эталонной логики (`read-only`) |
| :--- | :--- | :--- |
| `SystemHarness/Resources/Dataset/` | Копирование всех `19` файлов встроенного датасета (`system-harness-catalog.json` + `18` `.md` шаблонов). | `agentic-factory/SystemHarness/Dataset/*` |
| `SystemHarness/Loader/` | Токены датасета, DTO каталога, шаблонизатор `{{PLACEHOLDER}}` и загрузчик из **`Bundle.module`** (с типизированной ошибкой из `Domain/Errors`). | `SystemHarnessTokens.swift`, `SystemHarnessDatasetModels.swift`, `SystemHarnessTemplateRenderer.swift`, `BundledSystemHarnessDatasetLoader.swift` |
| `SystemHarness/Compiler/` | Декларативный граф инструкций, компилятор промптов, `DefaultSystemHarnessProvider` и чистые доменные мосты **без `AppStrings`** (заголовок встроенных слэш-команд передаётся параметром или нейтральным дефолтом, не завязанным на UI-бандл). | `DeclarativeAgentHarnessGraph.swift`, `SystemHarnessPromptCompiler.swift`, `DefaultSystemHarnessProvider.swift`, `SystemHarnessDomainBridges.swift` |

---

## 5. Пошаговая декомпозиция по волнам (`Implementation Waves`)

Исполнение ведётся строго последовательно. Каждая волна завершается отчётом разработчика и аудитом техлида перед апрувом пользователя на следующий шаг:

- [x] **Волна 1.1 — База, Ошибки и Значимые типы (`CommonFoundation` + `Domain/Errors` + `Domain/ValueObjects`):**
  1. Реализовать чистые утилиты в `CommonFoundation/{Concurrency,Crypto,Formatting}`.
  2. Спроектировать единую систему типизированных ошибок в `Domain/Errors` без зависимостей от `AppStrings`.
  3. Перенести, декомпозировать и унифицировать значимые типы, синтаксические токены, парсеры и дифф-алгоритмы в `Domain/ValueObjects` (соблюдая потолок `~500` строк на файл).
- [x] **Волна 1.2 — Сущности сессии, чата, диффов и инспектора (`Domain/Entities` — часть А):**
  1. Перенести и декомпозировать модели сообщений чата, событий сессии и снапшотов манифеста (`AgentSessionEventModels`), логов, изменений и коммитов (`AgentChangeModels`), артефактов, внешних IDE и каталогов сэмплов (`InspectorSampleCatalogs` без `@MainActor` и табличного бойлерплейта), а также сущности карточек `InfoTile`.
- [x] **Волна 1.3 — Сущности агентного рантайма (`Domain/Entities` — часть Б):**
  1. Перенести и декомпозировать `WorkspaceAuthority` и конфиги проектов, каталог и модели LLM / Decisions, граф контекста, манифесты агентов, субагентов, хуков и харнесса (`HarnessDomainModels`), вызовы инструментов, коннекторы MCP, слэш-команды (`SlashCommandDomainModels`), `@`-меншены и сущности браузерной песочницы.
- [x] **Волна 1.4 — Контракты, `SystemHarness` и подключение ресурсов (`Domain/Contracts` + `SystemHarness`):**
  1. Перенести и очистить протоколы-порты в `Domain/Contracts` (явные `any`, чистые сигнатуры).
  2. Перенести файлы датасета в `SystemHarness/Resources/Dataset/`, реализовать `SystemHarness/{Loader,Compiler}` поверх `Bundle.module` и без `AppStrings`.
  3. Подключить ресурсы `SystemHarness` и зависимость `"SystemHarness"` для `DomainTests` в `Packages/AgenticFactoryKit/Package.swift` (аккуратно обработав `README.md`, чтобы не возникало конфликта `exclude` vs `resources` в SwiftPM).
  4. Удалить временные якорные файлы Фазы 0 (`CommonFoundationModule.swift`, `DomainModule.swift`, `SystemHarnessModule.swift`).
- [x] **Волна 1.5 — Модульные тесты и Fresh-Eye аудит (`CommonFoundationTests` + `DomainTests`):**
  1. Написать чистые, быстрые `Swift Testing` (`@Test`, `#expect`) сьюты в `Tests/CommonFoundationTests` (крипто-дайджесты, `Mutex`-примитивы, форматтеры) и `Tests/DomainTests` (парсеры чата и триггеров `/` и `@`, алгоритм диффов Майерса, инварианты событий/манифестов/телеметрии/харнесса, загрузчик `Bundle.module` и компилятор промптов `SystemHarness`).
- [x] **Волна 1.6 — Финальные гейты сборки и тестов (`Zero-Warnings Gate`):**
  1. Чистая пересборка `swift package clean && swift build --build-tests` -> **`0 errors, 0 warnings`**.
  2. Полный прогон `swift test --package-path Packages/AgenticFactoryKit` -> **100% тестов зелёные** (`95` модульных тестов Фазы 1 + `6` smoke-тестов будущих фаз за ~0.05 с).

---

## 6. Жёсткие правила и ограничения для агента-разработчика (`Agent Guardrails`)

- **✓ ALWAYS:**
  - Читать исходные файлы в `agentic-factory/` точечно — **только те, которые относятся к текущей волне**.
  - Начинать каждый создаваемый `.swift`-файл с 4-строчного `ABOUTME`-якоря (Раздел `3.2`) и писать только осмысленные функциональные комментарии без воды.
  - Ставить `package import` при экспорте типов в `package`-сигнатурах и явно объявлять `package init` у межмодульных структур.
  - Декомпозировать крупные файлы (`> ~500` строк) на логически цельные модули и устранять дублирующийся бойлерплейт через общие типизированные сущности.
- **❌ NEVER:**
  - **НЕ запускать** `swift build`, `swift test` или `xcodebuild` в ходе Волн `1.1`–`1.5`.
  - **НЕ вставлять** временные заглушки, пустые фейковые типы или костыли ради промежуточной компиляции незавершённых волн — сначала пишется 100% чистого кода всех волн Фазы 1.
  - **НЕ изменять** ни одного файла в `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` или таргетах вне скоупа Фазы 1.
  - **НЕ импортировать** `SwiftUI` / `AppKit` и **НЕ обращаться** к `AppStrings` или `Bundle.main`.

---

## 7. Критерии приёмки Фазы 1 (`Acceptance Criteria`)

- **`AC-1` (Нулевая зависимость от UI и локализации):** в `CommonFoundation`, `Domain` и `SystemHarness` отсутствует любая зависимость от `SwiftUI`, `AppKit`, `WebKit` и `AppStrings`.
- **`AC-2` (Качество декомпозиции и `Zero-Hardcode`):** все бывшие файлы-гиганты (`>500` строк) разложены на сфокусированные файлы по принципу `SRP`; магические числа и сырые строковые литералы вынесены в единые типизированные константы/перечисления (`SSOT`), повторяющийся бойлерплейт устранён.
- **`AC-3` (Соблюдение стандарта `ABOUTME` и чистоты комментариев):** 100% новых файлов имеют лаконичную 4-строчную шапку `ABOUTME` (`ROLE / BOUNDARIES / CONTEXT`), а комментарии внутри кода описывают исключительно суть функционала без информационного мусора.
- **`AC-4` (Честный Swift 6 `nonisolated` и `package` API):** все межмодульные типы снабжены явными `package`/`public` модификаторами, явными `package init` и корректными `package import`, без избыточных `nonisolated` и без паразитных `@MainActor`.
- **`AC-5` (Автономный `SystemHarness` на `Bundle.module`):** весь встроенный датасет (`19` файлов) загружается и валидируется через `Bundle.module` без единого обращения к `Bundle.main`.
- **`AC-6` (Чистая финальная сборка и мгновенные тесты на Волне 1.6):** после завершения всех волн и получения апрувов пакет собирается с `0` предупреждений, а `CommonFoundationTests` и `DomainTests` проходят за доли секунды без запуска host `.app`.

---

## 8. Фактический итог выполнения Фазы 1 (`As-Built Summary`)

### 8.1. Доставленный состав модулей (`90` исходных `.swift`-файлов + `19` ресурсов + `8` тестовых файлов)
1. **`CommonFoundation` (`4` файла):**
   - `Concurrency/MutexBox.swift` (`MutexBox`, `AtomicCounter` на `Synchronization.Mutex` с `sending`-замыканиями Swift 6).
   - `Concurrency/CoalescingGate.swift` (атомарная single-flight дедупликация конкурентных задач по ключу).
   - `Crypto/SHA256Digest.swift` (унифицированный `SHA-256` для `Data`, `String`, `[UInt8]` и файлов).
   - `Formatting/MetricFormatters.swift` (чистые `nonisolated` форматтеры байтов, токенов, длительностей и `ISO-8601`).
2. **`Domain` (`78` файлов, `>300` типов, все файлы `< 440` строк):**
   - `Errors/` (`7` файлов): типизированные `Sendable`-ошибки без связки с `AppStrings`.
   - `ValueObjects/` (`30` файлов): вычлененный алгоритм `AnchoredMyersDiff`, синтаксические токены, парсеры чата и триггеров, AST/TechStack модели, схемы инструментов и телеметрии.
   - `Entities/` (`32` файла): декомпозированные бывшие монолиты сессии (`AgentSessionEvent`, `AgentSessionManifest`, `SubagentContextSlice`), диффов и дерева изменений (`AgentFileDiffDocument`, `AgentChangeItem`, `AgentChangeDirectoryTree`), харнесса (`HarnessTokensAndScope`, `HarnessEntityDescriptor`, `HarnessCatalogSnapshot`), LLM/Decisions, слэш-команд, `@`-меншенов, MCP и защиты путей (`ProtectedPathPolicy`, `WorkspaceAuthority`).
   - `Contracts/` (`9` файлов): все порты ядра и инспектора (`RuntimeContracts`, `AgentToolContracts`, `MCPRuntimeContracts`, `AtMentionRuntimeContracts`, `SlashCommandRuntimeContracts`, `SystemHarnessContracts`, `SessionTelemetryContracts`) и ровно два изолированных платформенных моста `@MainActor` (`SpeechTranscribing`, `BrowserSandboxContracts`).
3. **`SystemHarness` (`8` Swift-файлов + `19` файлов датасета):**
   - Встроенный каталог `system-harness-catalog.json` и `18` `.md`-шаблонов подключены через `.process("Resources/Dataset")` в `Package.swift` и читаются строго из `Bundle.module` (`0` обращений к `Bundle.main` и `AppStrings`).
4. **Модульные тесты (`Tests/CommonFoundationTests` + `Tests/DomainTests`):**
   - `8` тестовых файлов на чистом `Swift Testing` (`95` `@Test`-кейсов в `29` сьютах), время полного прогона `~0.05` с без запуска host `.app`.

### 8.2. Зафиксированные инженерные инварианты для Фаз 2–5
- **Zero-Warnings Clean Build Gate:** приёмка фазы проводится строго через `swift package clean && swift build --build-tests` (`0 errors, 0 warnings`), так как инкрементальный кэш скрывает предупреждения в ранее скомпилированных файлах.
- **Строгий `SE-0409` и `ExistentialAny`:** `package import` ставится исключительно при экспорте типов в `package`/`public` сигнатурах файла (иначе локальный `import`); в кастомных `Codable` всегда явно указывается `any Decoder` / `any Encoder`.
- **Circuit Breaker для агентов:** не более `2–3` итераций на отдельный дефект в одном направлении -> смена угла зрения (анализ первоисточника) -> эскалация техлиду без зацикливания.
- **Политика `.context/`:** на время параллельной миграции (Фазы 1–4) старый `.context/` остаётся неприкосновенной `read-only` картой legacy-кода; полная пересборка `.context/` под новую архитектуру выполняется один раз на Фазе 5 после удаления старого монолита.
