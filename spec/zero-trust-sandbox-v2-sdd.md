# Спецификация SDD: Zero-Trust Sandbox v2 (`MCP COOP`, macOS 26.0+ / Swift 6.4)

> **Статус:** Утверждённая спецификация для SDD-разработки (заменяет черновик `spec/microvm-settings-integration-sdd.md`)
> **Дата:** 2026-11-24
> **Целевые стандарты (ноябрь 2026):** OWASP Top 10 for Agentic Applications (`ASI01–ASI10`), OWASP MCP Top 10, NIST AI Agent Standards Initiative (CAISI / NCCoE), AAIF `OpenSandbox` Protocol, Apple macOS 26 `Containerization` / `Virtualization.framework`
> **Технологические границы:** Swift 6.4, `.strictMemorySafety()` (`SE-0458`), `NonisolatedNonsendingByDefault` (`SE-0461`), `17`-таргетный DAG `AgenticFactoryKit`, `<= 500` строк/файл, `0` `periphery:ignore`, `0` quality `swiftlint:disable`

---

## 1. Цель и архитектурные инварианты

Превратить песочницу `MCP COOP` в эталонную Zero-Trust среду исполнения автономных AI-агентов на macOS 26, закрывающую ключевые риски 2026 года: побег из песочницы, кражу секретов через Indirect Prompt Injection, локальный SSRF, исчерпание ресурсов (DoS) и неконтролируемые действия в браузере.

### Обязательные инженерные принципы
- **Clean & Hexagonal Architecture:** строгий поток зависимостей внутрь (`Feature* / Engine*` → `Domain`). `Feature*`, `DesignSystem`, `PresentationState` **никогда** не импортируют `EngineSandbox`, `Virtualization` или `Containerization`; все межслойные вызовы идут через `Sendable` struct-witness `*ActionPort` и собираются исключительно в `AppComposition`.
- **SOLID & ISP:** узкие, ориентированные на возможности контракты (`SandboxRuntimePort`, `ZeroSecretGatewayPort`, `OutputDLPScrubbing`, `SecurityAuditLogging`) без «божественных» сервисов.
- **SSOT & Zero-Hardcode:**
  - `100%` квот, таймаутов, шаблонов DLP, дефолтных OCI-образов, политик и токенов хранятся в типизированных каталогах (`Domain` / `EngineSandbox/Boundary/*Tokens.swift`);
  - `100%` цветов, отступов, иконок (`AppSymbols`), строк EN/RU (`AppStrings` + `Localizable.xcstrings`) и `AppAccessibilityIDs` — строго в `DesignSystem`.
- **DRY, KISS & YAGNI:**
  - Заглушечный код загрузки кастомного `vmlinuz`/`rootfs` (`releases.mcp-coop.dev/...`, фиктивные SHA-256) и исключение `EngineSandbox/MicroVM/**` в `.periphery.yml` **удаляются**, уступая место единому OCI-бэкенду поверх Apple `Containerization` / `Virtualization.framework`.
  - Внедрение секретов реализуется через **Local Reverse-Proxy Gateway** без генерации MITM root CA.
  - Число режимов прав сокращается с 4 до **3** (`Request Review` / `Default` / `Turbo`) с обратно-совместимым декодированием старых конфигов.

---

## 2. Целевая модель защиты (7 контуров Defense-in-Depth)

