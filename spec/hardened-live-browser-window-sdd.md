# SDD: Hardened Live Browser Window (XL) — `[SA-4]` Viewport, Split-Horizon & OWASP/NIST Isolation

- **Status:** Draft (Approved via `/grill-me`)
- **Date:** 2026-11-24
- **Target Release:** `AgenticFactoryKit` (macOS 26.0+, Swift 6.4, `.strictMemorySafety()` `SE-0458`)
- **Affected Modules:** `Domain`, `EngineSandbox`, `DesignSystem`, `PresentationState`, `FeatureDiagnostics`, `AppComposition`, `EngineSandboxTests`, `PresentationStateTests`
- **Reference Contracts:** `.context/entities/contracts/con-hardened-browser-split-horizon.md`, `AGENTS.md`

---

## 1. Executive Summary & Goals

Сейчас модальное окно браузера (`BrowserTakeoverModalWidget`) отображает только текстовую сводку `<browser_host_facts>` и переключатель флага `Takeover` без самого живого `WKWebView`. В результате пользователь не может:
- наблюдать за работой `[SA-4] Browser` в реальном времени;
- реально пройти авторизацию (SSO/2FA), оплату или CAPTCHA руками при срабатывании Human Handoff;
- проверять локальный dev-сервер (`localhost:<port>`) на разных разрешениях экрана (Desktop / Tablet / Mobile).

**Цель данной спецификации:** превратить окно браузера в эталонный **XL Live Browser Modal** (`1160×740`), объединяющий:
1. **Индустриальный UX уровня Antigravity / Claude Code / Operator:** живой `WKWebView` с защитным режимом `Observe (Read-Only)` и мгновенным переключением в `Takeover (Interactive)`, адресной строкой, нативной WebKit-телеметрией (HTTPS/TLS, прогресс загрузки, HTTP-статус, время загрузки в `ms`) и адаптивным просмотром (`Desktop / Tablet / Mobile`).
2. **Эталонную безопасность уровня OWASP Agentic (`ASI01/ASI02`), NIST AI Agent Standards и AAIF:** эфемерное хранилище, жёсткий запрет камеры/микрофона/fullscreen/уведомлений, сброс контекста при переключении `Split-Horizon`, обязательная проверка `Egress Allowlist` даже для ручных переходов пользователя и поповер host-verified аудита.
3. **Строгую Чистую / Гексагональную архитектуру (`SOLID`, `DRY`, `KISS`, `YAGNI`, `Zero-Hardcode`, `SSOT`):** нулевая утечка `WebKit` и `EngineSandbox` в `Domain`, `PresentationState` и `FeatureDiagnostics`.

---

## 2. Business Use Cases

