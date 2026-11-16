# MCP COOP — Нативная macOS-среда агентной разработки и оркестратор оснастки (`Harness`)

<p align="left">
  <a href="README.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

<p align="left">
  <img src="https://img.shields.io/badge/Платформа-macOS_26.0%2B-111111?style=flat-square&logo=apple" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/Xcode-27%2B-147EFB?style=flat-square&logo=xcode&logoColor=white" alt="Xcode 27+" />
  <img src="https://img.shields.io/badge/Swift-6.2_Strict_Concurrency-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.2 Strict Concurrency" />
  <img src="https://img.shields.io/badge/SPM-17_модулей_%2B_275_тестов-0A84FF?style=flat-square" alt="SPM Multi-Target (17 модулей, 275 тестов)" />
  <img src="https://img.shields.io/badge/MCP-swift--sdk_0.12.1-00A67E?style=flat-square" alt="MCP Swift SDK" />
  <img src="https://img.shields.io/badge/Sandbox-Seatbelt_%2B_Micro--VM-D97706?style=flat-square" alt="Zero-Trust Sandbox" />
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/Лицензия-Source--Available_(Free_Use)-8B5CF6?style=flat-square" alt="Source-Available License" /></a>
</p>

> **Навигация по презентации:** **Обзор** · [1. Рабочая среда и UI](docs/ru/01-workspace-and-ui.md) · [2. AI Workflows и Сквад](docs/ru/02-ai-workflows-and-squad.md) · [3. Harness и MCP](docs/ru/03-harness-and-mcp.md) · [4. Контекст и Кэш](docs/ru/04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](docs/ru/05-security-and-sandboxes.md) · [6. Архитектура и Тесты](docs/ru/06-architecture-and-testing.md)

---

**MCP COOP** (`MCP COOP.app`, собирается из схемы `AgenticFactoryApp` и пакета `AgenticFactoryKit`) — нативная macOS 26+ среда агентной разработки и декларативный оркестратор агентной оснастки (`Harness`), построенный как **17-модульная архитектура Swift 6.2** со строгой изоляцией акторов.

> [!IMPORTANT]
> **Зачем нужен MCP COOP?** Классические AI-обёртки прогоняют любую задачу через один линейный чат-цикл, размывают правила по скрытым файлам, сжигают токены на повторных поисках и запускают shell-команды с полными правами хоста. **MCP COOP** превращает агентную разработку в прозрачную, безопасную и экономную систему — объединяя **4-слотовый модульный `WorkbenchShell`**, **когнитивный граф состояний (`[THK] ⇄ [DEC] → [EXC]`)**, **визуальный конструктор `Harness` и `MCP`**, **самовалидируемый граф знаний `.context/`** и **двухуровневую Zero-Trust изоляцию**.

---

## 🧭 Обзор системы

```mermaid
flowchart TB
    subgraph UI["Модульный 4-слотовый WorkbenchShell + 7 виджетов-фич (@MainActor)"]
        WS["WorkbenchShell — leadingSidebar · centerMain · centerBottom · trailingSidebar"]
        FT["FeatureProjects · FeatureOrchestration · FeatureChat · FeatureTerminal · FeatureSourceControl · FeatureDiagnostics · FeatureSettings"]
        DS["DesignSystem (23 слота ThemePalette, AppSymbols, .plain-примитивы) + PresentationState (8 @Observable сторов)"]
    end

    subgraph Runtime["Headless-ядро (nonisolated, 0% SwiftUI)"]
        ER["EngineRuntime — AgentKernel, Loop vs Graph [THK] ⇄ [DEC] → [EXC], Decisions API, 5-контурный кэш и MCP SDK"]
        EC["EngineContext — Swift AST за <15 мс, 4-контурный валидатор .context/ и мост в Obsidian"]
        SH["SystemHarness — Встроенные Markdown/JSON промпты и резидентный сквад (Bundle.module)"]
    end

    subgraph Security["Zero-Trust контур исполнения и ОС"]
        SBX["EngineSandbox — Tier 1 Seatbelt SBPL, Tier 2 Linux Micro-VM, APFS clonefile, Anti-SSRF прокси, Split-Horizon браузер и JSONL"]
        PLT["PlatformServices — macOS Keychain, локальная диктовка SpeechAnalyzer и мосты IDE/Finder"]
    end

    UI --> Runtime
    Runtime --> Security
```

---

## 🗂️ Вкладки интерактивной презентации

Переходите по разделам ниже как по слайдам презентации возможностей платформы:

