# 03 · Harness Wizard и живая экосистема MCP

<p align="left">
  <a href="../en/03-harness-and-mcp.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · **3. Harness и MCP** · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Настройка правил, навыков, хуков и серверов Model Context Protocol (MCP) обычно требует ручного редактирования разрозненных JSON-конфигов. **Harness Wizard** автоматически обнаруживает `Global` и `Local` ресурсы в реальном времени через `EngineRuntime/Harness`, загружает системные шаблоны из `SystemHarness` (`Bundle.module`) и запускает инкапсулированный `EngineRuntime/MCP` (`internal import MCP`) с хранением секретов в `PlatformServices`.

---

## 🪄 Обнаружение оснастки, компиляция промптов и MCP

```mermaid
flowchart LR
    subgraph Sources["Двухконтурное обнаружение и SystemHarness"]
        G["Global (~/.mcp-coop/ и ~/.agents/)"]
        L["Local (.agents/, .claude/, .mcp.json) — под защитой Trust Gate"]
        B["SystemHarness (Bundle.module типизированный загрузчик, 0 fatalError)"]
    end

    subgraph Wizard["FeatureOrchestration (Harness и Pipeline) + EngineRuntime/Harness"]
        T["Интерактивный биндинг плиток (✓ ↔ +) и ролевые оверрайды"]
        P["Режимо-зависимый компилятор промптов (Loop vs Graph)"]
    end

    subgraph MCPRuntime["EngineRuntime/MCP (internal import MCP, swift-sdk 0.12.1)"]
        STD["Stdio-сервер в потоковом канале EngineSandbox/Seatbelt"]
        HTTP["Streamable HTTP + OAuth 2.1 (PKCE S256) + MacOSKeychainService"]
        PD["Progressive Disclosure — Eager (≤ 20) vs Lazy-мост"]
    end

    Sources --> Wizard
    Wizard --> P
    Wizard --> MCPRuntime
```

---

## 🧩 Четыре столпа Harness Wizard

| Элемент оснастки | Источники и форматы | Поведение в UI и рантайме |
| :--- | :--- | :--- |
| **`[RULE]` Инженерные правила** | `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` в контурах Global и Local | Разбирается в `EngineRuntime/Harness` с оглавлением и оценкой токенов; переключается одним кликом в `FeatureOrchestration → Harness`. |
| **`[SKILL]` AAIF-навыки** | Пакеты `SKILL.md` (стандарт `agentskills.io` + папки `scripts/` и `references/`) | Поддерживает `user-invocable`, `disable-model-invocation` и `argument-hint`; мгновенно синхронизируется с палитрой `/` и `<available_skills>`. |
| **`Hooks` События жизненного цикла** | Встроенные Swift-хуки + `hooks.json` (`SessionStart`, `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`) | Внешние скрипты требуют совпадения доверенного **`SHA-256`-слепка** перед запуском в `EngineSandbox/Seatbelt`; `PreToolUse` может блокировать опасные вызовы. |
| **`MCP` Коннекторы** | `mcp_config.json`, `.mcp.json` и каталог пресетов (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`) | Живые статусы (`Connected`, `Auth Required`, `Error`) в `FeatureSettings` / `FeatureOrchestration`, поповер авторизации и импорт через `+ Add Context → Connectors`. |

---

## 🔌 Инкапсулированная архитектура MCP (`EngineRuntime/MCP`)

- **Строгая изоляция SDK (`internal import MCP`)**: Пакет `mcp-swift-sdk` (`0.12.1`) импортируется исключительно внутри `EngineRuntime/MCP` через `internal import MCP` — типы SDK не утекают в `Domain`, `PresentationState` и `Feature*`.
- **Песочница для `Stdio` и Keychain для `HTTP`**:
  - Локальные `Stdio`-серверы работают через двунаправленный POSIX-канал под `EngineSandbox/Seatbelt` (`/usr/bin/sandbox-exec`) с доступом строго в пределах `MCP Roots` и жёстким запретом на `~/.ssh`, `~/.aws`, `.git/hooks`, `.agents` и `.env*`.
  - Удалённые `Streamable HTTP`-коннекторы используют `OAuth 2.1 + PKCE (S256)` и `PlatformServices.MacOSKeychainService` (ноль секретов в открытом виде в JSON).
- **Когнитивная маршрутизация по `ToolAnnotations`**:
  - В режиме `Graph Engineering` узел `[THK]` получает прямой доступ только к read-only инструментам MCP (`readOnlyHint == true`), `[DEC]` полностью изолирован от инструментов, а мутирующие вызовы направляются в `[EXC]` или в баннер подтверждения через `ModalRouter` (`Allow Once`, `Sign In`, `Deny`).
- **Умное прогрессивное раскрытие (`Eager <= 20` vs `Lazy`)**:
  - При `<= 20` активных MCP-инструментах подключаются полные JSON-схемы (`Eager`). Свыше `20` компилятор переходит на компактный XML-каталог `<available_mcp_tools>` и единый мост `call_mcp_tool`.
- **Автосинхронизация `MCP Roots`**: Переключение сессии между `Scratch`, `Project` и `Git Worktree` автоматически обновляет `roots/list` и рассылает `notifications/roots/list_changed`.

---

## 📚 Типизированный `SystemHarness` (`Bundle.module`) и безопасный `/learn`

- **Типизированный загрузчик `SystemHarness` (ноль `fatalError`)**: Все системные инструкции оркестратора и субагентов, регламенты `Loop`/`Graph`, правила инструментов и шаблоны слэш-команд лежат в `SystemHarness/Resources/Dataset/` и загружаются через `Bundle.module` с типизированными ошибками — без `Bundle.main`, `fatalError` и многострочных промптов в Swift.
- **Zero-Trust сохранение опыта через `/learn`**: Агенты не имеют прав записи в `.agents/` и `~/.mcp-coop/config/`. Команда `/learn` формирует `<harness_learn_proposal>`, который пользователь проверяет в баннере (`Local` или `Global`) и сохраняет атомарно силами хоста с мгновенным обновлением `Harness` и палитры `/`.

---

<p align="left">
  ← <a href="02-ai-workflows-and-squad.md">02. AI Workflows и Сквад</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="04-context-caching-and-telemetry.md">04. Граф контекста, 5-контурный кэш и телеметрия →</a>
</p>
