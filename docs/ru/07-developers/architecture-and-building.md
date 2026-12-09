# Архитектура, сборка и верификация контрибьюторов

> **Документация:** [Главная](../index.md) · [01. Рабочая область](../01-workspace/workbench-and-themes.md) · [02. Агенты](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness и MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Контекст и телеметрия](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Безопасность](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Настройки](../06-settings-and-reference/unified-settings.md) · **07. Разработчикам**

---

## Архитектурная философия

**MCP COOP** создан как нативное десктопное приложение для **macOS 26.0+** на языке **Swift 6.4** с поддержкой **`.strictMemorySafety()` (`SE-0458`)**, **`NonisolatedNonsendingByDefault` (`SE-0461`)**, **`InternalImportsByDefault` (`SE-0409`)** и **`ExistentialAny` (`SE-0335`)**.

Вместо единого монолитного таргета приложения, где представления SwiftUI, фоновый ввод-вывод и сторонние SDK переплетены между собой, кодовая база разделена на **тонкую оболочку входа macOS** и **модульный Swift-пакет (`AgenticFactoryKit`: 17 библиотечных целей + headless `EvalCLI`)**, организованный в виде строгого **5-уровневого ациклического графа (DAG)**. Такая архитектура даёт контрибьюторам три фундаментальные гарантии, проверяемые компилятором Swift и автоматическими шлюзами CI:
1. **Ноль ввода-вывода в главном потоке на Кадре 0:** При запуске приложение никогда не обращается к диску или Keychain синхронно; вся работа с хранилищем, Git, Keychain и AST выполняется вне `@MainActor` во вспомогательных функциях `@concurrent`.
2. **Гарантированные компилятором границы и изоляция SDK:** Срезы функциональности (Features) никогда не импортируют друг друга или модули Engine, а тяжёлые сторонние SDK строго скрыты за `internal import`.
3. **Мгновенное тестирование без хоста:** **10 зеркальных тест-таргетов `Swift Testing`** выполняются за секунды через команду `swift test` без необходимости запуска `MCP COOP.app`.

---

## 5-уровневый модульный DAG (17 библиотечных целей + `EvalCLI` + тонкая оболочка App)

```mermaid
flowchart TD
    L5["Уровень 5 · Точка входа и композиция (@MainActor + @concurrent)\nТонкая оболочка App → AppComposition (Единственный public-фасад и граф DI)"]
    L4["Уровень 4 · 7 независимых функциональных срезов (@MainActor, 0 горизонтальных импортов)\nProjects · Orchestration · Chat · Terminal · SourceControl · Diagnostics · Settings"]
    L3["Уровень 3 · Состояние и дизайн-система (@MainActor, 0% импортов Engine)\nPresentationState (8 @Observable сторов + ModalRouter) · DesignSystem (24 слота ThemePalette, Liquid Glass, WorkbenchShell)"]
    L2["Уровень 2 · Headless-движок и платформа (nonisolated, 0% SwiftUI)\nEngineRuntime · EngineContext · EngineSandbox · PlatformServices · SystemHarness"]
    L1["Уровень 1 · Чистый фундамент и доменная модель (nonisolated, 0% UI/IO)\nDomain (100% Sendable сущности, типизированные ошибки, 12 файлов контрактов) · CommonFoundation (MutexBox, CoalescingGate, SHA-256)"]

    L5 --> L4 --> L3 --> L1
    L5 --> L2 --> L1
```

### Ответственность уровней и целей

| Уровень | Цели | Изоляция акторов | Ключевые обязанности и границы |
| :---: | :--- | :---: | :--- |
| **L5** | `App`, `AppComposition` | `@MainActor` + `@concurrent` | Тонкая оболочка окна `@main` (`1200×760`), безопасное завершение по `⌘Q` (таймаут 4 с), единственная граница `public` API, граф DI и пакетирование дельт SSE (`RuntimeDeltaBatcher`). |
| **L4** | `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings` | `@MainActor` | 7 независимых UI-срезов, читающих сторы `@Observable` через `@Environment`. Ноль перекрёстных импортов фич и ноль импортов модулей `Engine*`/`PlatformServices`. |
| **L3** | `PresentationState`, `DesignSystem` | `@MainActor` | `PresentationState` (0% SwiftUI/Engine): единый источник правды (SSOT) контекста проекта, 8 сторов `@Observable`, чистые `Projections` и `Sendable` порты действий. `DesignSystem`: 24-слотовая палитра `ThemePalette`, всплывающие окна macOS 26 Tahoe Liquid Glass, `.buttonStyle(.ds(...))`, `WorkbenchShell`, ресурсы локализации EN/RU в `Bundle.module`. |
| **L2** | `EngineRuntime`, `EngineContext`, `EngineSandbox`, `PlatformServices`, `SystemHarness` | `nonisolated` | Headless когнитивный движок (`Loop` и `Graph`, 5-контурный KV-кэш, пул MCP), Context Graph и лексический сканер Swift AST (<15 мс), песочница Zero-Trust (Seatbelt, Micro-VM, Anti-SSRF, Zero-Secret, Browser), Keychain и `SpeechAnalyzer`, а также встроенные шаблоны `SystemHarness`. |
| **L1** | `Domain`, `CommonFoundation` | `nonisolated` | 100% `Sendable` доменные модели, строго типизированные ошибки `DomainErrorDescribable`, 12 файлов контрактов YAGNI, примитивы `MutexBox` (обёртка над `Synchronization.Mutex`), `CoalescingGate` (Single-Flight), `SHA256Digest` и чистые форматтеры. |