| ID | Название | Актор | Сценарий | Ожидаемый результат |
| :--- | :--- | :--- | :--- | :--- |
| **UC-1** | **Наблюдение за агентом в реальном времени** | Пользователь + `[SA-4]` | Пользователь открывает окно браузера, пока `[SA-4] Browser` читает документацию или тестирует `localhost`. | Окно открывается в размере **XL** в режиме **Наблюдение (Read-Only)**. Живая страница видна в реальном времени, клики пользователя заблокированы защитным щитом (`allowsHitTesting(false)`), чтобы случайно не сбить агента. |
| **UC-2** | **Автоматический Human Handoff (Логин / 2FA / Оплата / CAPTCHA)** | `[SA-4]` → Пользователь | `[SA-4]` встречает форму входа, платёжный шлюз или антибот-проверку. | Агент немедленно останавливается; окно браузера открывается автоматически с предупреждающим баннером (причина + домен). Пользователь переключает свитчер в **Управление (Takeover)**, проходит шаг руками на живой странице и нажимает **«Продолжить агента»**. |
| **UC-3** | **Завершение перехвата (`Resume Agent`)** | Пользователь | Пользователь завершил ручной шаг в режиме `Takeover` и нажал **«Продолжить агента»**. | Снимается `pendingHandoff`, окно переключается обратно в `Observe (Read-Only)`, в активную сессию чата/оркестрации отправляется сигнал продолжения (пользователь может остаться наблюдать или закрыть модалку). |
| **UC-4** | **Ручной старт на пустой сессии (`External Web` / `Localhost`)** | Пользователь | Агент ещё не открывал браузер; пользователь сам открывает окно и вводит `https://...` или `http://localhost:3000`. | Вместо статичной заглушки пользователь вводит URL в адресную строку (или выбирает быстрый переход). Система инициализирует эфемерную сессию, применяет нужный горизонт и загружает страницу. |
| **UC-5** | **Безопасное переключение горизонта вручную** | Пользователь | В открытом браузере с `External Web` пользователь вводит `http://localhost:5173` (или наоборот). | Браузер определяет смену горизонта, **полностью очищает эфемерный `WKWebsiteDataStore`** (куки/localStorage/кэш не переносятся между интернетом и `localhost`), пересобирает `WKContentRuleList` + прокси и загружает новый адрес. Агент `[SA-4]` по-прежнему не имеет права самовольно менять горизонт. |
| **UC-6** | **Адаптивный просмотр (Desktop / Tablet / Mobile)** | Пользователь | Пользователь проверяет вёрстку `localhost` или внешнего сайта на разных экранах. | В нижней панели пользователь переключает свитчер `Desktop | Tablet | Mobile`. Область `WKWebView` центрируется в рамке (`Fill` / `768pt` / `390pt`), а для `Tablet` и `Mobile` применяется соответствующий мобильный `User-Agent` (с сохранением единой сессии). |
| **UC-7** | **Аудит безопасности и сброс эфемерной сессии** | Пользователь | Пользователь кликает по щиту безопасности в шапке. | Открывается поповер с host-verified списком: посещённые домены, заблокированные домены, скачанные в карантин файлы, маркеры Prompt Injection и кнопка **«Сбросить куки и сессию»** (мгновенная очистка эфемерного состояния). |
| **UC-8** | **Скриншот в артефакты сессии** | Пользователь | Пользователь нажимает кнопку **«Скриншот»** в нижней панели. | Снимается PNG-снимок текущего состояния `WKWebView` (с учётом активного viewport), сохраняется в карантин `SessionArtifactStore` (`0o600`), появляется в списке артефактов диагностики с коротким визуальным подтверждением в окне. |
| **UC-9** | **Открыть в системном браузере по умолчанию** | Пользователь | Пользователь хочет открыть текущую страницу в своём основном браузере macOS (Safari/Chrome/Arc). | Пользователь нажимает кнопку **«Открыть в браузере»** в нижней панели. Если текущий URL имеет разрешённую схему (`http`/`https`), он открывается в системном браузере по умолчанию без переноса эфемерных кук песочницы. |

---

## 3. UI / UX Layout & DesignSystem Contract

### 3.1 Контейнер и структура XL-модалки

