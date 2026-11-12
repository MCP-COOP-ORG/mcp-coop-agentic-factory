# 06 · Чистая архитектура, хранение данных и верификация

<p align="left">
  <a href="../en/06-architecture-and-testing.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · [3. Harness и MCP](03-harness-and-mcp.md) · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · **6. Архитектура и Тесты**

---

> [!IMPORTANT]
> **Проблема → Решение:** Быстро растущие AI-продукты легко скатываются в монолитные God-файлы, захардкоженные константы и нестабильное UI-состояние. **Agentic Factory** опирается на **строгие внутренние зависимости Clean Architecture**, **акторную конкурентность Swift 6**, **100% политику Zero-Magic**, **отказоустойчивый `JSONL` Event Sourcing** и **95+ автоматизированных тестовых наборов `Swift Testing` и `XCUITest`**.

---

## 🏗️ Граф зависимостей архитектурных слоёв

```mermaid
flowchart BT
    Domain["Слой Domain — Чистые Foundation Sendable-сущности, Value-объекты и Контракты"]
    SH["SystemHarness — Встроенный датасет Markdown/JSON и декларативные графы сквада"]
    Core["Слой Core — Актор AgentKernel, Sandbox/Micro-VM, MCP, LLM-кодеки, Theme и L10n"]
    Features["Слой Features — Изолированные @MainActor @Observable UI-модули (MVVM-C)"]
    AppShell["AppShell — Жизненный цикл окна, Root Split-композиция и мост меню-команд"]
    Tests["Верификация — 85+ unit/интеграционных наборов Swift Testing + 11 наборов XCUITest"]

    SH --> Domain
    Core --> Domain
    Core --> SH
    Features --> Domain
    Features --> Core
    AppShell --> Features
    AppShell --> Core
    Tests -.->|"Верифицирует"| Core & SH & Features
```

---

## 📐 Фундаментальные инженерные инварианты

1. **Строгая изоляция слоёв и чистота `Domain`**:
   - Модуль `Domain/` импортирует **только `Foundation`** — ни одной зависимости от `SwiftUI`, `AppKit`, `WebKit` или слоёв хранения.
   - Соседние модули в `Features/` никогда не импортируют друг друга напрямую; межколоночное взаимодействие идёт строго через протоколы `Domain`, общие примитивы `Core` и модульные расширения `WorkspaceRuntimeCoordinator+Feature` (`SRP`, никаких God-файлов).
2. **Абсолютная политика `Zero-Magic`**:
   - В представлениях запрещены сырые цвета, «магические» отступы, строковые имена SF Symbols и нелокализованный текст. Все константы централизованы в типизированных реестрах `Core`: `ThemePalette`, `ThemeDimensions`, `ThemeTypography`, `AppSymbols`, `AppAnimations`, `AppShortcuts`, `AppStrings` (`Localizable.xcstrings`) и `AppAccessibilityIDs`.
3. **Строгая конкурентность Swift 6**:
   - Фоновое исполнение изолировано внутри reentrancy-safe актора `AgentKernel` и шины `AgentEventBus` на базе `Synchronization.Mutex`, детерминированно синхронизируясь с `@MainActor @Observable` моделями представления.

---

## 💾 Локальная топология хранения (`~/.mcp-coop/`)

Все рабочие данные прозрачны, устойчивы к сбоям и хранятся локально, тогда как все ключи и токены изолированы в системном **macOS Keychain**:

```text
~/.mcp-coop/
├── config/
│   ├── models.json                  # Каталог LLM-моделей и цепочки модулей (API-ключи — в macOS Keychain)
│   ├── agents.json                  # AAIF-манифесты агентов и привязанные идентификаторы Harness
│   ├── mcp_config.json              # Метаданные глобальных MCP-серверов (секреты — в Keychain)
│   └── projects/<ProjectID>.json    # Канонические пути проектов, статус Workspace Trust и домены
├── sessions/<SessionUUID>/
│   ├── manifest.json                # Снапшот состояния Workspace/Inspector, режимов и цепочек моделей
│   ├── events-<agentCode>.jsonl     # Append-only журнал событий каждого агента ([MA], [SA-1..4])
│   ├── blobs/<sha256>.blob          # Контентно-адресуемое хранилище для выводов > 64 КБ
│   ├── telemetry-<agentCode>.jsonl  # Сессионная OTel GenAI телеметрия шагов и 5 контуров кэша
│   └── artifacts/                   # Карантин файлов (папки 0o700 / неисполняемые файлы 0o600 <= 10 МБ)
├── sandbox/
│   ├── scratch/<SessionUUID>/       # Изолированные 0o700 директории автономных Scratch-сессий
│   ├── worktrees/                   # Изолированные чекауты git worktree и APFS clonefile-снапшоты
│   └── vm/                          # Загружаемые по требованию и проверенные по SHA-256 образы Linux Micro-VM
└── telemetry/
    └── token-ledger.jsonl           # Глобальный межпроектный аналитический OTel GenAI леджер
```

---

## ✅ Зеркальная система верификации (`Swift Testing` + `XCUITest`)

| Уровень тестирования | Охват и методология |
| :--- | :--- |
| **Интеграционные тесты песочниц и Git (`Core/Sandbox`)** | Реальные временные директории, блокировка симлинк-побегов, проверка правил `sandbox-exec` (Mach-allowlist и запрет ключей хоста), `git worktree` и `Darwin.clonefile` Shadow Dry-Run, AST-анализатор риска команд, анти-SSRF прокси и пул Micro-VM. |
| **Ядро рантайма, Граф, Кэш и MCP (`Core/Runtime`)** | Инициализация и восстановление `AgentKernel`, машины состояний `Loop` и `[THK] ⇄ [DEC] → [EXC]`, оба диалекта `Decisions API` (`Short-Circuit` и `Foreman`), параллельный запуск субагентов, 5-контурный кэш, сканер AST и 4-контурный валидатор `.context/`, палитры `/` и `@`, а также `MCPSessionPool`. |
| **ViewModels и сквозные UI-тесты (`Features` и `UITests`)** | Детерминированные `@MainActor`-тесты всех ViewModel и **11 сквозных наборов `XCUITest`**, обращающихся к элементам исключительно через `UITestTokens` (зеркало `AppAccessibilityIDs`) без зависимости от выбранного языка интерфейса. |

---

<p align="left">
  ← <a href="05-security-and-sandboxes.md">05. Zero-Trust безопасность и песочницы</a> &nbsp;|&nbsp; <strong>К началу презентации:</strong> <a href="../../README.ru.md">Обзор ↺</a>
</p>
