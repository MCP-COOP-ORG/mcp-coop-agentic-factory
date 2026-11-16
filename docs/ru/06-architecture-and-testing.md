# 06 · Модульная архитектура Swift 6.2, хранение и верификация

<p align="left">
  <a href="../en/06-architecture-and-testing.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · [3. Harness и MCP](03-harness-and-mcp.md) · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · **6. Архитектура и Тесты**

---

> [!IMPORTANT]
> **Проблема → Решение:** Монолитные Xcode-таргеты страдают от `MainActor Creep`, медленного `TEST_HOST` и утечек UI/SDK-зависимостей. **MCP COOP** построен по архитектуре **Thin `App/` + Единый мульти-таргетный `AgenticFactoryKit` (`Package.swift`)**: **`17` модулей** с видимостью `package`, единственной `public`-границей в `AppComposition`, раздельной изоляцией акторов (`headlessSwiftSettings` `nonisolated` против `uiSwiftSettings` `.defaultIsolation(MainActor.self)`), **`275` мгновенными тестами `Swift Testing` в `10` таргетах (без `TEST_HOST`)** и конвейером качества (`make prep`, `make audit`, `make verify`).

---

## 🏗️ Граф зависимостей `AgenticFactoryKit` (`17` модулей + `App/`)

```mermaid
flowchart TD
    App["App/ (Тонкая оболочка macOS: ~67 строк)"] --> AC["AppComposition (Единственная public-граница, DI, живые порты и ModalHost)"]

    subgraph UI["uiSwiftSettings (.defaultIsolation(MainActor.self))"]
        F["7 независимых виджетов Feature* (Projects · Orchestration · Chat · Terminal · SourceControl · Diagnostics · Settings)"]
        DS["DesignSystem (23-слотовая ThemePalette, AppSymbols, .plain-примитивы, WorkbenchShell, L10n)"]
        PS["PresentationState (8 @Observable сторов + ModalRouter — зависит ТОЛЬКО от Domain)"]
    end

    subgraph Engine["headlessSwiftSettings (nonisolated, 0% SwiftUI)"]
        ER["EngineRuntime (internal import MCP)"]
        EC["EngineContext (AST и граф .context/)"]
        ES["EngineSandbox (Seatbelt, MicroVM, Browser, Network, Persistence)"]
        PL["PlatformServices (Keychain, Speech, IDE)"]
        SH["SystemHarness (датасет Bundle.module)"]
    end

    subgraph Base["Чистый Foundation (nonisolated)"]
        Dom["Domain (Сущности, Value-объекты, Ошибки, Struct Witnesses *ActionPort)"]
        CF["CommonFoundation (Mutex, Crypto, Formatting)"]
    end

    AC --> F & DS & PS & ER & EC & ES & PL & SH
    F --> DS & PS
    DS --> Dom
    PS --> Dom
    ER --> EC & ES & SH & PL
    EC & ES & PL & SH --> Dom
    Dom --> CF
```

---

## 📐 Фундаментальные инженерные инварианты

1. **Компиляторная изоляция слоёв и SDK (видимость `package`)**:
   - Все `17` модулей делятся контрактами через Swift `package`; вне `AppComposition` действует строгий запрет `0` `public`/`open` объявлений.
   - `App/Entry/AppRootView.swift` не превышает `60` строк; модули `Feature*` никогда не импортируют друг друга и не зависят от `Engine*`.
   - Тяжёлые SDK изолированы в 3 точках: `MCP` только в `EngineRuntime` (`internal import MCP`), `SwiftTerm` только в `FeatureTerminal`, `STTextView` только в `FeatureSourceControl`.
2. **Раздельная изоляция акторов и `Struct Witnesses` (`*ActionPort`)**:
   - `Package.swift` задаёт `headlessSwiftSettings` (`nonisolated` по умолчанию) для `CommonFoundation`, `Domain`, `SystemHarness`, `PlatformServices`, `EngineContext`, `EngineSandbox` и `EngineRuntime`, а `uiSwiftSettings` (`.defaultIsolation(MainActor.self)`) — для `PresentationState`, `DesignSystem`, `Feature*` и `AppComposition`.
   - `PresentationState` общается с `AppComposition` строго через `Sendable` `Struct Witnesses` (`*ActionPort`) из `Domain`, позволяя компилировать `Feature*` и `Engine*` полностью параллельно.
3. **Политика `Zero-Hardcode` (`ThemePalette` + `AppSymbols`)**:
   - Ноль сырых hex-цветов, `Color.black`/`Color.white`, `.bordered`/`.borderedProminent` и строковых литералов SF Symbols в `Feature*` и `AppComposition`. `DesignSystemTests` автоматически проверяет каждую иконку `AppSymbols` через `NSImage(systemSymbolName:)` и валидирует `Localizable.xcstrings` (`650` ключей, `100%` паритет EN/RU).

---

## 💾 Локальная топология хранения (`~/.mcp-coop/`)

```text
~/.mcp-coop/
├── config/          # models.json, agents.json, mcp_config.json, projects/<ID>.json (секреты — в Keychain)
├── sessions/<UUID>/ # manifest.json, events-<agent>.jsonl, blobs/<sha256>.blob, telemetry-*.jsonl, artifacts/ (0o700/0o600)
├── sandbox/         # scratch/<UUID>/ (0o700), worktrees/ (Git + APFS clonefile), vm/ (SHA-256 Linux Micro-VM)
└── telemetry/       # token-ledger.jsonl (глобальный межпроектный OTel GenAI леджер)
```

---

## ✅ `275` мгновенных тестов (`10` таргетов) и конвейер качества

- **Модульные и интеграционные тесты без `TEST_HOST` (`swift test --package-path Packages/AgenticFactoryKit`)**:
  - **`10` зеркальных тест-таргетов**: `CommonFoundationTests`, `DomainTests`, `PlatformServicesTests`, `EngineContextTests`, `EngineSandboxTests`, `EngineRuntimeTests`, `DesignSystemTests`, `PresentationStateTests`, `FeaturesTests` и `AppCompositionTests` — **275 тестов `Swift Testing`**, проходящих за секунды без запуска `MCP COOP.app`.
- **Автоматизированные гейты (`scripts/kit-dev-tools.py` + `Makefile`)**:
  - `make prep MODULE=<Target>` — генерирует `task_brief.md`, `slice_toc.md` и `slice_api_header.md` со счётчиками строк и карточкой `DesignSystem`.
  - `make audit` — проверяет потолок `< 500` строк, 4-строчные шапки `ABOUTME`, DAG импортов, `public`-границы, `Zero-Hardcode`, `Localizable.xcstrings`, защищённые контуры и детектор клонов **Homebrew `PMD CPD`**.
  - `make verify` — единый финальный гейт: `audit` + `swift test` + `xcodebuild` (`AgenticFactoryApp`) с компактным паспортом времени выполнения.

---

<p align="left">
  ← <a href="05-security-and-sandboxes.md">05. Zero-Trust безопасность и песочницы</a> &nbsp;|&nbsp; <strong>К началу презентации:</strong> <a href="../../README.ru.md">Обзор ↺</a>
</p>