| № | Контур защиты | Закрываемые угрозы (2026) | Ключевой механизм |
| :--- | :--- | :--- | :--- |
| **1** | **Trust & Supply-Chain Gate** | `OWASP ASI04` (заражённые репо/хуки/MCP) | `Workspace Trust` + `SHA-256` проверка хуков + скоупинг MCP Roots |
| **2** | **3-Mode Permission & `[DEC]` Gate** | `OWASP ASI01/ASI02` (Goal Hijack, Tool Misuse) | `Request Review / Default / Turbo`, `< 1 мс` AST-анализатор shell + контекстно-чистый `[DEC]`-судья |
| **3** | **APFS Shadow Dry-Run** | Необратимая порча рабочего дерева | `Darwin.clonefile` CoW-клон + `Inspect Diff / Apply / Discard` |
| **4** | **Two-Tier `OpenSandbox` Runtime** | `OWASP ASI05` (RCE), NIST Hard Boundaries | `Tier 1`: Deny-Default Seatbelt (нативные macOS-тулчейны). `Tier 2`: Apple `Containerization` OCI Micro-VM (скрипты/интерпретаторы, fail-closed) |
| **5** | **Zero-Secret Gateway & Anti-SSRF Proxy** | `OWASP ASI03` (кража токенов), Local SSRF | Placeholder-токены внутри песочницы + хостовая подстановка Keychain-секрета на Reverse-Proxy + post-DNS `PrivateIPRangeGuard` |
| **6** | **Resource Quotas & Output DLP** | NIST Anti-DoS, утечка секретов в LLM/логи | Жёсткие квоты CPU/RAM/timeout/output + `SIGKILL` процесс-группы + детерминированный `OutputDLPScrubber` |
| **7** | **Hardened `[SA-4]` Browser & Audit** | Lethal Trifecta, скрытые инъекции, нет аудита | Split-Horizon + per-project URL allowlist/blocklist + политика скачиваний + append-only `SecurityAuditEvent` (`0o600`) и живой UI-бейдж |

---

## 3. Функциональная спецификация по подсистемам (SSOT)

### 3.1. Три режима прав (`AgentLocalPermissionMode`)

Сокращаем `AgentLocalPermissionMode` в `Domain` до **3 режимов** (KV-cache инвариантность сохраняется — набор инструментов LLM не меняется):

| Режим | Безопасное чтение / тесты (`.safeReadOrTest`) | Спорные мутации / сеть (`.ambiguousMutationOrNetwork`) | Деструктивные команды (`.criticalDestructive`) | Неснимаемые хард-границы |
| :--- | :--- | :--- | :--- | :--- |
| **`requestReview`** | Авто (только чтение в границах workspace) | Всегда запрос подтверждения (с опцией `Shadow Dry-Run`) | Всегда запрос + `Shadow Dry-Run` | Все 7 контуров активны |
| **`defaultMode`** *(по умолчанию)* | Авто | Контекстно-чистый `[DEC]`-судья → `allow` (авто) / `ask` (запрос или `Shadow Dry-Run`) / `deny` (блок) | Всегда запрос + `Shadow Dry-Run` | Все 7 контуров активны |
| **`turbo`** | Авто | Авто | Авто (внутри песочницы и квот) | **Неснимаемы:** `PathCanonicalizer`, `.git/hooks` / `.env*`, Seatbelt/Micro-VM, Zero-Secret Gateway, Anti-SSRF, квоты, DLP |

**Обратная совместимость (`Codable`):** при декодировании сохранённых настроек/сессий устаревшее значение `"autoApprove"` прозрачно маппится в `.defaultMode` без ошибок миграции.

---

### 3.2. Контракт `SandboxRuntimePort` (AAIF `OpenSandbox` Alignment) и Tier 2 OCI Micro-VM

В `Domain` вводится унифицированный жизненный цикл песочницы, совместимый по семантике с **AAIF `OpenSandbox` Lifecycle + Execution API**:

```swift
package protocol SandboxRuntimePort: Sendable {
    var tier: SandboxTier { get }
    func runtimeStatus() async -> SandboxRuntimeHealthSnapshot
    func createSession(_ request: SandboxSessionCreateRequest) async throws(SandboxExecutionError) -> SandboxSessionHandle
    func execute(_ request: SandboxExecRequest) async throws(SandboxExecutionError) -> SandboxExecutionResult
    func snapshotWorkspace(sessionID: SandboxSessionID) async throws(SandboxExecutionError) -> SandboxWorkspaceSnapshot
    func destroySession(sessionID: SandboxSessionID) async
}
```

#### Реализации в `EngineSandbox`
1. **`SeatbeltSandboxRuntime` (Tier 1):**
   - Оборачивает существующий `SeatbeltProfileBuilder` + `SandboxProcessRunner` + `CleanEnvironmentBuilder`.
   - Исполняет нативные macOS-тулчейны (`swift`, `swiftc`, `xcodebuild`, `xcrun`, `codesign`, `git`).
