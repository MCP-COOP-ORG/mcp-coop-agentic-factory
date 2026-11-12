# 05 · Zero-Trust безопасность и многоуровневые песочницы

<p align="left">
  <a href="../en/05-security-and-sandboxes.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · [3. Harness и MCP](03-harness-and-mcp.md) · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · **5. Zero-Trust Безопасность** · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Сочетание записи в файловую систему, исполнения shell-команд и выхода в веб образует **«Летальную триаду» OWASP Agentic Top 10** — непрямые промпт-инъекции (`ASI01`), злоупотребление инструментами и локальный SSRF (`ASI02`), побег привилегий (`ASI05`) и подмену хуков репозитория (`CVE-2026-48124`). **Agentic Factory** изолирует каждый процесс, сетевой сокет, файловый путь и DOM-дерево на уровне ядра macOS и гипервизора.

---

## 🛡️ Эшелонированная архитектура изоляции

```mermaid
flowchart TD
    Req["Вызов инструмента / Shell-команда / Веб-действие"] --> Trust["Workspace Trust Gate и PathCanonicalizer (realpath + lstat)"]
    Trust --> Gate["4 режима Local Permissions + Shell AST (до 1 мс) + Stateless [DEC] классификатор"]

    Gate -->|"Нативные SDK macOS (swift, xcodebuild, git)"| T1["Tier 1 · Seatbelt SBPL (Mach-allowlist, запрет ключей хоста и стерильный Env)"]
    Gate -->|"Недоверенные скрипты (python, node/npx, pip, sh)"| T2["Tier 2 · Virtualization.framework Linux Micro-VM (RO VirtioFS + тёплый пул)"]
    Gate -->|"Рискованные мутации"| CoW["APFS clonefile Shadow Dry-Run → Inspect Diff / Apply / Discard"]
    Gate -->|"[SA-4] Browser"| Web["Эфемерный WKWebView (Изолированный ContentWorld и карантин 0o600)"]

    T1 & T2 & Web --> Proxy["Loopback Egress-прокси (127.0.0.1 + PrivateIPRangeGuard Anti-SSRF)"]
```

---

## 🔒 Шесть рубежей защиты

| Рубеж защиты | Нейтрализуемая угроза | Техническая реализация |
| :--- | :--- | :--- |
| **1. Workspace Trust Gate и защищённые пути** | Supply-chain атака через чужой репозиторий и `CVE-2026-48124` | Новые проекты открываются с `isTrusted = false` (локальные `.mcp.json`, `hooks.json`, `AGENTS.md`/`SKILL.md` игнорируются до явного согласия). `PathCanonicalizer` + `ProtectedPathPolicy` блокируют запись в `.git/hooks`, `.git/config`, `.agents`, `.env*` и закрывают чтение/запись `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/Library/Keychains`. Внешние хуки проверяются по `SHA-256`. |
| **2. Tier 1 · Усиленный `Seatbelt` (`sandbox-exec`)** | XPC-побег из песочницы, чтение буфера обмена и утечка секретов окружения (`OWASP ASI05`) | Deny-default профили SBPL заменяют глобальный `(allow mach-lookup)` на белый список с явным запретом `pasteboard`, `launchservicesd`, `appleevents` и `SecurityServer`, а `CleanEnvironmentBuilder` вычищает `SSH_AUTH_SOCK` и `*_API_KEY`. |
| **3. Tier 2 · Тёплый пул `Linux Micro-VM`** | Исполнение недоверенных интерпретаторов и `npm/pip`-скриптов (`OWASP ASI05`) | Загружаемый по требованию образ с проверкой `SHA-256` (`0 МБ` раздувания `.app`), гипервизор `Virtualization.framework`, монтирование проекта в `VirtioFS` строго `readOnly = true` с эфемерным `OverlayFS` и горячим резервом ВМ (запуск команд `< 10 мс`). |
| **4. Спекулятивный `APFS CoW` Shadow Dry-Run** | Деструктивные или нежелательные массовые изменения рабочего дерева | Выполняет рискованные команды в мгновенном zero-copy клоне `Darwin.clonefile`, выводя дельту `+N создано, ~M изменено, -K удалено` в баннере ревью (`Inspect Diff` в `STTextView`, `Discard` или атомарный `Apply Changes`). |
| **5. 4 режима `Local Permissions` и Anti-SSRF прокси** | Инъекции в shell, эксфильтрация данных и DNS Rebinding (`OWASP ASI01/02`) | Режимы (`Request Review`, `Default`, `Auto`, `Turbo`) не меняют JSON-схемы инструментов (сохраняя 100% KV-кэш), объединяя `< 1 мс` лексер `ShellCommandRiskAnalyzer`, бесконтекстный `[DEC]` классификатор (`0` истории чата) и локальный прокси `127.0.0.1` с `PrivateIPRangeGuard` (блок RFC1918, loopback и cloud metadata `169.254.0.0/16`) и белыми списками доменов. |
| **6. Изолированный `Split-Horizon` `[SA-4] Browser`** | Скрытые промпт-инъекции в DOM, фоновые загрузки и атаки на `localhost` | Отдельный субагент `[SA-4] Browser` (`filesystemWriteAllowed = false`, `mcpAccessPolicy = "none"`), `WKWebsiteDataStore.nonPersistent()`, взаимоисключающие режимы **External Web Shield** и **Local Preview `:PORT`**, санитайзер DOM в изолированном `WKContentWorld`, карантин загрузок/скриншотов `0o600` (`<= 10 МБ`), верифицированные хостом `<browser_host_facts>` и передача управления человеку на SSO/2FA/оплате/CAPTCHA. |

---

<p align="left">
  ← <a href="04-context-caching-and-telemetry.md">04. Контекст, Кэш и Телеметрия</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="06-architecture-and-testing.md">06. Чистая архитектура и верификация →</a>
</p>