| # | Слайд / Вкладка | Фокус раздела | Ключевые возможности |
| :-: | :--- | :--- | :--- |
| **01** | **[Рабочая среда и нативный UI](docs/ru/01-workspace-and-ui.md)** | 4-слотовый `WorkbenchShell` и `DesignSystem` | Слоты `TabbedCardContainer`, `23`-слотовая `ThemePalette` (`Light` и `WarmGraphite`), `7` изолированных виджетов `Feature*`, изоляция `PromptComposerStore`, `SwiftTerm` PTY (`⌘J`), `STTextView` Diff Viewer и `ModalRouter` |
| **02** | **[AI Workflows и Сквад](docs/ru/02-ai-workflows-and-squad.md)** | Когнитивная оркестрация | Режимы `Loop` vs `Graph` (`[THK] ⇄ [DEC] → [EXC]`) в `EngineRuntime`, System One `Decisions API` (`0` out-токенов), сквад `SystemHarness`, `/` процессы и 7 контуров `@`-упоминаний через `PresentationState` |
| **03** | **[Harness Wizard и MCP](docs/ru/03-harness-and-mcp.md)** | Декларативная оснастка агентов | Живое `Global`/`Local` обнаружение `Rules`, AAIF `Skills`, `Hooks`, `SystemHarness` (`Bundle.module`), безопасный `/learn`, Keychain в `PlatformServices` и инкапсулированный `internal import MCP` (`OAuth 2.1 + PKCE`) |
| **04** | **[Контекст, Кэш и Телеметрия](docs/ru/04-context-caching-and-telemetry.md)** | Граф знаний и экономика токенов | Автономный `EngineContext` (`< 15 мс` Swift AST, 4 контура валидации `.context/`, Obsidian), `EngineRuntime/Caching` (5 контуров), `JSONL`-леджер `EngineSandbox/Persistence` и вкладки в `FeatureOrchestration` |
| **05** | **[Zero-Trust Безопасность](docs/ru/05-security-and-sandboxes.md)** | Защита от `OWASP Agentic Top 10` | `EngineSandbox` (`Boundary`, `Seatbelt`, `MicroVM`, `BrowserSandbox`, `NetworkGuard`, `ShellInspection`, `Persistence` `0o600`), `APFS clonefile` Shadow Dry-Run и FIFO-очередь эскалаций в `ModalRouter` |
| **06** | **[Модульная архитектура и Тесты](docs/ru/06-architecture-and-testing.md)** | `AgenticFactoryKit` на Swift 6.2 | Тонкий `App/` + 17-модульный `Package.swift` (видимость `package`, `public`-граница `AppComposition`), разделение `nonisolated` / `@MainActor`, `Struct Witnesses` (`*ActionPort`), **275 тестов `Swift Testing`** и `make verify` |

---

## 📂 Структура репозитория

```text
├── App/                                 # Тонкая оболочка macOS (AgenticFactoryApp -> MCP COOP.app, ~67 строк)
│   ├── Entry/                           # AgenticFactoryApp.swift, AppRootView.swift (<= 60 строк)
│   ├── Composition/                     # AppBootstrapper.swift
│   └── Resources/                       # Assets.xcassets, Info.plist, agentic-factory.entitlements
├── Packages/AgenticFactoryKit/          # Единый мульти-таргетный SPM-пакет Swift 6.2 (17 модулей + 10 тест-таргетов)
│   ├── Package.swift
│   ├── Sources/
│   │   ├── CommonFoundation/            # [1. База] Mutex, SHA-256, форматтеры (nonisolated, чистый Foundation)
│   │   ├── Domain/                      # [1. База] Сущности, value-объекты, ошибки, контракты *ActionPort
│   │   ├── SystemHarness/               # [2. Движок] Встроенный датасет промптов и сквада (Bundle.module)
│   │   ├── PlatformServices/            # [2. Движок] macOS Keychain, SpeechAnalyzer, мосты Finder/IDE
│   │   ├── EngineSandbox/               # [2. Движок] Boundary, Seatbelt, MicroVM, BrowserSandbox, NetworkGuard, ShellInspection, Persistence
│   │   ├── EngineContext/               # [2. Движок] GraphScanner, SwiftAST, TechStack (Bundle.module), ObsidianBridge
│   │   ├── EngineRuntime/               # [2. Движок] AgentKernel, Execution, LLM, Caching, MCP (internal import MCP), Harness
│   │   ├── PresentationState/           # [3. Стейт] 8 @Observable сторов + ModalRouter + WorkbenchStateContainer
│   │   ├── DesignSystem/                # [3. UI] 23-слотовая ThemePalette, AppSymbols, .plain-примитивы, WorkbenchShell, L10n
│   │   ├── FeatureProjects/             # [4. Фича] Дерево проектов, промоушен Scratch и поиск
│   │   ├── FeatureOrchestration/        # [4. Фича] Дека Agents, Pipeline, Harness, Context и Telemetry
│   │   ├── FeatureChat/                 # [4. Фича] Таймлайн, Undo-чекпоинты и изолированный PromptComposerWidget
│   │   ├── FeatureTerminal/             # [4. Фича] Пулируемый PTY-терминал (SwiftTerm)
│   │   ├── FeatureSourceControl/        # [4. Фича] Изменения Git, worktrees и STTextView Diff Viewer
│   │   ├── FeatureDiagnostics/          # [4. Фича] Поток логов, карантинные артефакты и браузер субагента
│   │   ├── FeatureSettings/             # [4. Фича] Профиль, каталог моделей и MCP-коннекторы
│   │   └── AppComposition/              # [5. Композиция] Граф DI, живые порты, WorkbenchRootView и public-граница
│   └── Tests/                           # 10 зеркальных тест-таргетов Swift Testing (275 мгновенных тестов без TEST_HOST)
├── scripts/                             # kit-dev-tools.py (prepare/audit/verify/gauge) и kit_audit_engine.py
├── Makefile                             # install, run, install-new, run-new, prep, audit, verify
├── docs/                                # Двуязычные слайды презентации (docs/en/* и docs/ru/*)
├── .context/                            # Граф знаний Graph-of-Thought (GoT)
├── .agents/                             # Локальные AAIF-плагины, инженерные правила и навыки
└── agentic-factory.xcodeproj            # Проект Xcode 27+ (Buildable Folders)
```

