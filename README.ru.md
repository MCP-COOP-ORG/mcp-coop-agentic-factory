# MCP Coop: Agentic Factory - AI Workflows & Harness Wizard

<p align="left">
  <a href="README.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

<p align="left">
  <img src="https://img.shields.io/badge/Платформа-macOS_15.0%2B-111111?style=flat-square&logo=apple" alt="macOS 15.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0_Strict_Concurrency-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/UI-SwiftUI_%2B_%40Observable-0A84FF?style=flat-square" alt="SwiftUI" />
  <img src="https://img.shields.io/badge/MCP-swift--sdk_0.12.1-00A67E?style=flat-square" alt="MCP Swift SDK" />
  <img src="https://img.shields.io/badge/Sandbox-Seatbelt_%2B_Micro--VM-D97706?style=flat-square" alt="Zero-Trust Sandbox" />
  <img src="https://img.shields.io/badge/Архитектура-Clean_%2B_Zero--Magic-6366F1?style=flat-square" alt="Clean Architecture" />
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/Лицензия-Source--Available_(Free_Use)-8B5CF6?style=flat-square" alt="Source-Available License" /></a>
</p>

> **Навигация по презентации:** **Обзор** · [1. Рабочая среда и UI](docs/ru/01-workspace-and-ui.md) · [2. AI Workflows и Сквад](docs/ru/02-ai-workflows-and-squad.md) · [3. Harness и MCP](docs/ru/03-harness-and-mcp.md) · [4. Контекст и Кэш](docs/ru/04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](docs/ru/05-security-and-sandboxes.md) · [6. Архитектура и Тесты](docs/ru/06-architecture-and-testing.md)

---

**MCP Coop: Agentic Factory - AI Workflows & Harness Wizard** — нативная macOS-среда агентной разработки и декларативный оркестратор агентной оснастки (`Harness`), спроектированный на Swift 6 со строгой конкурентностью.

> [!IMPORTANT]
> **Зачем нужен Agentic Factory?** Классические AI-обёртки прогоняют любую задачу через один линейный чат-цикл, размывают правила по скрытым файлам, сжигают токены на повторных поисках и запускают shell-команды с полными правами хоста. **Agentic Factory** превращает агентную разработку в прозрачную, безопасную и экономную инженерную систему — объединяя **3-колоночную нативную IDE**, **когнитивный граф состояний (`[THK] ⇄ [DEC] → [EXC]`)**, **визуальный конструктор `Harness` и `MCP`**, **самовалидируемый граф знаний `.context/`** и **двухуровневую Zero-Trust изоляцию**.

---

## 🧭 Обзор системы

```mermaid
flowchart TB
    subgraph UI["3-колоночная нативная среда macOS"]
        SB["Sidebar — Проекты, Scratch-сессии и 52pt Mini-Rail"]
        WS["Workspace — Агенты, Pipeline, Harness, Context, Telemetry, Таймлайн и PTY"]
        IN["Inspector — Живые логи, STTextView Diff Viewer и карантин артефактов"]
    end

    subgraph Runtime["Акторно-изолированное когнитивное ядро (AgentKernel)"]
        CG["Инженерные режимы — Loop vs Graph [THK] ⇄ [DEC] → [EXC]"]
        DEC["System One Decisions API — 0 выходных токенов, Short-Circuit и Foreman"]
        SQ["Резидентный сквад — [MA] Orchestrator + Explorer, Implementer, Reviewer, Browser"]
        CH["5-контурный KV и SHA-256 Read-кэш + OTel GenAI телеметрия"]
    end

    subgraph Ecosystem["Harness Wizard и Граф Знаний"]
        HR["Global & Local Harness — Rules, AAIF Skills, Hooks и /learn"]
        MCP["Живые MCP-коннекторы — Stdio Seatbelt, HTTP + OAuth 2.1, Progressive Disclosure"]
        CTX["Граф .context/ (GoT) — Swift AST за 15 мс, 4-контурный валидатор и Obsidian"]
    end

    subgraph Security["Zero-Trust контур исполнения"]
        SBX["Tier 1 Seatbelt SBPL + Tier 2 Virtualization.framework Linux Micro-VM"]
        SHD["APFS CoW Shadow Dry-Run + изоляция Git Worktree"]
        NET["Loopback доменный прокси (Anti-SSRF) + Split-Horizon WKWebView браузер"]
    end

    UI --> Runtime
    Runtime --> Ecosystem
    Runtime --> Security
```

---

## 🗂️ Вкладки интерактивной презентации

Переходите по разделам ниже как по слайдам презентации возможностей платформы:

