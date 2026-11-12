# 03 · Harness Wizard и живая экосистема MCP

<p align="left">
  <a href="../en/03-harness-and-mcp.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · **3. Harness и MCP** · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Настройка правил, навыков, хуков и серверов Model Context Protocol (MCP) обычно требует ручного редактирования разрозненных JSON-конфигов и перезапуска среды. **Harness Wizard** автоматически находит `Global` и `Local` ресурсы в реальном времени, интерактивно привязывает их к `Pipeline` каждого агента и исполняет официальный протокол `MCP` внутри песочницы Seatbelt с `OAuth 2.1 + PKCE` и защитой секретов в Keychain.

---

## 🪄 Обнаружение оснастки, компиляция промптов и MCP

```mermaid
flowchart LR
    subgraph Sources["Двухконтурное обнаружение и системный датасет"]
        G["Global (~/.mcp-coop/ и ~/.agents/)"]
        L["Local (.agents/, .claude/, .mcp.json) — под защитой Trust Gate"]
        B["Встроенный SystemHarness (Markdown + JSON)"]
    end

    subgraph Wizard["Workspace → Harness и Pipeline"]
        T["Интерактивный биндинг плиток (✓ ↔ +) и ролевые оверрайды"]
        P["Режимо-зависимый компилятор промптов (Loop vs Graph)"]
    end

    subgraph MCPRuntime["Официальный MCP Runtime (swift-sdk 0.12.1)"]
        STD["Stdio-сервер в потоковом канале Seatbelt"]
        HTTP["Streamable HTTP + OAuth 2.1 (PKCE S256) + Keychain"]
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
| **`[RULE]` Инженерные правила** | `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` в контурах Global и Local | Извлекает структуру заголовков и оценку веса в токенах; включается и отключается одним кликом без правки файлов. |
| **`[SKILL]` AAIF-навыки** | Пакеты `SKILL.md` (стандарт `agentskills.io` + папки `scripts/` и `references/`) | Поддерживает `user-invocable`, `disable-model-invocation` и `argument-hint`; мгновенно синхронизируется с палитрой `/` и каталогом `<available_skills>`. |
| **`Hooks` События жизненного цикла** | Встроенные Swift-хуки + `hooks.json` (`SessionStart`, `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Stop`) | Внешние скрипты требуют совпадения доверенного **`SHA-256`-слепка** перед запуском в Seatbelt; `PreToolUse` может блокировать опасные вызовы. |
| **`MCP` Коннекторы** | `mcp_config.json`, `.mcp.json` и каталог пресетов (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`) | Живые статусы (`Connected`, `Auth Required`, `Error`), быстрый поповер авторизации / `Health Check` и импорт ресурсов через `+ Add Context → Connectors`. |

---

## 🔌 Промышленный MCP-рантайм (`mcp-swift-sdk 0.12.1`)

- **Песочница для `Stdio` и безопасная авторизация `HTTP`**:
  - Локальные `Stdio`-серверы работают через двунаправленный неблокирующий POSIX-канал под `/usr/bin/sandbox-exec` с доступом строго в пределах активных `MCP Roots` и жёстким запретом на чтение `~/.ssh`, `~/.aws`, `.git/hooks`, `.agents` и `.env*`.
  - Удалённые `Streamable HTTP`-коннекторы используют `OAuth 2.1 + PKCE (S256)` и хранят токены исключительно в **macOS Keychain** (ноль секретов в открытом виде в JSON-файлах).
- **Когнитивная маршрутизация по `ToolAnnotations`**:
  - В режиме `Graph Engineering` узел `[THK]` получает прямой доступ только к read-only инструментам MCP (`readOnlyHint == true`), `[DEC]` полностью изолирован от инструментов, а мутирующие и деструктивные вызовы направляются в `[EXC]` или выводят баннер подтверждения (`Allow Once`, `Sign In`, `Deny`).
- **Умное прогрессивное раскрытие (`Eager <= 20` vs `Lazy`)**:
  - Если у агента активно `<= 20` MCP-инструментов, их JSON-схемы подключаются напрямую (`Eager`). При превышении порога в `20` компилятор автоматически переходит на компактный XML-каталог `<available_mcp_tools>` и единый мост `call_mcp_tool`, защищая контекстное окно от раздувания.
- **Автосинхронизация `MCP Roots`**: Переключение сессии между `Scratch`, `Project` и `Git Worktree` автоматически обновляет `roots/list` и рассылает уведомление `notifications/roots/list_changed`.

---

## 📚 Декларативный `SystemHarness` и безопасное обучение `/learn`

- **Ноль захардкоженных промптов в коде**: Все системные инструкции оркестратора и субагентов, регламенты `Loop`/`Graph`, правила инструментов и шаблоны слэш-команд вынесены в ресурсный модуль `SystemHarness/Dataset/` с типобезопасной подстановкой `{{PLACEHOLDER}}`.
- **Zero-Trust сохранение опыта через `/learn`**: Агенты не имеют прав записи в `.agents/` и `~/.mcp-coop/config/`. Команда `/learn` формирует структурированное предложение `<harness_learn_proposal>`, которое пользователь проверяет в баннере (выбирая `Local` или `Global`) и сохраняет атомарно силами хоста с мгновенным обновлением `Harness` и палитры `/`.

---

<p align="left">
  ← <a href="02-ai-workflows-and-squad.md">02. AI Workflows и Сквад</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="04-context-caching-and-telemetry.md">04. Граф контекста, 5-контурный кэш и телеметрия →</a>
</p>
