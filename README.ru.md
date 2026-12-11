# MCP COOP — Нативная macOS-среда агентной разработки и оркестратор оснастки (Harness)

<p align="left">
  <a href="README.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

<p align="left">
  <img src="https://img.shields.io/badge/Platform-macOS_26.0%2B-111111?style=flat-square&logo=apple" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/Swift-6.4_Strict_Memory_Safety-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.4 Strict Memory Safety" />
  <img src="https://img.shields.io/badge/Architecture-18_SPM_Targets_%2B_10_Test_Targets-0A84FF?style=flat-square" alt="18 SPM Targets + 10 Test Targets" />
  <img src="https://img.shields.io/badge/MCP-OAuth_2.1_%2B_Sandboxed_Stdio-00A67E?style=flat-square" alt="MCP Ecosystem" />
  <img src="https://img.shields.io/badge/Sandbox-Seatbelt_%2B_Linux_Micro--VM-D97706?style=flat-square" alt="Zero-Trust Sandbox" />
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/License-Source--Available_(Free_Use)-8B5CF6?style=flat-square" alt="Source-Available License" /></a>
</p>

> **Официальная документация:** **[Главная документации](docs/ru/index.md)** · [01. Рабочая область](docs/ru/01-workspace/workbench-and-themes.md) · [02. Агенты и оркестрация](docs/ru/02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness и MCP](docs/ru/03-harness-and-mcp/harness-control-deck.md) · [04. Контекст, телеметрия и оценки](docs/ru/04-context-and-telemetry/context-graph-mission-map.md) · [05. Безопасность и песочницы](docs/ru/05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Настройки и справочник](docs/ru/06-settings-and-reference/unified-settings.md) · [07. Разработчикам](docs/ru/07-developers/architecture-and-building.md)

---

**MCP COOP** — это нативная среда агентной разработки и декларативный оркестратор оснастки (Harness) для **macOS 26.0+**, созданная на **Swift 6.4** со строгой безопасностью памяти `.strictMemorySafety()` (`SE-0458`). Она объединяет мультиагентное программирование, живые MCP-коннекторы, архитектурные контекстные графы, проверку готовности моделей и регрессионные оценки, а также изоляцию на уровне ядра в едином быстром рабочем пространстве для macOS.

> [!IMPORTANT]
> **Почему MCP COOP?** Большинство AI-оболочек сводят любую задачу к одному непрозрачному окну чата, рассеивают правила по скрытым конфигурационным файлам, сжигают токены на повторном чтении одних и тех же файлов и выполняют shell-команды с полными правами вашего пользователя. **MCP COOP** превращает AI-инженерию в прозрачный, защищённый и оптимизированный по кэшу процесс — объединяя **4-слотовый модульный Workbench**, **два когнитивных режима (`Loop` и `Graph`) с 11-ролевым рекурсивным деревом агентов и 7 детерминированными воркфлоу**, **5-ленточную панель управления Harness и MCP**, **12-контурный самовалидируемый контекстный граф**, **проверку готовности моделей и Golden Dataset Evals**, а также **двухуровневую песочницу Zero-Trust**.

---

## 🧭 Обзор платформы

```mermaid
flowchart TB
    subgraph Workspace["Нативный воркбенч macOS 26 (Liquid Glass и 24-слотовая ThemePalette)"]
        UI["4-слотовый WorkbenchShell: Проекты · Conveyor Chat и Orchestration Deck · Composer и Терминал · Source Control и Диагностика"]
    end

    subgraph Intelligence["Когнитивная оркестрация, контекст и качество"]
        WF["Режимы Loop и Graph (Thinking ⇄ Decision → Execution) + 11-ролевое дерево агентов и 7 воркфлоу (передачи #H-N)"]
        HR["Панель управления Harness (Rules, Skills, Hooks, MCP, Усвоенные правила) + 5-контурный KV-кэш"]
        CG["Карта миссии Context Graph (Visual Steering · Opt-In Drift Routine) · 3-зонная телеметрия · Quick A/B Guard и Golden Evals"]
    end

    subgraph Security["Zero-Trust исполнение и границы ОС"]
        SBX["Tier 1 Seatbelt SBPL · Tier 2 Linux Micro-VM · APFS Shadow Dry-Run · Anti-SSRF прокси · Zero-Secret Gateway · Split-Horizon браузер"]
    end

    Workspace --> Intelligence --> Security
```

