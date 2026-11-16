# 02 · AI Workflows, Когнитивный Граф и Резидентный Сквад

<p align="left">
  <a href="../en/02-ai-workflows-and-squad.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · **2. AI Workflows и Сквад** · [3. Harness и MCP](03-harness-and-mcp.md) · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Линейный цикл ReAct засоряет окно рассуждений сырыми логами компиляции и додумывает неоднозначные требования. **MCP COOP** реализует **два инженерных режима (`Loop` и `Graph`)** внутри `EngineRuntime`, **безгенеративный арбитраж System One `Decisions API` (`0` выходных токенов)**, **декларативный сквад `SystemHarness`** и **реактивный мост `PresentationState`** (`ChatSessionStore`, `PromptComposerStore`, `OrchestrationStore`).

---

## 🧠 Когнитивный Граф Состояний и связка модулей

```mermaid
flowchart TD
    UI["FeatureChat и FeatureOrchestration (@MainActor)"] -->|"Читают @Observable"| PS["PresentationState — ChatSessionStore · PromptComposerStore · OrchestrationStore"]
    PS -->|"Domain ActionPorts"| ER["EngineRuntime/Kernel — Актор AgentKernel"]

    ER --> THK["EngineRuntime/Execution — [THK] Узел мышления (Контекст и Диалог)"]
    THK <-->|"consult_decision (EngineRuntime/LLM)"| DEC["[DEC] System One Decisions API — 0 выходных токенов"]
    DEC -->|"Низкая уверенность + Вопрос"| ShortCircuit["Short-Circuit эскалация → Карточка в чате / модалке"]

    THK -->|"delegate_execution"| EXC["EngineRuntime/Execution — [EXC] Автономный цикл кодинга"]
    EXC -->|"2+ ошибок подряд"| Foreman["[DEC] Foreman Gate — Продолжить или Сбросить план"]
    Foreman -->|"ARCHITECTURAL_BLOCKER"| THK

    ER -->|"SystemHarness (Bundle.module) + withTaskGroup"| SQ["Резидентный сквад: [SA-1] Explorer · [SA-2] Implementer · [SA-3] Reviewer · [SA-4] Browser"]
```

---

## ⚙️ Инженерные режимы и System One `Decisions API`

| Механизм | Модуль и принцип работы | Архитектурный выигрыш |
| :--- | :--- | :--- |
| **`Loop Engineering` (`.loop`)** | `EngineRuntime/Execution/Runners/AgentReActLoopRunner` направляет шаг 1 в `[THK]`, а шаги `2..N` — в `[EXC]` с поддержкой `consult_decision` и защиты от зацикливания `Foreman`. | Минимальная задержка для локальных и прямолинейных задач. |
| **`Graph Engineering` (`.graph`)** | `EngineRuntime/Execution/Runners/AgentCognitiveGraphRunner` ведёт изолированные ветки `.thinking` и `.execution`. Прямые `write_file` и `run_command` в `[THK]` заблокированы при активном `[EXC]`. | Узел `[THK]` остаётся чистым для проектирования, а черновые правки и ошибки сборки остаются внутри `[EXC]`. |
| **System One `Decisions API` (`[DEC]`)** | `EngineRuntime/LLM` выполняет stateless-запросы к Google Gemini (`/v1beta/decisions`) и OpenRouter (`/api/alpha/decisions`) с примитивами `noul`, `choice`, `score` и **`0` выходных токенов**. Слот `[DEC]` строго изолирован от генеративных `Default`-моделей. | Мгновенный вероятностный выбор, **Short-Circuit эскалация**, контекстно-независимый **классификатор безопасности команд** и сторож регрессий **Foreman**. |

---

## 👥 Декларативный резидентный сквад (`[MA]` + `[SA-1..4]`)

Загружается из `SystemHarness` (`Bundle.module` в `Resources/Dataset/`) — **ноль захардкоженных ролей** в Swift-коде:

