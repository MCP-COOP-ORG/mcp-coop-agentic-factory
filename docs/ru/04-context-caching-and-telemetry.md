# 04 · Граф контекста, 5-контурный кэш и телеметрия

<p align="left">
  <a href="../en/04-context-caching-and-telemetry.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · [3. Harness и MCP](03-harness-and-mcp.md) · **4. Контекст и Кэш** · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Агенты, исследующие проект слепым перебором `grep`, тратят десятки тысяч лишних токенов и сбрасывают серверный KV-кэш. **MCP COOP** выносит анализ кода и графа в автономный таргет **`EngineContext`** (`< 15 мс` Swift AST + `Bundle.module` детектор стека), соединяет его с **`EngineRuntime/Caching`** (5 контуров) и **`EngineSandbox/Persistence`** (`JSONLTelemetryStore`), а аналитику выводит во вкладках **`FeatureOrchestration` (`Context` и `Telemetry`)**.

---

## 🕸️ Конвейер знаний и 5-контурной экономии токенов

```mermaid
flowchart TD
    subgraph GoT["Автономный таргет EngineContext (nonisolated)"]
        IDX["GraphScanner/ — index.md + узлы mod-* / con-* / dec-* и 4-контурный валидатор"]
        AST["SwiftAST/ — Лексический сканер без зависимостей (до 15 мс, якоря #L)"]
        STK["TechStack/ (сигнатуры через Bundle.module) + ObsidianBridge/"]
    end

    subgraph Cache["EngineRuntime/Caching — 5-контурный движок KV-кэша"]
        C1["#1 Серверный Prefix KV-пиннинг (окно 5 мин + context_graph_delta)"]
        C2["#2 Изоляция когнитивных веток ([THK] vs [EXC] и Сквад)"]
        C3["#3 Прогрессивное раскрытие (context_graph_index и Lazy MCP)"]
        C4["#4 Детерминированный SHA-256 Read-кэш (read_file и query_context)"]
        C5["#5 Cache-Aware компактификация старых наблюдений"]
    end

    subgraph Audit["Телеметрия и защита от Rate-Limit"]
        UI["FeatureOrchestration → Context и Telemetry ([SUM] → [TURN] → [THK/DEC/EXC])"]
        OTEL["EngineSandbox/Persistence — JSONLTelemetryStore (Сессия + token-ledger.jsonl)"]
        RL["EngineRuntime/LLM — 3-контурный Rate-Limit Mode (TPM, пейсинг и ротация 429)"]
    end

    GoT --> Cache --> Audit
```

---

## 🗺️ Автономный `EngineContext` и граф `.context/` (`SCHEMA.md` v2)

- **`EngineContext/GraphScanner`**: Структурирует знания в вершины `[INDEX]` (`index.md`), `[MOD]` (модули), `[CON]` (SDD-контракты), `[DEC]` (журналы решений) и `[DOM]` (доменные сущности) по корням (`.context`, `.mcp-coop/context`, `.agents/context`, `docs/context`, `context`), проверяя `missingSourceFile`, `brokenRelation`, `untrackedProjectFile` и `indexDrift` после каждой правки или `Undo`.
- **`EngineContext/SwiftAST` (`< 15 мс`)**: Лексическая машина состояний без внешних зависимостей извлекает `struct`, `class`, `actor`, `enum`, `protocol`, `extension` и `func` с точными номерами строк `#L` через `query_context(node_id, depth, include_ast)`.
- **`EngineContext/TechStack` и `ObsidianBridge`**: Определяет стек проекта по `tech-stack-signatures.json` через `Bundle.module`, синхронизирует `.context/.obsidian/graph.json` (`Open in Obsidian`) и поддерживает переключатель **`Context Graph Mode` (`Enabled` / `Disabled`)** в `FeatureSettings`.

---

## ⚡ 5-контурная архитектура кэширования (`EngineRuntime/Caching`)

| Контур | Механизм | Как достигается экономия токенов и задержки |
| :--- | :--- | :--- |
| **#1 · Серверный Prefix KV-кэш** | Каноническая сериализация `.sortedKeys` и сортировка инструментов; `ephemeral` для Anthropic, `prompt_cache_key` для OpenAI, блочный кэш OpenRouter; **5-минутный (`300s`) пиннинг промпта**. | Пока окно горячее, `pinnedSystemPrompt` заморожен побайтово; изменения `.context/` передаются компактным `<context_graph_delta>` в хвосте сообщения без сброса серверного KV-префикса. |
| **#2 · Изоляция веток памяти** | Независимые окна диалога для `.thinking`, `.execution` и каждого субагента (`SA-1..4`). | Сырые выводы сборки и длинные трассы поиска не попадают в контекст узла `[THK]`. |
| **#3 · Прогрессивное раскрытие** | Лёгкая XML-карта `<context_graph_index>` + точечный `query_context` + ленивый мост MCP при `> 20` инструментах. | Исключает загрузку всех `.md` и JSON-схем на первом шаге; плитки `FeatureOrchestration → Context` показывают вес `Direct .md` против `Graph Slice`. |
| **#4 · `SHA-256` Read-кэш** | Дедупликация повторных вызовов `read_file`, `query_context` и предзагруженных `@`-упоминаний по хэшу с автосбросом при записи/откате. | Заменяет неизменившийся повторный вывод однострочной заглушкой `[Cached unchanged (sha256: ...)]`. |
| **#5 · Cache-Aware компактификация** | Детерминированная маскировка старых `tool_result` (`>= 1 200` символов) с защитой последних `6` сообщений и `100%` парности `tool_use ↔ tool_result`. | Запускается **только** когда 5-минутный серверный кэш остыл либо ветка превысила `96 000` токенов — не ломая горячий кэш преждевременно. |

---

## 📊 Сквозная телеметрия (`JSONLTelemetryStore`) и `Rate-Limit Mode`

- **Дерево `FeatureOrchestration → Telemetry`**: Строит иерархию `[SUM]` (Итог сессии) → `[TURN]` (Ход промпта) → `[THK]` / `[DEC]` / `[EXC]` (Шаги LLM) с 4 чипами (`In`, `Cached %`, `Out`, `Время / Модель · Tools`) и паспортом `i` (`TTFT`, `tok/s`, `Reasoning Tokens`, `Локально сэкономлено (Контуры #2–#5)`).
- **Двойная запись OTel GenAI `JSONL` (`EngineSandbox/Persistence`)**: `JSONLTelemetryStore` нормализует метрики провайдеров в `snake_case`-записи и пишет их в сессионный `telemetry-<agentCode>.jsonl` (с откатом по `Undo`) и глобальный `~/.mcp-coop/telemetry/token-ledger.jsonl` для анализа в `DuckDB`, `Polars` или `Pandas`.
- **Единый режим `Rate-Limited`**: Переключение в `Settings → Models` активирует бюджет компактификации `8 000` токенов, 60-секундное скользящее окно пейсинга `RPM`/`TPM` и ротацию цепочки моделей с ожиданием кулдауна при `429`.

---

<p align="left">
  ← <a href="03-harness-and-mcp.md">03. Harness Wizard и MCP</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="05-security-and-sandboxes.md">05. Zero-Trust безопасность и песочницы →</a>
</p>