### Изоляция сторонних SDK (`internal import`)
Каждая внешняя зависимость строго изолирована внутри единственного владеющего таргета, поэтому её типы никогда не просачиваются в публичные API пакета:
- **`MCP` (`mcp-swift-sdk`)** → строго внутри `EngineRuntime`
- **`Containerization` / `Virtualization` / `WebKit`** → строго внутри `EngineSandbox`
- **`SwiftTerm`** → строго внутри `FeatureTerminal`
- **`STTextView`** → строго внутри `FeatureSourceControl`
- **`Charts`** → строго внутри `FeatureOrchestration` (Телеметрия)

---

## Локальная сборка и схемы Xcode

### Предварительные требования
- **macOS 26.0+** (рекомендуется Apple Silicon для тестирования опциональной песочницы Tier-2 Linux Micro-VM)
- **Xcode** с набором инструментов **Swift 6.4**
- Опциональные консольные утилиты, используемые полным шлюзом верификации: `SwiftFormat`, `SwiftLint`, `Periphery` и Homebrew `PMD` (`CPD`)

### Схемы Xcode и переопределения окружения
- **`AgenticFactoryApp` (`Debug`):** Быстрый запуск по `⌘R` (`0 мс` скриптовых фаз, флаг `MCP_COOP_DISABLE_KEYCHAIN=1` переключает Keychain на хранение в оперативной памяти, чтобы macOS не запрашивала пароли при отладке). Нажмите `⌘U` для запуска всех **10 таргетов `Swift Testing`**. Переменная `MCP_COOP_PROFILE_ROOT=<dir>` изолирует тестовый профиль.
- **`AgenticFactoryApp-Verify` (`Verify`):** Строгий компиляторный шлюз внутри Xcode (`SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`).
- **`AgenticFactoryApp-Release` (`Release`):** Оптимизированная сборка `-O` с удалением мёртвого кода и системным macOS Keychain для развёртывания в `/Applications/MCP COOP.app`.

---

## Автоматизированный пайплайн качества и 6-контурная верификация (`Makefile`)

Каждый Pull Request и релиз проходят через детерминированный пайплайн команд `Makefile`:

| Команда | Когда запускать | Что проверяет |
| :--- | :--- | :--- |
| `make prep MODULE=<Цель>` | Перед редактированием модуля | Выводит компактные заголовки `package`/`public` API, оглавление файлов и карту токенов Design System. |
| `make format` | В процессе разработки | Автоматически форматирует код всех целей Swift по правилам Swift 6.4 (`SwiftFormat`). |
| `make audit` | Быстрый внутренний цикл (~2 с) | Проверяет ограничения размера файлов (`<= 500` строк) и функций, канонические заголовки, импорты 5-уровневого DAG, политику Zero-Bypass (блокирует `periphery:ignore` и `swiftlint:disable`), соответствие строк EN/RU в `Localizable.xcstrings` и дубликаты `PMD CPD`. |
| `make deadcode` | После рефакторинга | Графовый анализ неиспользуемого кода и импортов (`Periphery --strict` + `SwiftLint` Analyze). |
| `make verify` | **Обязательно перед PR / слиянием** | Запускает все **6 контуров качества**: `audit` + **12-контурную валидацию Context Graph** + `SwiftFormat --lint` + `SwiftLint --strict` + все **10 хостлесс тест-таргетов `Swift Testing`** + `xcodebuild` (`0` предупреждений, `SE-0458`) + `Periphery --strict`. |
| `make eval` | Опционально (офлайн/живые бенчмарки) | Запускает headless-таргет `EvalCLI` на Golden Dataset / сквад-кейсах / наборе безопасности (изолирован от `make verify`). |
| `make ui-test` | Проверка UI-регрессий | Запускает нативный набор macOS `XCUITest` (`UITests`). |
| `make ship` / `make ship-open` | Доставка релиза | Запускает `make verify`, собирает приложение `Release` и устанавливает его в `/Applications/MCP COOP.app` (с возможностью немедленного запуска). |

> [!TIP]
> **Быстрый внутренний цикл разработки:** Итерируйте с помощью точечных вызовов `swift test --filter <Тест>` и связки `make format && make audit`, а полный шлюз `make verify` запускайте один раз перед коммитом или открытием Pull Request.

---

<p align="left">
  ← <a href="../06-settings-and-reference/keyboard-shortcuts-and-faq.md">Горячие клавиши и FAQ</a> &nbsp;|&nbsp; <strong>Вернуться в начало:</strong> <a href="../index.md">Главная документации ↺</a>
</p>