---

## 📚 Официальная документация продукта

Начните с **[Главной документации](docs/ru/index.md)** или перейдите напрямую к интересующему разделу:

| Раздел | Фокус | Входящие руководства |
| :-: | :--- | :--- |
| **01** | **[Рабочая область и нативный UI](docs/ru/01-workspace/workbench-and-themes.md)** | [Воркбенч и темы](docs/ru/01-workspace/workbench-and-themes.md) · [Conveyor Chat](docs/ru/01-workspace/conveyor-chat.md) · [Slash-команды и `@`-упоминания](docs/ru/01-workspace/slash-commands-and-mentions.md) · [Терминал, диффы и диагностика](docs/ru/01-workspace/terminal-diff-and-diagnostics.md) |
| **02** | **[Агенты и оркестрация](docs/ru/02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md)** | [Когнитивный движок (`Loop` против `Graph`)](docs/ru/02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [Пайплайн, роли и воркфлоу](docs/ru/02-agents-and-orchestration/pipeline-and-subagents.md) · [Защищённый живой браузер](docs/ru/02-agents-and-orchestration/live-browser.md) |
| **03** | **[Экосистема Harness и MCP](docs/ru/03-harness-and-mcp/harness-control-deck.md)** | [5-ленточная панель управления Harness](docs/ru/03-harness-and-mcp/harness-control-deck.md) · [MCP-коннекторы и OAuth 2.1](docs/ru/03-harness-and-mcp/mcp-connectors.md) |
| **04** | **[Контекст, телеметрия и оценки](docs/ru/04-context-and-telemetry/context-graph-mission-map.md)** | [Карта миссии Context Graph](docs/ru/04-context-and-telemetry/context-graph-mission-map.md) · [Кэширование, квоты и телеметрия](docs/ru/04-context-and-telemetry/caching-quotas-and-telemetry.md) · [Проверка моделей и оценки (Evals)](docs/ru/04-context-and-telemetry/model-readiness-and-evals.md) |
| **05** | **[Безопасность и песочницы](docs/ru/05-security-and-sandboxes/zero-trust-and-seatbelt.md)** | [Zero-Trust и Seatbelt](docs/ru/05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [Linux Micro-VM и Shadow Dry-Run](docs/ru/05-security-and-sandboxes/microvm-and-shadow-dry-run.md) · [Аудит и локальное хранилище](docs/ru/05-security-and-sandboxes/audit-and-storage.md) |
| **06** | **[Настройки и справочник](docs/ru/06-settings-and-reference/unified-settings.md)** | [Справочник единых настроек](docs/ru/06-settings-and-reference/unified-settings.md) · [Горячие клавиши и FAQ](docs/ru/06-settings-and-reference/keyboard-shortcuts-and-faq.md) |
| **07** | **[Разработчикам](docs/ru/07-developers/architecture-and-building.md)** | [Архитектура, сборка и верификация](docs/ru/07-developers/architecture-and-building.md) |

---

## 🏗️ Высокоуровневая структура проекта

Подробные архитектурные инварианты, правила изоляции акторов и графы модульных зависимостей приведены в авторитетном руководстве по инженерии **[spec/ARCHITECTURE.md](spec/ARCHITECTURE.md)**.

```text
├── App/                        # Тонкая оболочка входа macOS 26 (MCP COOP.app)
├── Packages/AgenticFactoryKit/ # Модульный SPM-пакет Swift 6.4 (17 библиотечных целей + EvalCLI + 10 хостлесс тест-таргетов)
├── UITests/                    # Набор XCUITest для проверки accessibility-идентификаторов
├── docs/                       # Двуязычная иерархическая документация продукта (docs/en/* и docs/ru/*)
├── spec/ARCHITECTURE.md        # Авторитетное руководство по инженерии и архитектуре
├── .context/                   # 12-контурный самовалидируемый граф знаний
├── scripts/                    # Автоматизация разработки, статический аудит и синхронизация контекста
└── Makefile                    # prep, format, audit, deadcode, verify, eval, ui-test, ship, ship-open
```

---

## 🚀 Быстрый старт

1. **Предварительные требования:** **macOS 26.0+** (рекомендуется Apple Silicon для опционального выполнения в Tier-2 Linux Micro-VM) и **Xcode** со **Swift 6.4**.
2. **Сборка и запуск:**
   - Откройте `agentic-factory.xcodeproj` в Xcode, выберите схему **`AgenticFactoryApp`** и нажмите `⌘R`.
   - Или запустите полный 6-контурный шлюз верификации и установите Release-приложение в `/Applications/MCP COOP.app`:
     ```bash
     make ship-open
     ```
3. **Настройка моделей и коннекторов:**
   - Нажмите `⌘,` для перехода в **Настройки → Модели** и подключите `OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek` или локальные OpenAI-совместимые эндпоинты — API-ключи хранятся исключительно в **macOS Keychain**, а встроенные **пробы готовности моделей** проверяют возможности модели прямо при сохранении.
   - Откройте **Настройки → Коннекторы**, чтобы включить готовые пресеты (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`) или добавить собственные MCP-серверы `Stdio` / `Streamable HTTP`.
4. **Запуск первого структурированного воркфлоу:**
   - Введите **`/grill-me`**, чтобы уточнить требования вопрос за вопросом в режиме Read-Only, затем **`/plan`**, чтобы сформировать структурированный план реализации с кнопкой запуска **Proceed** в 1 клик. Используйте **`@`**, чтобы прикрепить точные файлы, символы Swift, git diff или узлы архитектурного графа, либо вставьте до **3 скриншотов** через **`⌘V`**.
5. **Безопасная проверка перед сдачей и PR:**
   - Изучайте изменения Git во вкладке **Изменения** правого сайдбара, откройте мультифайловый **Diff Viewer** (с атрибуцией хэндоффов `#H-N`, поповером затронутых модулей/контрактов `.context/` и 1-клик **Отклонить и пояснить** прямо в композер) или запустите 2 параллельных изолированных кандидата в режиме **Speculative Arena / Race (`Race 2x` / `/race`)** на мгновенных клонах **APFS Shadow Dry-Run**.
   - Контрибьюторам: запускайте `make verify` перед открытием Pull Request (и опционально `make eval` для headless-оценки регрессий моделей).

---

## 🤝 Сообщество и участие в разработке

Мы рады инженерам, исследователям AI и разработчикам под macOS, желающим развивать **MCP COOP** вместе с нами — будь то совершенствование когнитивных процессов, создание новых навыков Harness и MCP-коннекторов, ужесточение политик песочницы или улучшение нативной эргономики macOS.

- **Руководство для контрибьюторов:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Политика безопасности:** [SECURITY.md](SECURITY.md)
- **Кодекс поведения:** [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- **Ведущий разработчик:** **[Виталий Шпаковский](https://shpakowski.github.io/)**

---

## 📄 Лицензия

**MCP COOP** распространяется под лицензией **[MCP Coop Source-Available & Free Use License](LICENSE.md)**:

- **Бесплатное использование и открытый код:** Бесплатная загрузка, локальная сборка, запуск и аудит каждой строки исходного кода.
- **Приветствуется вклад в upstream:** Форки разрешены исключительно для отправки Pull Request обратно в этот официальный репозиторий.
- **Запрет несанкционированного повторного использования:** Копирование, модификация для внешнего использования, распространение отдельных форков или переиспользование кода/промптов в сторонних проектах запрещены.

Copyright (c) 2026 **MCP Coop** · Ведущий разработчик: **[Виталий Шпаковский](https://shpakowski.github.io/)**

---

<p align="right">
  <strong>Перейти к полной документации →</strong> <a href="docs/ru/index.md">Главная документации MCP COOP →</a>
</p>