| # | Слайд / Вкладка | Фокус раздела | Ключевые возможности |
| :-: | :--- | :--- | :--- |
| **01** | **[Рабочая среда и нативный UI](docs/ru/01-workspace-and-ui.md)** | 3-колоночное рабочее место | Адаптивный `52pt` Mini-Rail, промоушен `Scratch → Project`, таймлайн с атомарным `Undo`, локальная голосовая диктовка, `SwiftTerm` PTY (`⌘J`), `STTextView` Diff Viewer и запуск внешних IDE |
| **02** | **[AI Workflows и Сквад](docs/ru/02-ai-workflows-and-squad.md)** | Когнитивная оркестрация | Режимы `Loop` vs `Graph` (`[THK] ⇄ [DEC] → [EXC]`), System One `Decisions API` (`0` out-токенов), резидентный сквад из 4 субагентов (`Explorer`, `Implementer`, `Reviewer`, `Browser`), `/` слэш-команды и 7 контуров `@`-упоминаний |
| **03** | **[Harness Wizard и MCP](docs/ru/03-harness-and-mcp.md)** | Декларативная оснастка агентов | Живое `Global`/`Local` обнаружение `Rules`, AAIF `Skills`, `Hooks`, интерактивный биндинг `Harness → Pipeline`, встроенный `SystemHarness`, безопасный `/learn` и официальный `mcp-swift-sdk` (`OAuth 2.1 + PKCE`) |
| **04** | **[Контекст, Кэш и Телеметрия](docs/ru/04-context-caching-and-telemetry.md)** | Граф знаний и экономика токенов | `.context/` GoT (`< 15 мс` Swift AST сканер, 4 контура валидации, синхронизация с Obsidian), 5-контурный кэш (`5m` KV-пиннинг + `<context_graph_delta>`), 3-уровневая `Telemetry`, `JSONL` OTel-леджер и `Rate-Limit Mode` |
| **05** | **[Zero-Trust Безопасность](docs/ru/05-security-and-sandboxes.md)** | Защита от `OWASP Agentic Top 10` | Workspace Trust Gate, гибрид `Seatbelt` + тёплый пул `Linux Micro-VM`, 4 уровня `Local Permissions` + AST/`[DEC]` классификатор, `APFS clonefile` Shadow Dry-Run, анти-SSRF прокси и `Split-Horizon` браузер |
| **06** | **[Чистая архитектура и Тесты](docs/ru/06-architecture-and-testing.md)** | Инженерные стандарты и хранение | Чистый `Foundation`-слой `Domain`, строгая конкурентность Swift 6, политика `Zero-Magic`, crash-safe `JSONL` + `SHA-256` блобы в `~/.mcp-coop/` и 95+ тестовых наборов `Swift Testing` и `XCUITest` |

---

## 📂 Структура репозитория

```text
├── .context/                   # Граф знаний Graph-of-Thought (index.md, SCHEMA.md, модули, контракты, решения)
├── .agents/                    # Локальные AAIF-плагины, инженерные правила и навыки рабочего пространства
├── docs/                       # Двуязычные слайды презентации (docs/en/* и docs/ru/*)
├── agentic-factory/            # Основной таргет нативного приложения macOS 15+
│   ├── Domain/                 # Чистые Foundation-сущности, value-объекты и межслойные контракты
│   ├── SystemHarness/          # Встроенный датасет Markdown/JSON-шаблонов и декларативная топология сквада
│   ├── Core/                   # AgentKernel, Sandbox/Micro-VM, MCP, LLM wire-кодеки, токены тем и локализации
│   ├── Features/               # Изолированные UI-модули (Sidebar, Workspace, PromptComposer, Terminal, Inspector, Settings)
│   └── agentic_factoryApp.swift
├── agentic-factoryTests/       # Зеркальные модульные и интеграционные тесты Swift Testing (Seatbelt, Worktree, Runtime)
├── agentic-factoryUITests/     # Детерминированные XCUITest-наборы поверх реестра AppAccessibilityIDs
├── agentic-factory.xcodeproj   # Нативный проект Xcode 16+
└── LICENSE.md                  # Лицензия Source-Available & Free Use (EN)
```

---

## 🚀 Быстрый старт

1. **Системные требования**: **macOS 15.0+**, **Xcode 16+** и компилятор **Swift 6.0** *(чип Apple Silicon требуется для опционального Tier-2 запуска `Virtualization.framework` Linux Micro-VM)*.
2. **Сборка и запуск**: Откройте `agentic-factory.xcodeproj` в Xcode, выберите схему `agentic-factory` и запустите приложение (`⌘R`).
3. **Подключение моделей и коннекторов**:
   - В `Settings → Models` добавьте LLM-провайдеров (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek` или локальные эндпоинты) — API-ключи сохраняются исключительно в системном **macOS Keychain**.
   - В `Settings → Connectors` активируйте пресеты или кастомные `Stdio` / `Streamable HTTP` серверы MCP.
4. **Разработка через граф контекста**: Изучите `.context/index.md` (или вкладку `Workspace → Context` внутри приложения) — модули, SDD-контракты и AST-символы автоматически проверяются по 4 контурам целостности.

---

## 🤝 Сообщество и вклад в проект

Мы искренне рады инженерам, AI-исследователям и энтузиастам нативной разработки под macOS, которые хотят присоединиться к комьюнити и вместе развивать **Agentic Factory**! Если вам близка идея продуманных когнитивных графов, развития `Harness Wizard`, новых MCP-коннекторов, песочниц безопасности и выверенного UI — присоединяйтесь к обсуждениям, создавайте Issues и присылайте Pull Request'ы в основной репозиторий.

- **Key Developer:** **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

## 📄 Лицензия

**MCP Coop: Agentic Factory - AI Workflows & Harness Wizard** распространяется под лицензией **[MCP Coop Source-Available & Free Use License](LICENSE.md)** *(на английском языке)*:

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