2. **`AppleContainerSandboxRuntime` (Tier 2 — OCI Micro-VM):**
   - Использует **Apple `Containerization` / `apple/container`** поверх `Virtualization.framework` (каждая сессия/задача — изолированный Linux microVM с отдельным ядром).
   - Поддерживает стандартные OCI-образы (по умолчанию конфигурируемый минимальный образ из каталога токенов, например `alpine` / `dev-polyglot` с фиксированным digest `@sha256:...`).
   - Монтирует `workspaceRoot` через VirtioFS (RO для исследовательских ролей, RW-overlay или scoped RW для Implementer), гарантирует полную очистку эфемерного состояния при `destroySession`.
   - **Управление образом (вместо старого `MicroVMImageStore`):** `OCIImageManager` реализует операции `inspectStatus()`, `pullImage(reference:onProgress:)`, `removeImage(reference:)` и проверку наличия entitlement/рантайма на хосте.
   - **Маршрутизация (`SandboxTierRouter`, 3 политики сохраняются):**
     - `seatbeltOnly` → всегда `Tier 1`.
     - `autoHybrid` *(по умолчанию)* → нативные macOS-бинарники в `Tier 1`; полиглот-интерпретаторы/скрипты/сетевые пайплайны (`python`, `node`, `npm`, `curl | sh`, `ruby`, `go`, `cargo`) в `Tier 2`, если OCI-рантайм и образ готовы, иначе контролируемый fallback в `Tier 1` с записью в аудит.
     - `preferMicroVM` → всё не-нативное строго в `Tier 2`; **fail-closed** (`SandboxExecutionError.microVMRuntimeUnavailable`) при неготовности образа или отсутствии entitlement — тихий откат запрещён.

#### Очистка устаревшего кода (DRY / Zero-Bypass)
- Заглушечные URL/SHA-256 из `MicroVMAndBrowserTokens.swift` и неиспользуемый кастомный `vmlinuz`/vsock-код заменяются на `AppleContainerSandboxRuntime` и `OCIImageManager`.
- Строка `- "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/**"` **удаляется** из `.periphery.yml`.
- В `App/` создаётся файл entitlements (`App/Resources/AgenticFactoryApp.entitlements`) с `com.apple.security.virtualization = true` и подключается к схемам `AgenticFactoryApp`, `AgenticFactoryApp-Verify`, `AgenticFactoryApp-Release` и `scripts/install-release.sh`.

---

### 3.3. Zero-Secret Local Reverse-Proxy Gateway (без MITM CA)

Вместо передачи реальных токенов (GitHub, npm, PyPI, LLM API, MCP HTTP keys) в `ENV` дочерних процессов или MCP-серверов:

1. **Реестр сервисных маршрутов (`ZeroSecretServiceBinding` в `Domain`):**
   - Описание сервиса: `serviceID`, `targetBaseURL` (строго `https://`), `allowedHost`, `injectionHeader` (например, `Authorization: Bearer <secret>`), `envVarOverrides` (например, `GITHUB_API_URL`, `NPM_CONFIG_REGISTRY`, `OPENAI_BASE_URL`), `placeholderEnvVar` (например, `GITHUB_TOKEN=coop-vault-placeholder-<sessionNonce>`), ссылка на запись в Keychain (`keychainAccount`).
2. **Работа шлюза (`ZeroSecretGatewayService` в `EngineSandbox/NetworkGuard`):**
   - Слушает только `127.0.0.1:<ephemeralPort>` на время сессии.
   - Принимает локальные HTTP-запросы вида `http://127.0.0.1:<port>/vault/<serviceID>/<path>` с обязательной проверкой сессионного `placeholder`-токена.
   - Проверяет `targetHost` через `PrivateIPRangeGuard` (post-DNS anti-SSRF) и `EgressAllowlist`.
   - Извлекает реальный секрет из хостового Keychain (`PlatformServices` через порт), подставляет его в исходящий HTTPS-запрос и возвращает ответ в песочницу.
   - **Инвариант:** реальный секрет никогда не попадает в память/диск/`ENV`/логи песочницы; при попытке отправить `placeholder` на сторонний домен запрос блокируется и логируется как `secretExfiltrationAttempt` в `SecurityAuditLog`.
3. **Совместимость с существующим Egress Proxy:**
   - Обычный HTTP/CONNECT трафик без секретов продолжает идти через `SandboxEgressProxyService` с `Proxy-Authorization`, проектной allowlist (`Allow Once` / `Always Allow for Project`) и post-DNS `PrivateIPRangeGuard`.

---

### 3.4. Output DLP / Secret Redactor (`OutputDLPScrubber`)

