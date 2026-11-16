# 05 · Zero-Trust безопасность и песочницы (`EngineSandbox`)

<p align="left">
  <a href="../en/05-security-and-sandboxes.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · [1. Рабочая среда и UI](01-workspace-and-ui.md) · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · [3. Harness и MCP](03-harness-and-mcp.md) · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · **5. Zero-Trust Безопасность** · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Сочетание записи в файловую систему, исполнения shell-команд и выхода в веб образует **«Летальную триаду» OWASP Agentic Top 10** — непрямые промпт-инъекции (`ASI01`), локальный SSRF (`ASI02`), побег привилегий (`ASI05`) и подмену хуков репозитория (`CVE-2026-48124`). Модуль **`EngineSandbox`** изолирует процессы, сеть, файлы (`0o600`) и DOM-дерево на уровне ядра и гипервизора, а запросы подтверждения проходят через **FIFO-очередь эскалаций в `ModalRouter`**.

---

## 🛡️ Эшелонированная архитектура `EngineSandbox`

```mermaid
flowchart TD
    Req["Вызов инструмента / Shell-команда / Веб-действие"] --> Trust["Boundary/ — Workspace Trust Gate и PathCanonicalizer (realpath + lstat)"]
    Trust --> Gate["ShellInspection/ + Stateless [DEC] классификатор + FIFO-очередь ModalRouter"]

    Gate -->|"Нативные SDK macOS (swift, xcodebuild, git)"| T1["Seatbelt/ — Tier 1 SBPL (Mach-allowlist, запрет ключей и стерильный Env)"]
    Gate -->|"Недоверенные скрипты (python, node/npx, pip, sh)"| T2["MicroVM/ — Tier 2 Virtualization.framework Linux Micro-VM (RO VirtioFS + тёплый пул)"]
    Gate -->|"Рискованные мутации"| CoW["Boundary/ — APFS clonefile Shadow Dry-Run → Inspect Diff / Apply / Discard"]
    Gate -->|"[SA-4] Browser"| Web["BrowserSandbox/ — @MainActor HardenedWebViewSessionController (карантин 0o600)"]

    T1 & T2 & Web --> Proxy["NetworkGuard/ — Loopback Egress-прокси (127.0.0.1 + PrivateIPRangeGuard Anti-SSRF)"]
    Web & Gate --> Pers["Persistence/ — Отказоустойчивые JSONL и блобы со строгим контролем прав 0o600"]
```

---

## 🔒 Семь подсистем `EngineSandbox` и очередь эскалаций

| Подсистема / Рубеж | Нейтрализуемая угроза | Техническая реализация |
| :--- | :--- | :--- |
| **`EngineSandbox/Boundary`** | Supply-chain атака через чужой репозиторий и деструктивные правки (`CVE-2026-48124`) | `PathCanonicalizer` (`realpath` + `lstat`) + `ProtectedPathPolicy` блокируют запись в `.git/hooks`, `.git/config`, `.agents`, `.env*` и закрывают чтение/запись `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/Library/Keychains`. `APFS clonefile` Shadow Dry-Run показывает дельту `+N / ~M / -K` до применения. |
| **`EngineSandbox/Seatbelt`** | XPC-побег, чтение буфера обмена и утечка секретов окружения (`OWASP ASI05`) | Deny-default профили SBPL заменяют `(allow mach-lookup)` на белый список с запретом `pasteboard`, `launchservicesd`, `appleevents` и `SecurityServer`, а `CleanEnvironmentBuilder` вычищает `SSH_AUTH_SOCK` и `*_API_KEY`. |
| **`EngineSandbox/MicroVM`** | Исполнение недоверенных интерпретаторов и `npm/pip`-скриптов (`OWASP ASI05`) | Загружаемый по требованию образ с проверкой `SHA-256` (`0 МБ` в `.app`), `Virtualization.framework` с `VirtioFS` `readOnly = true`, эфемерным `OverlayFS` и тёплым резервом ВМ (запуск команд `< 10 мс`). |
| **`EngineSandbox/ShellInspection`** | Инъекции в shell и опасные цепочки команд (`OWASP ASI01/02`) | 4 режима `Local Permissions` (`Request Review`, `Default`, `Auto`, `Turbo`) сохраняют 100% KV-кэш, объединяя `< 1 мс` лексер `ShellCommandRiskAnalyzer` и бесконтекстный `[DEC]` `StatelessCommandSafetyClassifier`. |
| **`EngineSandbox/NetworkGuard`** | Эксфильтрация данных и DNS Rebinding (`OWASP ASI02`) | Локальный прокси `127.0.0.1` `SandboxEgressProxyService` + `PrivateIPRangeGuard` блокируют RFC1918, loopback и cloud metadata (`169.254.0.0/16`) с белыми списками доменов на проект. |
| **`EngineSandbox/BrowserSandbox`** | Скрытые промпт-инъекции в DOM, фоновые загрузки и атаки на `localhost` | `@MainActor` `HardenedWebViewSessionController` с `WKWebsiteDataStore.nonPersistent()`, режимами **External Web Shield** и **Local Preview `:PORT`**, санитайзером в изолированном `WKContentWorld`, карантином `0o600` (`<= 10 МБ`) и `<browser_host_facts>`. |
| **`EngineSandbox/Persistence` и `ModalRouter` FIFO** | Подмена логов/артефактов и гонки диалогов подтверждения | Контролирует права `0o700` на директории и `0o600` (без битов исполнения) на `JSONL`, блобы и артефакты. Диалоги эскалации (Trust Gate, Protected Path, Command Approval, Browser Takeover) выстраиваются в **детерминированную FIFO-очередь в `ModalRouter`**. |

---

<p align="left">
  ← <a href="04-context-caching-and-telemetry.md">04. Контекст, Кэш и Телеметрия</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="06-architecture-and-testing.md">06. Модульная архитектура и верификация →</a>
</p>