Используется существующий `DSModalFrame` с параметрами:
- `size: .extraLarge` (`1160 × 740`, уже определён в `DSModalFrame.swift`)
- `scrollsContent: false` (весь скроллинг принадлежит живому `WKWebView`)

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ [🌐 Браузер песочницы]                                                   [✕] │
├──────────────────────────────────────────────────────────────────────────────┤
│ HEADER (Compact Pro Bar)                                                     │
│ [◀][▶][↻] │ [🔒 https://docs.swift.org/swift-book  ] │ [🌐 Web] [200 · 312ms] [🛡 2] │
│ ━━━━━━━━━━━━━━━ (тонкая полоска estimatedProgress 2pt при загрузке) ━━━━━━━━ │
├──────────────────────────────────────────────────────────────────────────────┤
│ [⚠ Требуется участие пользователя: Авторизация / SSO · accounts.example.com] │ (только при pendingHandoff)
├──────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│                     LIVE WKWEBVIEW CANVAS                                    │
│        • Desktop: заполняет всю доступную область (Fill)                     │
│        • Tablet:  центрированная рамка 768pt + подпись размера               │
│        • Mobile:  центрированная рамка 390pt + подпись размера               │
│        • В режиме Observe: Read-Only shield (allowsHitTesting = false)       │
│          + ненавязчивая тонкая рамка-индикатор и тултип                      │
│        • Пустое состояние (если URL ещё нет): DSEmptyState с подсказкой      │
│          ввести URL в шапке                                                  │
│                                                                              │
├──────────────────────────────────────────────────────────────────────────────┤
│ FOOTER (Control Dock)                                                        │
│ [👁 Наблюдение | ✋ Управление]  [🖥 Desktop | 📱 Tablet | 📲 Mobile]  [📷] [↗] [▶ Продолжить] [■ Закрыть] │
│ Подпись режима: «Только просмотр — агент управляет страницей» / «Интерактивный перехват» │
└──────────────────────────────────────────────────────────────────────────────┘
```

### 3.2 Компоненты `DesignSystem` (DRY / Zero-Hardcode)

- **Свитчеры в нижней панели:** используется существующий `DSSegmentedControl` (`DSSegmentItem` с иконкой SF Symbol из `AppSymbols` + локализованным текстом из `AppStrings`, как на референсе `[Agents | Models]`).
  1. **Mode Switcher (`BrowserInteractionMode`):** `observe` (`Наблюдение` / `Observe`) | `takeover` (`Управление` / `Takeover`). Под/рядом с контролом — однострочное динамическое описание активного режима.
  2. **Viewport Switcher (`BrowserViewportPreset`):** `desktop` (`Desktop`) | `tablet` (`Tablet`) | `mobile` (`Mobile`).
- **Шапка (Pro Header):**
  - Навигация: кнопки `Back`, `Forward`, `Reload / Stop` в стиле `.buttonStyle(.ds(.bare(...)))` с отключением по `canGoBack` / `canGoForward`.
  - Адресная строка: `DSTextField` с ведущей иконкой TLS-замка (`hasOnlySecureContent` → зелёный/нейтральный замок; HTTP на `localhost` → иконка локального сервера; небезопасный HTTP → предупреждение). В режиме `Observe` адресная строка доступна для копирования, а при вводе URL и нажатии `Enter` автоматически инициирует переход (с переводом фокуса и соблюдением `Split-Horizon`).
  - Полоска прогресса: `2pt` линия с `theme.accentPrimary` по `estimatedProgress` (скрывается, когда `!isLoading`).
  - Бейджи справа:
    - **Horizon Badge:** `Web` / `Local :3000` (`DSBadge`).
    - **Performance Pill:** `200 · 312 ms` (цвет тона: `2xx` → neutral/success, `4xx` → warning, `5xx` → danger; скрыт до первой загрузки).
    - **Security Audit Shield Button:** кнопка с иконкой щита и индикатором тревоги (красный бейдж, если `blockedOrigins > 0` или `detectedInjectionSignals > 0`). По клику открывает **Security Audit Popover** (`visitedOrigins`, `blockedOrigins`, `quarantinedDownloadPaths`, `detectedInjectionSignals` + кнопка «Сбросить куки и сессию»).
- **Нижняя панель (Footer):**
  - Кнопка **«Скриншот»** (`AppSymbols` + тултип; показывает краткое подтверждение «Сохранено в артефакты» на 2 сек).
  - Кнопка **«Открыть в браузере»** (`AppSymbols` + тултип; открывает текущий `http`/`https` URL в системном браузере macOS по умолчанию, отключена при `about:blank` или пустом URL).
  - Кнопка **«Продолжить агента»** (видна и подсвечена `.accent`, когда `pendingHandoff != nil`).
  - Кнопка **«Закрыть сессию»** (`.danger` pill, закрывает `WKWebView`, очищает эфемерные данные и закрывает модалку).
- **Локализация и доступность:** 100% строк в `AppStrings+BrowserHorizon.swift` + `Localizable.xcstrings` (полный EN/RU паритет), 100% идентификаторов в `AppAccessibilityIDs+Diagnostics.swift`.

---

## 4. Security & Isolation Architecture (OWASP / NIST / AAIF Gold Standard)

Дополнительно к уже реализованному контракту `con-hardened-browser-split-horizon.md` (C1–C6) вводятся **5 новых гарантий (C7–C11)**:

- **C7 (Hardware, Media & Fullscreen Lockdown):**
  - В `WKUIDelegate` жёстко отклоняются запросы камеры и микрофона (`webView(_:requestMediaCapturePermissionFor:...)` → `.deny`).
  - `configuration.preferences.isElementFullscreenEnabled = false` — страница не может перехватить полноэкранный режим macOS (защита от UI-спуфинга / clickjacking).
  - Заблокированы JS-диалоги (`alert`/`confirm`/`prompt` не вешают главный поток — в `Observe` возвращают безопасный отказ, в `Takeover` обрабатываются безопасно без блокировки окна).
- **C8 (Zero Cross-Horizon Leakage on Manual Switch):**
  - При переключении между `.externalWeb` и `.localDevPreview(port:)` (по инициативе пользователя в адресной строке) выполняется **полная замена/очистка `WKWebsiteDataStore.nonPersistent()`** (удаление всех cookies, localStorage, IndexedDB, кэша) до применения нового `WKContentRuleList` и `ProxyConfiguration`.
  - Для агента `[SA-4]` переключение горизонта остаётся строго явным и контролируемым политикой `BrowserSplitHorizonPolicy`.
- **C9 (Non-Bypassable Policy for Human Navigation):**
  - Любой URL, введённый пользователем в адресную строку окна, проходит через тот же пайплайн `BrowserSplitHorizonPolicy.validateNavigationURL` и `SandboxEgressProxyService` + `authorizeEgressDomain` (allowlist проекта → правила сессии → модалка `.networkDomainConfirmation`). Никакого «обходного» прямого `webView.load()` в обход политик не существует.
- **C10 (Ephemeral Session Reset):**
  - Пользователь может в любой момент нажать «Сбросить куки и сессию» в поповере аудита — очищаются все данные `WKWebsiteDataStore.nonPersistent()`, обнуляется история переходов и сбрасывается `pendingHandoff`.
- **C11 (Host-Verified Read-Only Shield):**
  - В режиме `Observe` живой `WKWebView` визуально виден, но интерактивный ввод пользователя заблокирован на уровне хост-контейнера (`allowsHitTesting(false)`), исключая случайные клики во время работы `[SA-4]`.

---

## 5. Clean & Hexagonal Architecture Design

### 5.1 Строгое разделение слоёв (Zero Leakage)

```mermaid
flowchart LR
    UI["FeatureDiagnostics\n(BrowserTakeoverModalWidget +\nHeader / Footer / AuditPopover)"]
    STATE["PresentationState\n(DiagnosticsStore +\nDiagnosticsActionPort)"]
    DOMAIN["Domain\n(BrowserViewportPreset,\nBrowserInteractionMode,\nBrowserPageTelemetrySnapshot)"]
    APP["AppComposition\n(WorkbenchModalHostModifier +\nBrowserWebViewHostRepresentable +\nLiveOrchestrationAndInspectorPorts)"]
    SANDBOX["EngineSandbox\n(HardenedWebViewSessionController +\nBrowserSessionRegistry +\nBrowserSplitHorizonPolicy)"]

    UI --> STATE
    UI --> DOMAIN
    STATE --> DOMAIN
    APP --> UI
    APP --> STATE
    APP --> SANDBOX
    SANDBOX --> DOMAIN
```

**Ключевой инвариант (DIP):** `FeatureDiagnostics` **никогда** не импортирует `WebKit` или `EngineSandbox`.
`BrowserTakeoverModalWidget` принимает дженерик-слот `@ViewBuilder viewportContent: () -> ViewportContent` (по умолчанию `EmptyView` для превью/тестов). В `AppComposition` (`WorkbenchModalHostModifier`) в этот слот передаётся тонкий `NSViewRepresentable` (`BrowserWebViewHostRepresentable`), который безопасно монтирует `WKWebView` из `BrowserSessionRegistry.session(for:)` на `@MainActor`, без утечки WebKit в фиче-модуль.

### 5.2 Модели и контракты по модулям

#### 1. `Domain` (чистые `Sendable` Value Objects, `0` UI/WebKit)
- `BrowserInteractionMode: String, CaseIterable, Sendable, Equatable` — `.observe`, `.takeover`.
- `BrowserViewportPreset: String, CaseIterable, Sendable, Equatable` — `.desktop`, `.tablet`, `.mobile`, со свойствами-токенами (SSOT):
  - `viewportWidth: Double?` (`nil` = fill, `768`, `390`)
  - `viewportHeight: Double?` (`nil` = fill, `1024`, `844`)
- `BrowserPageTelemetrySnapshot: Sendable, Equatable`:
  - `pageTitle: String?`
  - `isLoading: Bool`
  - `estimatedProgress: Double` (`0.0 ... 1.0`)
  - `canGoBack: Bool`
  - `canGoForward: Bool`
  - `hasOnlySecureContent: Bool`
  - `lastHTTPStatusCode: Int?`
  - `lastLoadDurationMs: Int?`
- Расширение `HardenedWebViewSessionControlling` (без утечки `WebKit`):
  - `var pageTelemetry: BrowserPageTelemetrySnapshot { get }`
  - `var activeViewportPreset: BrowserViewportPreset { get }`
  - `func navigateByUser(to url: URL) async throws` *(с авто-определением и безопасной очисткой при смене горизонта)*
  - `func goBack() async` / `func goForward() async` / `func reloadOrStop() async`
  - `func setViewportPreset(_ preset: BrowserViewportPreset) async`
  - `func resetEphemeralData() async`
  - `func resumeFromHandoff() async`

#### 2. `EngineSandbox` (`HardenedWebViewSessionController` + делегаты)
- **WebKit Telemetry Observer** (в отдельном расширении `HardenedWebViewSessionController+Telemetry.swift`, соблюдая лимит `<= 500` строк на файл):
  - KVO-наблюдение за `estimatedProgress`, `isLoading`, `canGoBack`, `canGoForward`, `title`, `url`, `hasOnlySecureContent` (с корректной отменой в `deinit` и публикацией через callback `onTelemetryUpdated`).
  - Замер времени загрузки через `ContinuousClock.now` (`didStartProvisionalNavigation` → `didFinish` / `didFail`).
  - Перехват `HTTPURLResponse.statusCode` в `webView(_:decidePolicyFor:decisionHandler:)` для `isForMainFrame`.
- **Viewport & User-Agent Adaptation** (`HardenedWebViewSessionController+Viewport.swift`):
  - Хранит константы `User-Agent` (Desktop default `nil` / Tablet iPad Safari / Mobile iPhone Safari) в `MicroVMAndBrowserTokens.swift` (Zero-Hardcode).
  - При смене `BrowserViewportPreset` обновляет `webView.customUserAgent` и мягко перезагружает текущую страницу, если URL уже загружен.
- **Hardening Upgrades** (`HardenedWebViewSessionController+Delegates.swift`):
  - `configuration.preferences.isElementFullscreenEnabled = false`.
  - `webView(_:requestMediaCapturePermissionFor:initiatedByFrame:type:decisionHandler:)` → `decisionHandler(.deny)`.
  - `resetEphemeralData()` → `WKWebsiteDataStore.nonPersistent()` очистка всех типов данных (`WKWebsiteDataStore.allWebsiteDataTypes()`), сброс `pendingHandoff` и `backForwardList` через `about:blank`.
  - `navigateByUser(to:)` → определяет целевой горизонт (`http://localhost:<port>` / `http://127.0.0.1:<port>` → `.localDevPreview(port:)`, иначе `.externalWeb`); если горизонт изменился, сначала вызывает `resetEphemeralData()`, затем `setHorizonMode(...)`, затем стандартный `navigate(to:)` с полной проверкой `Split-Horizon` и `domainAuthorizer`.

#### 3. `PresentationState` (`DiagnosticsStore` + `DiagnosticsActionPort`)
- Новые поля в `DiagnosticsStore`:
  - `browserPageTelemetry: BrowserPageTelemetrySnapshot`
  - `browserViewportPreset: BrowserViewportPreset = .desktop`
  - `browserInteractionMode: BrowserInteractionMode` (синхронизировано с `isBrowserTakeoverActive`)
  - `lastScreenshotFeedbackAt: Date?` (для краткого подтверждения сохранения скриншота)
- Новые слоты в `DiagnosticsActionPort` (struct-witness):
  - `navigateBrowser: (UUID, String) async throws -> Void`
  - `browserGoBack / browserGoForward / browserReloadOrStop: (UUID) async -> Void`
  - `setBrowserViewportPreset: (UUID, BrowserViewportPreset) async -> Void`
  - `captureBrowserScreenshot: (UUID) async throws -> AgentArtifactItem`
  - `openBrowserInDefaultBrowser: (URL) async -> Void` *(валидирует схему `http`/`https`, открывает через `NSWorkspace.shared.open` на стороне `AppComposition`)*
  - `resetBrowserEphemeralSession: (UUID) async -> Void`
  - `resumeBrowserFromHandoff: (UUID) async throws -> Void`

#### 4. `FeatureDiagnostics` (`Browser/` — модульная декомпозиция `<= 500` строк/файл)
- `BrowserTakeoverModalWidget.swift` — основной XL-каркас (`DSModalFrame(size: .extraLarge, scrollsContent: false)`), компонующий Header, Handoff Banner, Viewport Canvas (с центрированием под `Desktop/Tablet/Mobile` и Read-Only щитом) и Footer.
- `BrowserHeaderBarView.swift` — навигация (`◀ ▶ ↻`), адресная строка с TLS-замком, полоска прогресса, бейдж горизонта, HTTP-статус + `ms`, кнопка щита безопасности.
- `BrowserFooterBarView.swift` — сегментный свитчер `[Наблюдение | Управление]` с описанием, сегментный свитчер `[Desktop | Tablet | Mobile]`, кнопки `Скриншот`, `Продолжить агента`, `Закрыть сессию`.
- `BrowserSecurityAuditPopover.swift` — детальный список `visitedOrigins`, `blockedOrigins`, `quarantinedDownloadPaths`, `detectedInjectionSignals` и кнопка «Сбросить куки и сессию».

#### 5. `AppComposition` (Composition Root & AppKit/WebKit Bridge)
- `BrowserWebViewHostRepresentable.swift` — минимальный `NSViewRepresentable` (`@MainActor`), привязывающий `WKWebView` из `BrowserSessionRegistry` к SwiftUI-контейнеру (корректно отсоединяя от предыдущего `superview` / offscreen-окна для скриншотов без утечек памяти и layout-циклов).
- `RuntimeEventStreamBinder.swift` — пробрасывает `onTelemetryUpdated` в `workbench.diagnostics.applyBrowserPageTelemetry(...)`.
- `LiveOrchestrationAndInspectorPorts+Inspector.swift` — связывает все новые замыкания `DiagnosticsActionPort` с `BrowserSessionRegistry` и триггером продолжения сессии после handoff.

---

## 6. Acceptance Criteria

### Функциональные и UX-критерии
- **AC-1 (XL Live Viewport):** Модалка браузера открывается в размере `.extraLarge` (`1160×740`) с отображением живого `WKWebView` внутри без внешнего скролла модалки.
- **AC-2 (Observe vs Takeover):** По умолчанию окно открывается в режиме `Observe` (`allowsHitTesting(false)` на полотне страницы). Переключение сегментного свитчера в `Takeover` немедленно разрешает клики, скролл и ввод текста на странице; подпись под свитчером отражает текущий режим.
- **AC-3 (Header Telemetry):** В шапке отображаются: работающие кнопки `Назад`/`Вперёд`/`Обновить-Стоп`, URL с иконкой TLS/HTTPS, тонкая полоска прогресса во время загрузки, бейдж горизонта (`Web` / `Local :port`), HTTP-статус и время загрузки в миллисекундах (`ms`).
- **AC-4 (Responsive Viewport Switcher):** Свитчер `[Desktop | Tablet | Mobile]` в нижней панели переключает отображение между полной шириной (`Desktop`), центрированной рамкой `768pt` (`Tablet`) и `390pt` (`Mobile`) с применением соответствующего `User-Agent`.
- **AC-5 (Manual Start on Empty Session):** Если `[SA-4]` ещё не открывал браузер, пользователь может открыть окно вручную, ввести URL (внешний `https://` или `http://localhost:<port>`) в адресной строке и увидеть загруженную страницу.
- **AC-6 (Screenshot to Artifacts):** Кнопка «Скриншот» сохраняет PNG в `SessionArtifactStore` (`0o600`), артефакт мгновенно появляется во вкладке «Артефакты», а пользователь видит короткое визуальное подтверждение.
- **AC-7 (Handoff → Takeover → Resume Agent):** При автоматическом открытии по `onHandoffTriggered` отображается баннер причины handoff и кнопка «Продолжить агента». После прохождения шага и нажатия «Продолжить агента» `pendingHandoff` очищается, режим возвращается в `Observe`, а агент получает сигнал на продолжение.
- **AC-8 (Open in Default Browser):** Кнопка «Открыть в браузере» в нижней панели открывает текущий `http`/`https` URL в системном браузере macOS через `DiagnosticsActionPort` (без утечки `AppKit` в `FeatureDiagnostics`) и отключена при пустом URL, `about:blank` или невалидной схеме.

### Критерии безопасности (OWASP / NIST / AAIF)
- **AC-9 (Media & Fullscreen Lockdown):** Запросы камеры/микрофона автоматически отклоняются (`.deny`), `isElementFullscreenEnabled == false`, `isInspectable == false`, `javaScriptCanOpenWindowsAutomatically == false`.
- **AC-10 (Cross-Horizon Data Wipe):** Переход пользователя из `External Web` в `Local Dev Preview` (или обратно) очищает эфемерный `WKWebsiteDataStore` до загрузки новой страницы.
- **AC-11 (Policy Enforcement on Human URLs):** Ввод нового внешнего домена пользователем в адресной строке проходит через `Split-Horizon` и `authorizeEgressDomain` (allowlist / модалка подтверждения), а запрещённые схемы (`file://`, `javascript:`, `data:`) блокируются.
- **AC-12 (Security Audit Popover & Reset):** Клик по щиту в шапке показывает все `visitedOrigins`, `blockedOrigins`, `quarantinedDownloadPaths`, `detectedInjectionSignals`; кнопка «Сбросить куки и сессию» очищает эфемерное хранилище и сбрасывает страницу на `about:blank`.

### Архитектурные и качественные критерии
- **AC-13 (Architecture & 6-Contour Gate):**
  - `0` импортов `WebKit`/`EngineSandbox` в `Domain`, `PresentationState`, `DesignSystem`, `FeatureDiagnostics`.
  - Каждый изменённый/новый `.swift`-файл `<= 500` строк, `function_body_length <= 55`, `0` магических чисел/строк, `100%` EN/RU локализация.
  - Новые unit-тесты в `EngineSandboxTests` и `PresentationStateTests` (`Swift Testing`: `@Suite`, `@Test`, `#expect`).
  - Синхронизирован `.context/` (`01 -> 02 -> 03 --strict`, `errors=0 | warnings=0`) и пройден `make verify` (`10/10`, `0` warnings).

---

## 7. Incremental Implementation Plan

1. **Phase 1 — Domain & Contracts:** добавить `BrowserInteractionMode`, `BrowserViewportPreset`, `BrowserPageTelemetrySnapshot` и расширить `HardenedWebViewSessionControlling`.
2. **Phase 2 — EngineSandbox Hardening & Telemetry:** добавить `HardenedWebViewSessionController+Telemetry.swift` и `+Viewport.swift`, закрыть media/fullscreen lockdown, реализовать `navigateByUser` с очисткой при смене горизонта, `resetEphemeralData`, `resumeFromHandoff` + покрыть тестами в `EngineSandboxTests`.
3. **Phase 3 — DesignSystem & PresentationState:** добавить EN/RU строки (`AppStrings+BrowserHorizon.swift` + `Localizable.xcstrings`), `AppSymbols`, `AppAccessibilityIDs`, расширить `DiagnosticsStore` и `DiagnosticsActionPort` + тесты в `PresentationStateTests`.
4. **Phase 4 — FeatureDiagnostics XL UI & AppComposition Bridge:** реализовать `BrowserHeaderBarView`, `BrowserFooterBarView`, `BrowserSecurityAuditPopover`, обновить `BrowserTakeoverModalWidget`, добавить `BrowserWebViewHostRepresentable` и связать всё в `AppComposition`.
5. **Phase 5 — Verification & Context Sync:** обновить `.context/` (`01 -> 02 -> 03 --strict`, `con-hardened-browser-split-horizon.md`), прогнать `make format && make verify` (`10/10`).