Детерминированный синхронный фильтр (без regex-DoS, линейное время, `Sendable`), применяемый на выходе:
- `RunCommandToolExecutor` (`stdout` и `stderr`),
- `MCP` tool outputs,
- `[SA-4] Browser` DOM-снимки и телеметрия.

**Правила маскирования (SSOT в `SandboxDLPTokens`):**
- Точное совпадение с активными сессионными секретами / известными префиксами токенов (`ghp_`, `gho_`, `github_pat_`, `sk-`, `sk-ant-`, `AKIA`, `xoxb-`, `eyJ` JWT, PEM private key blocks `-----BEGIN ... PRIVATE KEY-----`).
- Замена на детерминированный маркер `[REDACTED:<kind>]`.
- Каждое срабатывание инкрементирует счётчик и пишет событие `.dlpSecretRedacted` в `SecurityAuditLog` (без записи самого секрета!).

---

### 3.5. Квоты ресурсов и Anti-DoS (`SandboxResourceQuota`)

Единая `Sendable` структура в `Domain` (SSOT с дефолтными и допустимыми диапазонами, настраиваемая в `FeatureSettings`):

| Параметр | Дефолт | Диапазон в UI | Где применяется |
| :--- | :--- | :--- | :--- |
| `maxCPUCount` | `2` vCPU | `1 ... 8` | Tier 2 OCI Micro-VM |
| `maxMemoryMB` | `1024` MB | `256 ... 8192` | Tier 2 OCI Micro-VM |
| `commandTimeoutSeconds` | `120` сек | `10 ... 600` | Tier 1 (Seatbelt) + Tier 2 |
| `maxOutputBytes` | `512` KB | `64 KB ... 4 MB` | Tier 1 + Tier 2 (обрезка + пометка `truncated`) |
| `maxConcurrentSandboxes` | `2` | `1 ... 4` | `SandboxRuntimeCoordinator` |

**Обязательные гарантии завершения (Anti-Orphan / Anti-Fork-Bomb):**
- В `Tier 1` каждый дочерний процесс запускается в отдельной процесс-группе (`setpgid`), и при таймауте/отмене `Task` гарантированно убивается вся группа (`SIGTERM` → grace `500 ms` → `SIGKILL` на `-pgid`).
- В `Tier 2` при таймауте/отмене контейнер/microVM немедленно уничтожается (`destroySession`) в `withTaskCancellationShield`.

---

### 3.6. Усиление `[SA-4] Browser` под OWASP Agentic 2026

Расширяем `BrowserSplitHorizonPolicy` и настройки проекта (`ProjectSecurityPolicy` в `Domain`):
- **Per-Project URL Policy:**
  - `allowedDomains: [String]` (если не пуст — строгий allowlist для `.externalWeb`),
  - `blockedDomains: [String]` (безусловный blocklist, имеет приоритет над allowlist),
  - жёсткий запрет опасных схем (`file://`, `javascript:`, `data:` для навигации, `ftp://`, кастомные URI-схемы хоста).
- **Явная политика скачиваний (`BrowserDownloadPolicy`):**
  - `.denyAll` *(безопасный дефолт для недоверенных проектов)*,
  - `.quarantineWithApproval` *(по умолчанию для доверенных: карантин `0o600`, `<= 10 МБ`, подтверждение пользователем)*,
  - `.quarantineAuto` *(карантин `0o600`, `<= 10 МБ`, без промпта)*.
- **DOM Sanitization Audit:** при удалении скрытых prompt-injection узлов (`display:none`, zero-opacity, offscreen) `IsolatedDOMSnapshotBridge` фиксирует факт в `SecurityAuditLog` (`.browserPromptInjectionStripped`).

---

### 3.7. Security Audit Log и UI Control Plane

1. **Аудит-лог (`SecurityAuditEvent` + `SecurityAuditLedgerStore`):**
   - Append-only JSONL-файл `~/.mcp-coop/audit/security-audit.jsonl` с правами `0o600` и ротацией по размеру (например, `<= 10 МБ`).
   - Типы событий: `pathBoundaryBlocked`, `protectedPathBlocked`, `egressDomainBlocked`, `ssrfBlocked`, `secretExfiltrationAttempt`, `dlpSecretRedacted`, `quotaExceeded`, `tierFallback`, `browserPolicyBlocked`, `browserPromptInjectionStripped`, `microVMFailClosed`.
   - События стримятся в `PresentationState` (`DiagnosticsStore`) для отображения в `FeatureDiagnostics`.