---

## 🚀 Быстрый старт

1. **Системные требования**: **macOS 26.0+**, **Xcode 27+** и компилятор **Swift 6.2** *(чип Apple Silicon требуется для опционального Tier-2 запуска `Virtualization.framework` Linux Micro-VM)*.
2. **Сборка и запуск (`MCP COOP.app`)**:
   - Откройте `agentic-factory.xcodeproj` в Xcode, выберите схему **`AgenticFactoryApp`** и запустите (`⌘R`).
   - Либо соберите и запустите Release-сборку из терминала: `make run-new` (устанавливается в `/Applications/MCP COOP.app`).
3. **Инженерные гейты качества**:
   - `make prep MODULE=FeatureChat` — сгенерировать компактный бриф, TOC и `package`/`public` API-шапку.
   - `make audit` — прогнать статический аудит, `ABOUTME`, DAG-границы импортов, `Localizable.xcstrings` и `PMD CPD` по `App/` + 17 модулям + 10 тест-таргетам.
   - `swift test --package-path Packages/AgenticFactoryKit` — запустить все **275 мгновенных unit-тестов `Swift Testing`** без запуска host-приложения `.app`.
   - `make verify` — единый финальный гейт: `audit` + `swift test` + `xcodebuild` (`AgenticFactoryApp`).
4. **Подключение моделей и коннекторов**:
   - В `Settings → Models` добавьте LLM-провайдеров (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek` или локальные эндпоинты) — API-ключи сохраняются исключительно в системном **macOS Keychain**.
   - В `Settings → Connectors` активируйте пресеты или кастомные `Stdio` / `Streamable HTTP` серверы MCP.

---

## 🤝 Сообщество и вклад в проект

Мы искренне рады инженерам, AI-исследователям и энтузиастам нативной разработки под macOS, которые хотят присоединиться к комьюнити и вместе развивать **MCP COOP**! Если вам близка идея продуманных когнитивных графов, развития `Harness Wizard`, новых MCP-коннекторов, песочниц безопасности и выверенного UI — присоединяйтесь к обсуждениям, создавайте Issues и присылайте Pull Request'ы в основной репозиторий.

- **Key Developer:** **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

## 📄 Лицензия

**MCP COOP** распространяется под лицензией **[MCP Coop Source-Available & Free Use License](LICENSE.md)** *(на английском языке)*:

- **Бесплатное использование и 100% открытый код:** Приложение полностью бесплатно для локальной сборки и работы, а весь исходный код открыт для ревью и аудита безопасности.
- **Совместный контрибьютинг:** Форки разрешены исключительно для подготовки и отправки Pull Request'ов обратно в официальный репозиторий проекта.
- **Запрет копирования и переиспользования:** Копирование кода, модулей или промптов в сторонние проекты, публикация собственных изменённых сборок/форков и коммерческое переиспользование запрещены.

Copyright (c) 2026 **MCP Coop** · Key Developer: **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

<p align="right">
  <strong>Начать презентацию →</strong> <a href="docs/ru/01-workspace-and-ui.md">01. Рабочая среда и нативный UI →</a>
</p>

---
*Создано с инженерной точностью для эры агентных систем.*