| Агент | Роль и жизненный цикл | Доступные инструменты и MCP | Изоляция и память |
| :--- | :--- | :--- | :--- |
| **`[MA]` Orchestrator** | Ведущий координатор сессии (`indentationLevel: 0`) | Полная оркестрация, `delegate_subagent`, активные `Rules` / `Skills` / `Hooks` / `MCP` | Полная карта `<context_graph_index>` и единый таймлайн (`ChatSessionStore`) |
| **`[SA-1]` Explorer** | `Sleeping → Working → Standby → Stopped` | `read_file`, `search_codebase`, `query_context`; MCP `read_only` | `filesystemWriteAllowed = false`, целевой срез `.context/` (`depth <= 1`) |
| **`[SA-2]` Implementer** | Параллельный или поэтапный разработчик | Все 6 инструментов кодинга (`write_file`, `edit_file`, `run_command` и др.); MCP `inherited` | Общий `Project` / `Worktree`; правки привязаны к чекпоинту `Undo` родительского хода `[MA]` |
| **`[SA-3]` Reviewer** | Инженер верификации и ревью | `read_file`, `search_codebase`, `query_context`, `run_command`; MCP `read_only` | Read-only корень проекта на уровне XNU Seatbelt + запись компилятора в `/tmp` |
| **`[SA-4]` Browser** | Изолированный веб- и preview-агент | `browser_navigate`, `browser_snapshot`, `browser_act`, `browser_screenshot` | `filesystemWriteAllowed = false`, `mcpAccessPolicy = "none"`, эфемерный `WKWebView` |

> [!TIP]
> **Тёплая `Standby`-память и KV-кэш:** Субагенты хранят собственную ленту `events-SA-N.jsonl` и горячий серверный KV-префикс между вызовами (`reset_context: false`), возвращая `[MA]` компактный ~30-токенный паспорт `<subagent_memory_footprint>` со списком уже прочитанных файлов и узлов графа.

---

## ⌨️ Слэш-команды `/` и 7 контуров `@`-упоминаний

- **Встроенные `[SYS]` и AAIF `[SKILL]` слэш-команды (`/`)** (через `PromptComposerStore` и `EngineRuntime/Harness`):
  - `/plan` — липкий режим `Read-Only`, формирующий карантинный `.plan`-артефакт с кнопкой **«Реализовать план» (`Proceed`)** в один клик.
  - `/grill-me` — пошаговое архитектурное интервью в `Read-Only` с интерактивными карточками выбора `<grill_me_question>` (строго `1` вопрос за ход).
  - `/goal` — расширенный бюджет итераций для автономной реализации, запуска проверок и синхронизации `.context/`.
  - `/compact` — семантическая суммаризация истории с `JSONL`-чекпоинтом и сохранением визуальной прокрутки выше разделителя `Context Compacted`.
  - `/learn` — извлечение уроков сессии в `<harness_learn_proposal>` с сохранением в `Local` или `Global` по подтверждению пользователя.
  - `/<skill-slug>` — вызов подключённых `SKILL.md` пакетов с подстановкой `$ARGUMENTS`.
- **Нативные `@`-упоминания по 7 контурам фабрики (`@`)**:
  - Нечёткий поиск по **`[FILE]` / `[DIR]`**, **`[SYM]`** (срезы Swift AST с `#L`), **`[CTX]`** (узлы `.context/`), **`[GIT]`** (`@git:diff`, `@git:<sha>`), **`[AGENT]`** (`@explorer`, `@implementer`, `@reviewer`), **`[ART]`** и ресурсам **`[MCP]`**.
  - Двусторонняя синхронизация `@токенов` с чипами в `PromptComposerStore`, прогрессивная инъекция и доставка `<mentioned_context>` в хвосте сообщения со **100% сохранением серверного KV-кэша**.

---

<p align="left">
  ← <a href="01-workspace-and-ui.md">01. Рабочая среда и нативный UI</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="03-harness-and-mcp.md">03. Harness Wizard и экосистема MCP →</a>
</p>