2. **UI в `FeatureSettings` (раздел Security & Sandbox):**
   - **Карточка Permission Mode:** 3-позиционный `DSSegmentedControl` (`Request Review` / `Default` / `Turbo`) с описанием.
   - **Карточка Execution Tier & OCI Micro-VM:** 3-позиционный выбор политики (`Seatbelt` / `Auto Hybrid` / `Prefer Micro-VM`), статус OCI-рантайма и образа (`Не установлен` / `Загрузка N%` / `Готов (digest, размер)` / `Недоступен / Ошибка`), кнопки `Скачать образ` / `Удалить образ` с блокировкой на время операции.
   - **Карточка Resource Quotas:** компактные контролы CPU / RAM / Timeout / Max Output.
   - **Карточка Network, Zero-Secret & Browser Policy:** просмотр/удаление разрешённых Egress-доменов проекта, список Zero-Secret сервисов (статус привязки Keychain без показа секрета), настройки URL allowlist/blocklist и `BrowserDownloadPolicy`.
3. **Живой индикатор контура (Workbench / Chat Status Badge):**
   - В заголовке/тулбаре активной сессии отображается компактный `DSBadge` текущего контура исполнения (`Seatbelt`, `Micro-VM`, `Shadow Dry-Run`) и счётчик заблокированных угроз (клик открывает Security Audit в `FeatureDiagnostics`).

---

## 4. Границы слоёв и распределение по модулям (DAG)

| Таргет | Ответственность в рамках этой спеки | Жёсткие запреты |
| :--- | :--- | :--- |
| **`Domain`** | `AgentLocalPermissionMode` (3 режима + compat decode), `SandboxRuntimePort` (AAIF `OpenSandbox`), `SandboxResourceQuota`, `ZeroSecretServiceBinding`, `BrowserDownloadPolicy`, `ProjectSecurityPolicy`, `SecurityAuditEvent`, расширение `SettingsActionPort` / `DiagnosticsActionPort` | `0%` I/O, `0%` SwiftUI/AppKit, `0%` `Virtualization`/`Containerization` |
| **`EngineSandbox`** | `SeatbeltSandboxRuntime` (с `setpgid`/`SIGKILL` и квотами), `AppleContainerSandboxRuntime` + `OCIImageManager`, `ZeroSecretGatewayService`, `OutputDLPScrubber`, `SecurityAuditLedgerStore`, расширение `BrowserSplitHorizonPolicy`, удаление старых `vmlinuz`-заглушек | `0%` SwiftUI, `0` `periphery:ignore`, локализованный `unsafe` только для POSIX `killpg`/`setpgid` |
| **`EngineRuntime`** | Переход `CommandPermissionGate` на 3 режима (встраивание `[DEC]` в `defaultMode`), подключение `OutputDLPScrubber` к `RunCommandToolExecutor` и MCP outputs, проброс `SandboxRuntimePort` + `ZeroSecretGatewayService` + `SecurityAuditEvent` | Без прямых вызовов `Virtualization` или UI |
| **`DesignSystem`** | Ключи EN/RU в `Localizable.xcstrings` и `AppStrings`, SF Symbols в `AppSymbols+Features`, уникальные `AppAccessibilityIDs.Settings` / `Diagnostics` | `100%` паритет EN/RU, никаких хардкод-строк в фичах |
| **`PresentationState`** | Обновление `SettingsStore` (3 режима, OCI status/pull/remove, квоты, allowlists, browser policy), `DiagnosticsStore` (поток `SecurityAuditEvent`), live-состояние активного контура в `SessionStore` | `@MainActor`, без импорта `Engine*` |
| **`FeatureSettings` & `FeatureDiagnostics`** | Вынесенные карточки (`<= 500` строк/файл): `SettingsMicroVMCardView`, `SettingsQuotasCardView`, `SettingsNetworkAndBrowserCardView`, вкладка/фильтр `SecurityAuditView`, `DSBadge` контура | Только `DesignSystem`-примитивы, `function_body_length <= 55` |
| **`AppComposition` & `App`** | Сборка `SeatbeltSandboxRuntime`, `AppleContainerSandboxRuntime`, `ZeroSecretGatewayService`, `OutputDLPScrubber`, `SecurityAuditLedgerStore` в `@concurrent` хелперах; `App/Resources/AgenticFactoryApp.entitlements` (`com.apple.security.virtualization = true`); удаление исключения из `.periphery.yml` | Никакого блокирующего I/O на `@MainActor` |

---

## 5. Бизнес-юзкейсы (Use Cases)

- **UC-01 (Прозрачный выбор уровня автономности):** Пользователь переключает режим агента между `Request Review`, `Default` и `Turbo`. В `Default` агент сам читает код и гоняет тесты, спорные команды автоматически проверяются независимым `[DEC]`-судьёй (при сомнении предлагается `Shadow Dry-Run`), а деструктивные всегда требуют подтверждения. В `Turbo` агент работает без промптов, но физически не может обойти песочницу, квоты, anti-SSRF или изменить `.git/hooks`.
- **UC-02 (Подключение и обслуживание OCI Micro-VM в один клик):** Пользователь открывает `Settings → Security & Sandbox`, видит статус OCI-рантайма и образа, нажимает `Скачать образ` (с прогрессом без фриза UI), затем выбирает `Auto Hybrid` или `Prefer Micro-VM` (и при необходимости удаляет образ для освобождения диска).
- **UC-03 (Гибридное и Fail-Closed исполнение команд):** При запуске `swift test` команда идёт в быстрый `Tier 1 (Seatbelt)`; при запуске `python3 script.py` или `npm install` в `Auto Hybrid` команда уходит в изолированный `Tier 2 (OCI Micro-VM)`. Если выбрано `Prefer Micro-VM`, а образ не установлен — команда немедленно отклоняется с понятным объяснением (без тихого отката на хост).
- **UC-04 (Безопасная работа с API без утечки секретов — Zero-Secret):** Агент выполняет `git` / `npm` / API-запрос из песочницы. Внутри `ENV` лежит только временный placeholder; `ZeroSecretGatewayService` на хосте подставляет реальный ключ из Keychain строго для разрешённого домена. Если заражённый prompt пытается вывести `env` или отправить токен на сторонний сервер — утечка невозможна, а попытка фиксируется в аудите.
- **UC-05 (Защита контекста LLM и логов от случайных секретов — Output DLP):** Если скрипт или API случайно печатает API-ключ, JWT или приватный ключ в `stdout`/`stderr`, `OutputDLPScrubber` заменяет его на `[REDACTED:<kind>]` до возврата агенту и до записи в `events-*.jsonl`.
- **UC-06 (Защита хоста от зависаний и fork-bomb — Resource Quotas):** Агент запускает бесконечный цикл, тяжёлую сборку или fork-bomb. По достижении таймаута или лимита RAM/вывода песочница принудительно уничтожает всю процесс-группу (`SIGKILL -pgid`) или OCI-контейнер, возвращает агенту структурированную ошибку квоты и не оставляет «зомби»-процессов.
- **UC-07 (Контроль сети и веб-браузера проекта):** Пользователь в настройках проекта просматривает и отзывает ранее разрешённые Egress-домены, задаёт URL allowlist/blocklist для `[SA-4] Browser` и выбирает политику скачиваний (например, `Запретить все` для внешнего ресерча).
- **UC-08 (Наблюдаемость и аудит безопасности):** Во время работы агента пользователь видит в UI живой бейдж активного контура (`Seatbelt` / `Micro-VM` / `Shadow`). При любой блокировке (SSRF, выход за границы workspace, DLP-срабатывание, DOM-инъекция) пользователь открывает `Diagnostics → Security Audit` и видит хронологию событий с причиной и временем.

---

## 6. Критерии приёмки (Acceptance Criteria)

- **AC-01 (3 режима и обратная совместимость):** `AgentLocalPermissionMode.allCases` содержит ровно `[.requestReview, .defaultMode, .turbo]`. Декодирование JSON со значением `"autoApprove"` возвращает `.defaultMode`. Переключение режимов не меняет `toolsSignatureHash` (100% KV-cache инвариантность).
- **AC-02 (Контракт `SandboxRuntimePort` и OCI Micro-VM):** Оба бэкенда (`SeatbeltSandboxRuntime`, `AppleContainerSandboxRuntime`) реализуют `SandboxRuntimePort` (`createSession` / `execute` / `snapshotWorkspace` / `destroySession`). В `preferMicroVM` при отсутствии образа возвращается `.microVMRuntimeUnavailable` (fail-closed, `0` откатов в Seatbelt).
- **AC-03 (Entitlements и Periphery Clean):** Файл `App/Resources/AgenticFactoryApp.entitlements` содержит `com.apple.security.virtualization = true`; из `.periphery.yml` удалена строка `EngineSandbox/MicroVM/**`; в кодовой базе `0` URL/SHA-256 заглушек `releases.mcp-coop.dev`.
- **AC-04 (Zero-Secret Gateway):** Unit/интеграционный тест подтверждает: (а) в `ENV` дочернего процесса отсутствует реальный секрет из Keychain; (б) запрос на `127.0.0.1:<port>/vault/<service>` с валидным placeholder-токеном подставляет реальный заголовок к целевому HTTPS-хосту; (в) запрос с неверным токеном или на запрещённый/приватный IP блокируется и порождает `SecurityAuditEvent.secretExfiltrationAttempt`.
- **AC-05 (Output DLP Redaction):** Строки с паттернами `ghp_*`, `sk-*`, `AKIA*`, JWT и PEM private keys в `stdout`, `stderr` и DOM-снимках заменяются на `[REDACTED:<kind>]` до попадания в `AgentToolResult` и `events-*.jsonl`, с записью `.dlpSecretRedacted` в `SecurityAuditLog`.
- **AC-06 (Квоты и отсутствие зомби-процессов):** При превышении `commandTimeoutSeconds` дочерний процесс и все его потомки (process group) гарантированно завершаются; вывод свыше `maxOutputBytes` детерминированно обрезается с флагом `truncated = true`; событие `.quotaExceeded` фиксируется в аудите.
- **AC-07 (Усиленный `[SA-4]` Browser):** Навигация на `file://`, `javascript:` и домены из `blockedDomains` блокируется; при непустом `allowedDomains` сторонние домены отклоняются; при `BrowserDownloadPolicy.denyAll` любая загрузка отменяется до записи на диск.
- **AC-08 (Security Audit & UI):** `SecurityAuditLedgerStore` пишет JSONL с правами `0o600` (без хранения реальных секретов). В `FeatureSettings` работают 3 режима, карточка OCI Micro-VM (статус/скачать/удалить), квоты, управление Egress/Browser allowlist; в UI отображается живой бейдж контура; в `FeatureDiagnostics` отображается поток `SecurityAuditEvent`. Все новые элементы имеют `AppAccessibilityIDs` и полный паритет `en`/`ru` в `Localizable.xcstrings`.
- **AC-09 (Архитектура и 6-контурный Quality Gate):** `make verify` завершается **10/10 PASS**: `0` ошибок `kit_audit_engine` (`<= 500` строк/файл, `ABOUTME`, DAG), `0` ошибок/ворнингов `03-context-check --strict`, `0` нарушений `SwiftFormat --lint` и `SwiftLint --strict`, `100%` зелёные `swift test` (включая новые сьюты для `ZeroSecretGateway`, `OutputDLP`, `Quotas`, `BrowserPolicy`, `SecurityAudit`, `3-Mode Gate`, `OCIImageManager`), `0` ворнингов `xcodebuild` (`SE-0458`), `0` мёртвого кода в `Periphery --strict`.

---

## 7. Осознанные исключения (YAGNI Non-Goals)

В рамки этой спецификации **не входят**:
1. **Локальный MITM TLS Proxy с самоподписанным Root CA** — заменён более чистым и безопасным `ZeroSecretGatewayService` (Local Reverse-Proxy).
2. **Самостоятельная сборка и хостинг кастомного ядра Linux (`vmlinuz` / `initramfs`)** — заменена на стандартные OCI-образы через Apple `Containerization`.
3. **Реализация удалённого облачного адаптера `OpenSandbox` (Kubernetes / E2B / Daytona)** — сейчас закладывается только совместимый протокол `SandboxRuntimePort` в `Domain`, чтобы в будущем подключить облачный раннер без переписывания ядра.
4. **Экспорт аудит-лога во внешние корпоративные SIEM (Splunk / Datadog)** — достаточно локального `0o600` JSONL-журнала и экрана `FeatureDiagnostics`.
