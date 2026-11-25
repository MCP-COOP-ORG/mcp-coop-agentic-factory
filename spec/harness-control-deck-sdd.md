# SDD Спецификация: 5-зонный пульт конфигурации «Harness Control Deck» (`FeatureOrchestration` + `FeatureSettings` + `PresentationState` + `DesignSystem` + `Domain` + `EngineRuntime` + `AppComposition`)

> **Документ:** Feature & Architecture Specification (SDD)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26+, Swift 6.2+)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md)
> **Референсы смежных вкладок:** [pipeline-mission-control-sdd.md](pipeline-mission-control-sdd.md), [context-graph-mission-map-sdd.md](context-graph-mission-map-sdd.md), [telemetry-observatory-sdd.md](telemetry-observatory-sdd.md)
> **Стандарты конфигурации агентов:** AAIF (Agentic AI Foundation) — `AGENTS.md` (Rules), `SKILL.md` (Agent Skills), `MCP` (Model Context Protocol `2025-11-25`)
> **Контракт `.context/`:** [con-harness-control-deck.md](../.context/entities/contracts/con-harness-control-deck.md)
> **Статус:** `✅ Implemented — As-Built SSOT (5 горизонтальных лент с типографическим разделением без DSDivider, DSCardDragPinRail 20pt + 6-точечный грип, 3-строчные карточки без обрезки, хронологические Hooks без DnD, стабильные Rules/Skills)`
> **Дата:** `2026-11-21`

---

## 1. Резюме и цели (Executive Summary)

Вкладка **Harness** (`FeatureOrchestration/Harness`, вкладка `.harness` в `OrchestrationDeckWidget`) полностью перерабатывается из плоского одноколоночного списка с глобальными переключателями в **5-зонный интерактивный пульт конфигурирования агентов («Harness Control Deck»)**, выдержанный в едином визуальном языке `Pipeline Mission Control`, `Context Graph Mission Map` и `Telemetry Observatory`.

Ключевая продуктовая идея — **агенто-центричная конфигурация по стандартам AAIF**: пользователь выбирает конкретного агента (`[MA] Orchestrator` или субагента `[SA-1..N]`) в верхней ленте и мгновенно управляет всеми четырьмя слоями его обвязки — **`Rules` (`AGENTS.md`)**, **`Skills` (`SKILL.md`)**, **`Hooks` (`hooks.json`)** и **`MCP Servers`**, видя реальный токеновый вес, область действия (`Global` / `Local`) и режим `Progressive Disclosure` (`Eager <= 20` vs `Lazy`).

### Незыблемые архитектурные инварианты (`mcp-coop-architecture-v2-master-sdd.md`)
1. **Строгий DAG модулей:** `FeatureOrchestration`, `FeatureSettings`, `DesignSystem` и `PresentationState` **никогда не импортируют** `Engine*`, `PlatformServices` или соседние `Feature*`. Вся связь с `MCPSessionPool`, `MCPConnectorPresetCatalog`, `AgentCatalogStore` и файловой системой идёт строго через `Sendable` struct-witness порт `OrchestrationActionPort`, реализуемый в `AppComposition`.
2. **Честная конкурентность Swift 6.2 (`SE-0461`):** чистые алгоритмы сортировки, проекции наследования и расчёта бюджета контекста живут в `nonisolated` таргете `Domain`; реактивное состояние и SwiftUI-представления — в `@MainActor` таргетах (`PresentationState`, `DesignSystem`, `Feature*`); дисковый I/O (`agents.json`, `manifest.json`, `.mcp.json`), Keychain и сетевые вызовы MCP — строго в `@concurrent` хелперах `AppComposition`.
3. **100% `DesignSystem` и `Zero-Hardcode`:** ни одного сырого цвета, hex-литерала, локального `enum Symbols`, `.bordered`/`.borderedProminent`, `AnyView` или `ObservableObject`. Все примитивы (`DSToggle`, `DSChip`, `DSBadge`, `DSIconButton`, `DSSurfaceCard`, `DSBubbleTooltipSurface`, `DSPopoverContainer(surface: .nativeGlass)`, `DSModalFrame`) и 100% EN/RU-строки живут в `DesignSystem`.
4. **Когезивная модульность (No God Files):** каждый `.swift`-файл строго **`< 500` строк**, содержит 4-строчный заголовок `ABOUTME / ROLE / BOUNDARIES / CONTEXT` на русском языке и `0` `public`-объявлений за пределами `AppComposition`.
5. **100% переиспользование готового MCP-ядра:** в `EngineRuntime/MCP/` уже реализованы `MCPSessionPool`, `MCPSandboxStdioTransport` (Seatbelt), `MCPKeychainTokenStorage` (`OAuth 2.1 + PKCE`), `MCPConnectorPresetCatalog`, `MCPProgressiveDisclosureCompiler` и `MCPToolSchemaAdapter` (`internal import MCP`). Спецификация **не переписывает** ядро MCP, а выводит его полные возможности в UI через тонкую прослойку портов.

---

## 2. Целевые юзкейсы и Acceptance Criteria

### 2.1. Бизнес-юзкейсы (`UC-1 .. UC-6`)
- **`UC-1` — Выбор агента-фокуса и организация ленты агентов:** Пользователь видит в верхней полосе `[MA] Orchestrator` (всегда первый, закреплён) и субагентов `[SA-1..N]`. Клик по карточке агента плавно расширяет её с `200pt` до `300pt` с акцентной подсветкой и переключает нижние 4 зоны на конфигурацию этого агента; субагентов можно закреплять (`Pin`) и перетаскивать (`Drag & Drop`).
- **`UC-2` — Поагентное управление `Rules`, `Skills` и `Hooks`:** В трёх средних секциях (ровно по `5` плиток в ряд) пользователь независимым свитчером включает или выключает сущности для выбранного агента. У `[MA]` все сущности включены по умолчанию (`default-on`), но пользователь может вручную отключить лишнее; субагенты видят тот же каталог, но стартуют с безопасным минимальным набором (`default-off` поверх ролевого профиля).
- **`UC-3` — Progressive Disclosure (Hover → Click):** При наведении на любую плитку (`Rule`/`Skill`/`Hook`/`MCP`) появляется компактный Liquid Glass тултип (`DSBubbleTooltipSurface`) с кратким описанием и весом; клик по телу плитки (вне свитчера) открывает нативный `.popover`-паспорт (`DSPopoverContainer(surface: .nativeGlass)`) с полными деталями и действиями («Открыть файл», `Health Check`, `Auth`, `@Mention`).
- **`UC-4` — Полный цикл работы с `MCP Servers`:** В нижней горизонтальной ленте пользователь видит все MCP-серверы (с приоритетом `Pinned → Active → Inactive`), может добавить новый сервер кнопкой `+ Добавить` в начале или конце ленты (из пресетов `GitHub`/`Linear`/`Slack`/`Postgres`/`Sentry` или вручную с несколькими env-секретами и `OAuth 2.1`), проверить здоровье, авторизоваться в 1 клик и привязать сервер к выбранному агенту.
- **`UC-5` — Прозрачность бюджета контекста (AAIF):** На расширенной карточке активного агента (`300pt`) и в шапках секций пользователь видит реальный токеновый вес активных `Rules`, число подключённых `Skills`/`Hooks` и индикатор режима MCP (`Eager N/20` vs `Lazy Bridge`), чтобы избегать раздутия контекстного окна.
- **`UC-6` — Двухуровневая система дефолтных профилей ролей:** Локальные правки текущей сессии сохраняются в `manifest.json` (`Session Override`), а в расширенной карточке агента доступны действия «Сохранить как дефолт роли» (пишет базовый профиль в `~/.mcp-coop/config/agents.json`) и «Сбросить к дефолту роли» (очищает сессионное переопределение).

### 2.2. Acceptance Criteria (`AC-1 .. AC-10`)
- **`AC-1` (5-зонная вертикальная композиция):** Корневой экран делит доступную высоту на 5 зон поверх `theme.surfaceContent` без глобального вертикального скролла: Зона 1 `Agents` (`~15%`, min `84pt` / max `112pt`), Зоны 2–4 `Rules` / `Skills` / `Hooks` (`~70%`, три равные доли по `~23.3%`, каждая с независимым внутренним вертикальным скроллом при переполнении) и Зона 5 `MCP Servers` (`~15%`, min `88pt` / max `116pt`).
- **`AC-2` (Лента агентов `200pt ↔ 300pt`, `Pin` и `Drag & Drop`):** `[MA]` всегда первый (`pinnedLocked`, не перетаскивается). Субагенты используют единый с `Pipeline` алгоритм `Pinned → Unpinned` с горизонтальным Drag & Drop внутри своей группы. Выбранный агент анимируется до `300pt` (`DSAnimation.quick` / spring), получает акцентную обводку и раскрывает расширенную сводку (`~tok`, `Eager/Lazy`, бейдж `Override`, кнопки `Save Default` / `Reset`).
- **`AC-3` (5-колоночные сетки `Rules` / `Skills` / `Hooks`):** В каждой из трёх средних зон плитки располагаются строго в **5 равношироких колонок** (`LazyVGrid` из 5 `.flexible()` колонок с одинаковой высотой плитки в ряду). На стандартной высоте `1200×760` в каждой зоне ровно помещается 2 полных ряда (`10` плиток без обрезки пополам) с плавным `DSScrollEdgeFade` при наличии 3+ рядов.
- **`AC-4` (Информативность плиток и свитчер):** Каждая плитка содержит: название (1 строка), краткое описание/метаданные (1–2 строки: для `Rule` — `scope` + `~tok` + число секций; для `Skill` — 1-строчное описание + `scripts`/`refs`; для `Hook` — lifecycle-событие `PreToolUse`/`SessionStart` + число команд) и независимый `DSToggle`. Выключенные плитки сохраняют читаемость, но визуально приглушаются (`DSOpacity.muted`), чтобы активный харнесс считывался за 1 секунду.
- **`AC-5` (Поагентное наследование и двухуровневые конфиги):**
  - `[MA]` при отсутствии переопределений имеет `default-on` (все обнаруженные сущности включены), но любой свитчер можно выключить вручную.
  - Субагенты (`[SA-1..N]`) при отсутствии сохранённого `Role Default` имеют `default-off` (все свитчеры выключены); если пользователь задал `Role Default` в `agents.json`, новые сессии стартуют с него; локальные переключения в сессии записываются в `SessionWorkspaceSnapshot.disabledHarnessIDsByAgent` (`manifest.json`).
- **`AC-6` (Progressive Disclosure 1-в-1 с `Context` и `Telemetry`):** Hover (`~200 мс` дебаунс, `.pointingHandCursor()`) открывает неинтерактивный `DSBubbleTooltipSurface` с полным названием, кратким описанием и путём/токенами. Клик по телу плитки открывает нативный `.popover` (`DSPopoverContainer(surface: .nativeGlass)`): для `Rule` — оглавление заголовков, оценка токенов, путь и «Открыть файл» / `@Mention`; для `Skill` — полное описание, `allowedTools`, списки `scripts/` и `references/`, политика вызова AAIF и «Открыть файл»; для `Hook` — событие, matcher-паттерны, команды, таймауты и «Открыть `hooks.json`».
- **`AC-7` (Нижняя лента `MCP Servers` — двойной `+ Add` и 3-групповой порядок):** В самом начале и в самом конце горизонтального скролла размещается компактная карточка-кнопка `+ Добавить сервер`. Карточки серверов упорядочиваются детерминированным движком `HarnessMCPOrderEngine`: **`Pinned`** (свой DnD) → **`Active` (включённые для выбранного агента)** (свой DnD) → **`Inactive`** (свой DnD).
- **`AC-8` (Паспорт MCP-сервера и восстановление `con-old/`):** На карточке MCP отображаются: название, цветной индикатор статуса (`Connected` / `Auth Required` / `Connecting` / `Error` / `Idle`), бейдж транспорта (`Stdio` / `HTTP`), `scope` (`Local`/`Global`), счётчик `N tools`, кнопка `Pin` и `DSToggle` привязки к активному агенту. Клик открывает `.popover` (`DSPopoverContainer(surface: .nativeGlass)`) со списком `Tools` (с чипами `RO` / `Destructive`), списком `Resources`, кнопками `Health Check`, 1-клик `Keychain Secret` / `OAuth 2.1 Sign In`, `Edit` и `Delete`.
- **`AC-9` (Обновлённый редактор MCP-коннектора):** `MCPConnectorEditorModalWidget` (в `FeatureSettings/Editors/`) поддерживает: быстрый выбор готового пресета из `MCPConnectorPresetCatalog` (предзаполняет имя, транспорт, команду/URL и список нужных `envKeyNames`), редактирование **динамического списка нескольких env-секретов** (добавить/удалить ключ + статус «Сохранён в Keychain» / ввод нового значения) и выбор области `Local` / `Global`.
- **`AC-10` (Сквозное влияние на рантайм и гейты качества):** Переключение сущности для `[MA]` или `[SA-N]` реально учитывается `HarnessSystemPromptBuilder` и `MCPProgressiveDisclosureCompiler` при следующем ходе соответствующего агента и синхронизируется с чипами `[MA]` на вкладке `Pipeline`. Проходят `make audit` (`0 issues`), `swift test` (`100%`), `xcodebuild` (`0 warnings`) и `03-context-check.py --strict` (`errors=0 | warnings=0`).

---

## 3. UX/UI-композиция 5-зонного экрана (`1200×760`)

```text
┌────────────────────────────────────────────────────────────────────────────────────────┐
│ ЗОНА 1 (~15% | 96pt) — AGENTS RIBBON (горизонтальный скролл, Pin + DnD)                │
│ ┌───────────────────────────────────┐ ┌────────────────────┐ ┌────────────────────┐    │
│ │ ● [MA] Orchestrator   300pt (Act) │ │ [SA-1] Explorer 200│ │ [SA-2] Implem.. 200│ →  │
│ │ R:4 S:6 H:2 MCP:3 · ~2.4k tok     │ │ 📌 R:1 S:2 H:0 M:1 │ │    R:0 S:0 H:0 M:0 │    │
│ │ [Eager 14/20] [Save Def] [Reset]  │ │ Read-Only · Idle   │ │ Write · Idle       │    │
│ └───────────────────────────────────┘ └────────────────────┘ └────────────────────┘    │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ ЗОНА 2 (~23.3%) — RULES (4/4 · ~2.4k tok)                       [5 колонок × N рядов]  │
│ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐   │
│ │ AGENTS.md [●]│ │ swift.md  [●]│ │ ui.md     [●]│ │ sec.md    [●]│ │ global.md [○]│   │
│ │ Local · 1.2k │ │ Local · 420t │ │ Local · 380t │ │ Local · 290t │ │ Global · 150t│   │
│ └──────────────┘ └──────────────┘ └──────────────┘ └──────────────┘ └──────────────┘   │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ ЗОНА 3 (~23.3%) — SKILLS (6/6)                                  [5 колонок × N рядов]  │
│ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐   │
│ │ swift     [●]│ │ swiftui   [●]│ │ macos     [●]│ │ orch      [●]│ │ review    [○]│   │
│ │ Swift 6.2... │ │ Liquid Gl... │ │ AppKit/NSP...│ │ Subagents... │ │ PR audit...  │   │
│ └──────────────┘ └──────────────┘ └──────────────┘ └──────────────┘ └──────────────┘   │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ ЗОНА 4 (~23.3%) — HOOKS (2/2)                                   [5 колонок × N рядов]  │
│ ┌──────────────┐ ┌──────────────┐                                                      │
│ │ SessionSt [●]│ │ PreToolUs [●]│                                                      │
│ │ Local · 1 cmd│ │ Local · 2 cmd│                                                      │
│ └──────────────┘ └──────────────┘                                                      │
├────────────────────────────────────────────────────────────────────────────────────────┤
│ ЗОНА 5 (~15% | 96pt) — MCP SERVERS (горизонтальный скролл, Pinned → Active → Inactive) │
│ ┌────┐ ┌──────────────────────┐ ┌──────────────────────┐ ┌──────────────────────┐ ┌───┐│
│ │ +  │ │ ● GitHub  📌 [●]     │ │ ● Linear     [●]     │ │ ⚠ Postgres   [○]     │ │ + ││
│ │Add │ │ HTTP · Local · 12 t  │ │ HTTP · Glob · 8 t    │ │ Stdio · Auth Req     │ │Add││
│ └────┘ └──────────────────────┘ └──────────────────────┘ └──────────────────────┘ └───┘│
└────────────────────────────────────────────────────────────────────────────────────────┘
```

### Детали визуальной спецификации (`DesignSystem` LEGO)

| Элемент | Геометрия / Параметры | Примитивы и токены `DesignSystem` |
| :--- | :--- | :--- |
| **Корневой фон и разделители** | 5 вертикальных слотов, `GeometryReader` только на корневом хосте для пропорций `15% / 70% / 15%` (без циклов перерасчёта, с `minHeight` гардами) | `theme.surfaceContent`, `DSDivider()`, `DSSpacing.sm` / `DSSpacing.md` |
| **Карточка агента** | Неактивная: `200×76pt`; активная: `300×76pt`; плавный переход `.animation(DSAnimation.springStandard, value: selectedAgentTag)` | `DSSurfaceCard`, `DSActivityRing`, `DSBadge`, `DSChip`, `DSIconButton(variant: .chromeless)` для `Pin` (`45°`) |
| **Плитка `Rule` / `Skill` / `Hook`** | `5` равных колонок (`GridItem(.flexible(), spacing: DSSpacing.sm)`), фиксированная высота ячейки `~62pt` (2 ряда + заголовок = ~154pt, идеально входит в ~23.3% окна `760pt`) | `DSSurfaceCard(padding: DSSpacing.sm)`, `DSToggle` (compact), `DSBadge` (`Local`/`Global`), `theme.accent` для активной рамки |
| **Hover Tooltip** | Задержка `200 мс`, не перехватывает клики (`.allowsHitTesting(false)`), отображает заголовок, краткое описание, `scope` и вес в токенах | `DSBubbleTooltipSurface`, `.pointingHandCursor()` |
| **Click Popover (Паспорт)** | Нативный `.popover(isPresented:arrowEdge:)`, максимальная высота тела `360pt` со скроллом при переполнении | `DSPopoverContainer(surface: .nativeGlass)`, `DSChip`, `DSButton`, `DSDivider` |
| **Карточка `MCP Server`** | Ширина `228pt`, высота `78pt`; кнопки `+ Add` в начале и конце шириной `64pt` (пунктирная рамка `theme.borderSubtle` с `AppSymbols.plus`) | `DSSurfaceCard`, `DSBadge` (статус + транспорт), `DSToggle`, `DSIconButton` (`Pin`) |

### Информационная карта сущностей (Плитка → Hover → Popover-паспорт)

| Сущность | На плитке (взгляд за 1 с) | В Hover-тултипе (`~200 мс`) | В Click Popover-паспорте (`.nativeGlass`) |
| :--- | :--- | :--- | :--- |
| **Агент `[MA]` / `[SA]` (`200pt` → `300pt`)** | `200pt`: кольцо активности, тег `[MA]`/`[SA-N]`, имя роли, счётчики `R/S/H/M`, `Pin` (для `[SA]`). `300pt` (активный): добавляет `~tok` активных `Rules`, чип `Eager N/20` / `Lazy`, политику записи роли (`RO`/`Write`) и компактные кнопки `Save Default` / `Reset` (при наличии `Override`). | Полное название роли, описание из `SystemHarnessAgentRoleSpec` и статус (`Idle` / `Working` / `Sleeping`). | Не открывает отдельный поповер (клик выбирает и расширяет карточку до `300pt` как фокус экрана). |
| **`Rule` (`AGENTS.md`, `rules/*.md`)** | Заголовок файла (1 строка), `DSToggle`, строка метаданных: бейдж `Local`/`Global` + оценка `~tok` + число секций (`N sec`). | Заголовок, относительный `sourceDisplayPath`, `scope`, `estimatedTokens` и первые 2–3 заголовка `sectionHeadings`. | Полный `canonicalFilePath`, бейдж `Local`/`Global`, `estimatedTokens`, полный список `sectionHeadings`, статус привязки к текущему агенту, футер: **«Открыть файл»** и **`@Mention`**. |
| **`Skill` (`SKILL.md`, AAIF)** | Имя навыка (1 строка), `DSToggle`, 1-строчное описание (`description`), компактный бейдж `Local`/`Global` + число скриптов/справок при наличии. | Имя навыка, 2–3 строки `description`, `scope` и `pluginName` (если из плагина). | Полное `description`, политика вызова `AAIFSkillInvocationPolicy`, `compatibility`, списки `scripts/`, `references/`, `allowedTools`, путь к `SKILL.md`, футер: **«Открыть файл»** и **`@Mention`**. |
| **`Hook` (`hooks.json`)** | Имя lifecycle-события (`SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`), `DSToggle`, `scope` + `N cmd` + имя группы (`groupName`). | Событие, `groupName`, число команд и первый matcher/команда (в человекочитаемом виде). | Полный список команд (`commands`), `matchers`, `timeouts`, `scope`, предупреждение о SHA-256 верификации внешних скриптов, футер: **«Открыть `hooks.json`»**. |
| **`MCP Server`** | Индикатор статуса, `serverTitle`, `Pin`, `DSToggle`; строка 2: бейдж статуса (`Connected`/`Auth`/`Error`), транспорт (`Stdio`/`HTTP`), `scope`, `N tools`. | `serverTitle`, статус, транспорт, `scope`, число `tools` и `resources`, первые 3 имени инструментов. | Живой статус + кнопка **`Health Check`**, список **`Tools`** с чипами `RO` / `Destructive` и индикатором `Eager`/`Lazy`, список **`Resources`**, секция **авторизации** (быстрый ввод недостающих Keychain `envKeys` или кнопка **`OAuth 2.1 Sign In`**), футер: **`Edit`** (открывает `.mcpConnectorEditor`) и **`Delete`**. |

---

## 4. Целевая декомпозиция по слоям (`AgenticFactoryKit`)

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        LOP["LiveOrchestrationAndInspectorPorts\n(Per-Agent Harness, Role Defaults, MCP Presets/Health/OAuth, Open File)"]
        LPBG["LivePorts+BackgroundExecution\n(@concurrent agents.json / manifest.json / MCPSessionPool / NSWorkspace)"]
    end

    subgraph Features["FeatureOrchestration/Harness & FeatureSettings (@MainActor)"]
        HMW["HarnessAndMCPWidget\n(5-Zone Proportional Host)"]
        HAR["HarnessAgentsRibbonView\n(200pt ↔ 300pt, Pin + DnD, Budget & Role Defaults)"]
        HEG["HarnessEntitiesGridSectionView\n(5-Col Grid for Rules / Skills / Hooks + Fade Scroll)"]
        HET["HarnessEntityTileAndPopoverView\n(Tile + Toggle + Hover Bubble + Native Glass Passport)"]
        HMR["HarnessMCPRibbonView\n(Dual +Add, Pinned → Active → Inactive, Pin + DnD)"]
        HMP["HarnessMCPServerPopoverView\n(Tools RO/Destructive, Resources, Health, Auth/OAuth, Edit/Delete)"]
        MCE["MCPConnectorEditorModalWidget (FeatureSettings)\n(Preset Picker + Multi-Secret Keychain + Scope/Transport)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        OS["OrchestrationStore + OrchestrationStore+Harness\n(Selected Agent, Per-Agent Map, Role Defaults, MCP Order, Presets)"]
        MR["ModalRouter (.mcpConnectorEditor)"]
        DS["DesignSystem\n(DSBubbleTooltipSurface, DSPopoverContainer, DSToggle, AppStrings+Harness, A11y)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(HarnessControlDeckModels, HarnessDeckOrderAndProjectionEngine,\nSessionWorkspaceSnapshot.mcpRibbonSnapshot)"]
        ENG["EngineRuntime & EngineSandbox\n(MCPSessionPool, MCPConnectorPresetCatalog, AgentCatalogStore,\nHarnessSystemPromptBuilder, MCPProgressiveDisclosureCompiler)"]
    end

    LOP --> OS
    LOP --> LPBG --> ENG

    HMW --> HAR & HEG & HMR
    HEG --> HET
    HMR --> HMP
    HAR & HEG & HET & HMR & HMP & MCE --> OS
    HMR & HMP & MCE --> MR
    HAR & HEG & HET & HMR & HMP & MCE --> DS
    OS --> DOM
    ENG --> DOM
```

---

## 5. Архитектурный дизайн по модулям

### 5.1. `Domain` (`nonisolated`, Pure `Foundation`)

Максимально переиспользуются существующие доменные сущности (`HarnessCatalogSnapshot`, `HarnessEntityDescriptor`, `HarnessEntityPayload`, `MCPServerSessionSnapshot`, `MCPConnectorPresetDescriptor`, `SessionTileListSnapshot`, `SessionWorkspaceSnapshot`, `AgentManifestDescriptor`, `SystemHarnessAgentRoleSpec`) без дублирования моделей:

1. **Расширение `SessionWorkspaceSnapshot` (`Domain/Entities/AgentSessionManifest.swift`):**
   - Поле `disabledHarnessIDsByAgent: [String: [String]]?` **уже существует** в `SessionWorkspaceSnapshot` и обратно совместимо с `manifest.json`.
   - Добавляется опциональное поле `mcpRibbonSnapshot: SessionTileListSnapshot?` (декодирование через `decodeIfPresent`) для сохранения `Pin` и `Drag & Drop` порядка карточек MCP-серверов в сессии.
   - Для порядка агентов переиспользуется уже существующее поле `agentListSnapshot: SessionTileListSnapshot?` (общий порядок субагентов между `Pipeline` и `Harness` — Single Source of Truth).

2. **Новые чистые модели и движки (`Domain/ValueObjects/HarnessControlDeckModels.swift` и `HarnessDeckOrderAndProjectionEngine.swift`):**
   - **`HarnessAgentConfigurationSummary`** (`Sendable, Equatable`):
     - `actorTag: AgentActorTag`, `enabledRulesCount`, `totalRulesCount`, `enabledSkillsCount`, `totalSkillsCount`, `enabledHooksCount`, `totalHooksCount`, `enabledMCPCount`, `totalMCPCount`;
     - `estimatedRuleTokens: Int` — сумма `estimatedTokens` только включённых `Rules` для этого агента;
     - `activeMCPToolsCount: Int`, `isMCPLazyDisclosureActive: Bool` (`activeMCPToolsCount > SandboxTokens.mcpEagerToolsLimit`, т.е. `> 20`);
     - `hasSessionOverride: Bool` — отличается ли эффективный набор отключённых ID от `Role Default`.
   - **`HarnessEffectiveStateResolver`** (чистая `nonisolated` функция):
     - Входы: `actorTag`, `catalog: HarnessCatalogSnapshot`, `sessionDisabledByAgent: [AgentActorTag: Set<String>]`, `roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]`.
     - Правило разрешения (детерминированное, 100% тестируемое в `DomainTests`):
       1. Если в `sessionDisabledByAgent[actorTag]` есть явная запись текущей сессии → используется она (`hasSessionOverride = (sessionSet != roleDefaultSet)`).
       2. Иначе, если в `roleDefaultDisabledByAgent[actorTag]` есть сохранённый профиль роли из `agents.json` → используется он.
       3. Иначе применяется базовое правило по роли: для `.mainAgent` (`[MA]`) — пустое множество отключённых (`default-on`, всё включено); для любого субагента (`[SA-1..N]`) — все ID из `catalog` отключены (`default-off`).
   - **`HarnessMCPOrderEngine`** (чистый `nonisolated` движок сортировки и `Pin` / `DnD` для MCP-ленты):
     - Принимает `[MCPServerSessionSnapshot]`, `enabledServerIDs: Set<String>` (для активного агента) и `SessionTileListSnapshot?`.
     - Делит серверы на 3 строго упорядоченные группы:
       1. **`Pinned`** (в пользовательском порядке `orderedTileIDs`);
       2. **`Active`** (не закреплённые, но включённые для выбранного агента или `status == .connected`, в пользовательском порядке);
       3. **`Inactive`** (остальные, в пользовательском порядке, новые дописываются по алфавиту).
     - Операции `togglePin(serverID:in:snapshots:enabledIDs:)` и `reorder(sourceID:before:in:snapshots:enabledIDs:)` перемещают карточку строго внутри её группы, гарантируя инвариант `Pinned → Active → Inactive`.

3. **Контракт ключевых доменных структур (`Domain/ValueObjects/HarnessControlDeckModels.swift`):**
   ```swift
   package struct HarnessAgentConfigurationSummary: Sendable, Equatable {
       package let actorTag: AgentActorTag
       package let enabledRulesCount: Int
       package let totalRulesCount: Int
       package let enabledSkillsCount: Int
       package let totalSkillsCount: Int
       package let enabledHooksCount: Int
       package let totalHooksCount: Int
       package let enabledMCPCount: Int
       package let totalMCPCount: Int
       package let estimatedRuleTokens: Int
       package let activeMCPToolsCount: Int
       package let isMCPLazyDisclosureActive: Bool
       package let hasSessionOverride: Bool
   }

   package enum HarnessMCPOrderingGroup: Int, Sendable, Equatable, Comparable {
       case pinned = 0
       case active = 1
       case inactive = 2

       package static func < (lhs: Self, rhs: Self) -> Bool {
           lhs.rawValue < rhs.rawValue
       }
   }

   package enum HarnessEffectiveStateResolver {
       package static func effectiveDisabledIDs(
           for actorTag: AgentActorTag,
           catalog: HarnessCatalogSnapshot?,
           sessionDisabledByAgent: [AgentActorTag: Set<String>],
           roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
       ) -> Set<String>

       package static func hasSessionOverride(
           for actorTag: AgentActorTag,
           catalog: HarnessCatalogSnapshot?,
           sessionDisabledByAgent: [AgentActorTag: Set<String>],
           roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
       ) -> Bool

       package static func makeSummary(
           for actorTag: AgentActorTag,
           catalog: HarnessCatalogSnapshot?,
           mcpSnapshotsByServerID: [String: MCPServerSessionSnapshot],
           sessionDisabledByAgent: [AgentActorTag: Set<String>],
           roleDefaultDisabledByAgent: [AgentActorTag: Set<String>]
       ) -> HarnessAgentConfigurationSummary
   }

   package enum HarnessMCPOrderEngine {
       package static func orderedSnapshots(
           from snapshots: [MCPServerSessionSnapshot],
           enabledServerIDs: Set<String>,
           ribbonSnapshot: SessionTileListSnapshot?
       ) -> [MCPServerSessionSnapshot]

       package static func togglePin(
           serverID: String,
           in ribbonSnapshot: SessionTileListSnapshot?,
           snapshots: [MCPServerSessionSnapshot],
           enabledServerIDs: Set<String>
       ) -> SessionTileListSnapshot

       package static func reorder(
           sourceID: String,
           before targetID: String,
           in ribbonSnapshot: SessionTileListSnapshot?,
           snapshots: [MCPServerSessionSnapshot],
           enabledServerIDs: Set<String>
       ) -> SessionTileListSnapshot
   }
   ```

---

### 5.2. `EngineRuntime` & `EngineSandbox` (`nonisolated`, `0% SwiftUI`)

Движок MCP (`MCPSessionPool`, `MCPSandboxStdioTransport`, `MCPKeychainTokenStorage`, `MCPConnectorPresetCatalog`, `MCPProgressiveDisclosureCompiler`, `MCPToolSchemaAdapter`) и сканер харнесса (`WorkspaceHarnessScanner`) **уже готовы**. Требуются только две точечные доработки:

1. **Поагентное чтение `disabledHarnessIDsByAgent` в рантайме:**
   - При запуске хода `[MA]` или спавне/вызове субагента `[SA-N]` компилятор промпта (`HarnessSystemPromptBuilder`) и `MCPProgressiveDisclosureCompiler` получают эффективный набор отключённых сущностей именно для данного `AgentActorTag` (через общий `HarnessEffectiveStateResolver` из `Domain`), а не единый глобальный сет.
2. **Сохранение `Role Defaults` в `AgentCatalogStore` (`~/.mcp-coop/config/agents.json`):**
   - `AgentManifestDescriptor` уже хранит поле `disabledHarnessIDs: [String]` и `boundSkills` / `boundRules` / `boundHooks` / `boundMCPServers`.
   - Добавляется явный метод в `AgentCatalogStore` для сохранения/чтения дефолтного `disabledHarnessIDs` для конкретного `AgentActorTag` (с пометкой, что для субагента профиль был явно сохранён пользователем — `hasCustomHarnessDefaults: Bool = false` с `decodeIfPresent`, чтобы отличать «не настроенный субагент = default-off» от «пользователь явно сохранил пустой список отключённых = всё включено»).

---

### 5.3. `PresentationState` (`@MainActor`, зависит только от `Domain`)

Чтобы не раздувать `OrchestrationStore.swift` (потолок `< 500` строк), вся новая логика выносится в выделенное расширение **`OrchestrationStore+Harness.swift`**:

1. **Расширение `OrchestrationSnapshot` (`OrchestrationStore+Ports.swift`):**
   - `disabledHarnessIDsByAgent: [AgentActorTag: Set<String>]` (с сохранением вычисляемой обратной совместимости для `disabledHarnessIDs` как проекции `[MA]`, чтобы не ломать существующие потребители в `Pipeline`);
   - `roleDefaultDisabledHarnessIDsByAgent: [AgentActorTag: Set<String>]`;
   - `mcpRibbonSnapshot: SessionTileListSnapshot?`;
   - `mcpConnectorPresets: [MCPConnectorPresetDescriptor]`.

2. **Новые поля и методы в `OrchestrationStore` / `OrchestrationStore+Harness.swift`:**
   - `selectedHarnessAgentTag: AgentActorTag` (по умолчанию `.mainAgent`);
   - `checkingHealthMCPServerIDs: Set<String>` и `authenticatingMCPServerIDs: Set<String>` (локальные индикаторы загрузки на карточках/поповерах);
   - Вычисляемые проекции поверх `Domain`:
     - `orderedHarnessAgents: [AgentActorTag]` (`[MA]` всегда первый + `PipelineSubagentGridOrderEngine` для `[SA-1..N]`);
     - `harnessSummary(for actorTag: AgentActorTag) -> HarnessAgentConfigurationSummary`;
     - `isHarnessEntityEnabled(_ entityID: String, for actorTag: AgentActorTag) -> Bool`;
     - `orderedMCPSnapshots(for actorTag: AgentActorTag) -> [MCPServerSessionSnapshot]`;
   - Интерактивные действия:
     - `selectHarnessAgent(_ actorTag: AgentActorTag)`;
     - `setHarnessEntityEnabled(_ entityID: String, for actorTag: AgentActorTag, isEnabled: Bool) async`;
     - `saveCurrentHarnessAsRoleDefaults(for actorTag: AgentActorTag) async` и `resetHarnessToRoleDefaults(for actorTag: AgentActorTag) async`;
     - `togglePinMCPServer(_ serverID: String) async` и `reorderMCPServer(_ sourceID: String, before targetID: String) async`;
     - `checkMCPServerHealth(_ serverID: String) async`, `authenticateMCPServerOAuth(_ serverID: String) async`, `deleteMCPSecret(serverID: String, envKey: String) async`;
     - `openHarnessFile(canonicalPath: String)`.

3. **Расширение `OrchestrationActionPort` (`OrchestrationStore+Ports.swift`):**
   - Обновляется `setHarnessEntityEnabled`: `(_ sessionID: UUID?, _ actorTag: AgentActorTag, _ entityID: String, _ isEnabled: Bool) async throws -> Void`;
   - Добавляются тонкие хендлеры с дефолтными no-op значениями в `init` (100% обратная совместимость для `#Preview` и тестов):
     - `saveAgentHarnessRoleDefaults: (_ actorTag: AgentActorTag, _ disabledIDs: Set<String>) async throws -> Void`
     - `resetAgentHarnessToRoleDefaults: (_ sessionID: UUID?, _ actorTag: AgentActorTag) async throws -> Void`
     - `saveMCPRibbonSnapshot: (_ sessionID: UUID?, _ snapshot: SessionTileListSnapshot) async throws -> Void`
     - `checkMCPServerHealth: (_ sessionID: UUID?, _ serverID: String) async throws -> MCPServerSessionSnapshot`
     - `authenticateMCPServerOAuth: (_ sessionID: UUID?, _ serverID: String) async throws -> MCPServerSessionSnapshot`
     - `deleteMCPSecret: (_ serverID: String, _ envKey: String) async throws -> Void`
     - `openHarnessFile: (_ canonicalFilePath: String) -> Void`

---

### 5.4. `DesignSystem` (`@MainActor`)

Переиспользуем 100% существующей библиотеки примитивов без дублирования компонентов:
- **Локализация:** новый файл `DesignSystem/Localization/AppStrings+Harness.swift` + ключи в `Localizable.xcstrings` со 100% EN/RU паритетом (заголовки 5 зон, статусы `Eager`/`Lazy`, бейджи `RO`/`Destructive`, кнопки `Save as Default` / `Reset Default` / `Health Check` / `Sign In OAuth` / `Open File`, пустые состояния, пресеты MCP).
- **Accessibility:** новый файл `DesignSystem/Accessibility/AppAccessibilityIDs+Harness.swift` — детерминированные идентификаторы для всех 5 зон, карточек агентов, плиток `Rules`/`Skills`/`Hooks`, тумблеров, поповеров и двойных кнопок `+ Add` MCP (`harness.mcp.add.leading` / `harness.mcp.add.trailing`).
- **Символы:** проверка всех нужных SF Symbols в `AppSymbols.swift` / `AppSymbols+Features.swift` (все новые символы автоматически валидируются тестом `DesignSystemTests`).

---

### 5.5. `FeatureOrchestration/Harness` & `FeatureSettings/Editors` (`@MainActor`)

Монолитный `HarnessAndMCPWidget.swift` декомпозируется на **6 когезивных SRP-файлов** (каждый `< 350` строк):

| Файл | Ответственность |
| :--- | :--- |
| `FeatureOrchestration/Harness/HarnessAndMCPWidget.swift` | Корневой 5-зонный хост (`GeometryReader` → 5 слотов `15% / 23.3% × 3 / 15%` с `minHeight` гардами, `DSDivider`, управление активным агентом и общим hover-состоянием). |
| `FeatureOrchestration/Harness/HarnessAgentsRibbonView.swift` | Верхняя горизонтальная лента агентов: `[MA]` (`locked`) + субагенты с `Pin` (`45°`) и горизонтальным Drag & Drop; динамическая ширина `200pt ↔ 300pt`; расширенная сводка токенов, `Eager/Lazy` и кнопки `Save Default` / `Reset`. |
| `FeatureOrchestration/Harness/HarnessEntitiesGridSectionView.swift` | Универсальная секция для `Rules`, `Skills` и `Hooks`: компактная шапка (иконка, название, счётчик `active/total`, бейдж токенов для `Rules`), 5-колоночная `LazyVGrid` с независимым вертикальным скроллом, `DSScrollEdgeFade` и честным `DSEmptyState`. |
| `FeatureOrchestration/Harness/HarnessEntityTileAndPopoverView.swift` | Плитка сущности (`~62pt` высоты: название, 1–2 строки сути/метаданных, `scope`-бейдж, независимый `DSToggle`), `200 мс` Hover-тултип (`DSBubbleTooltipSurface`) и нативный `.popover`-паспорт (`DSPopoverContainer(surface: .nativeGlass)`) с действиями «Открыть файл» и `@Mention`. |
| `FeatureOrchestration/Harness/HarnessMCPRibbonView.swift` | Нижняя горизонтальная лента `MCP Servers`: компактная кнопка `+ Добавить` в начале и конце скролла, 3-групповые карточки (`Pinned → Active → Inactive`) с `Pin`, горизонтальным Drag & Drop, статусом, транспортом, счётчиком tools, `DSToggle` и `Sync` в шапке. |
| `FeatureOrchestration/Harness/HarnessMCPServerPopoverView.swift` | Нативный `.popover`-паспорт MCP-сервера: живой статус, `Health Check`, список `Tools` (с чипами `RO`/`Destructive`), список `Resources`, быстрый ввод недостающих Keychain-секретов или кнопка `OAuth 2.1 Sign In`, `Edit` (открывает `.mcpConnectorEditor`) и `Delete`. |

**Обновление редактора MCP в `FeatureSettings/Editors/`:**
- `MCPConnectorEditorModalWidget` выносится в отдельный файл `FeatureSettings/Editors/MCPConnectorEditorModalWidget.swift` (чтобы `ModelAndMCPEditorModals.swift` не превысил 500 строк).
- Добавляется:
  1. Горизонтальная полоса **пресетов** из `orchestrationStore.mcpConnectorPresets` (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Filesystem` и др.) — клик предзаполняет поля формы (только в режиме создания).
  2. **Мульти-секреты:** динамический список пар `(envKeyName, secretValue / статус «Сохранён в Keychain»)` с кнопками `+ Добавить переменную` и удалением ключа из Keychain.
  3. Сохранение конфига через `saveMCPServer` + последовательная запись всех непустых секретов в `MacOSKeychainService` (0 секретов в открытом JSON).

---

### 5.6. `AppComposition` (`@MainActor` + `@concurrent`)

В `LiveOrchestrationAndInspectorPorts.swift` и `LivePorts+BackgroundExecution.swift` реализуются новые хендлеры `OrchestrationActionPort`:
- `loadOrchestration` загружает в `@concurrent` фоне: `disabledHarnessIDsByAgent` и `mcpRibbonSnapshot` из `manifest.json`, `roleDefaultDisabledHarnessIDsByAgent` из `agents.json`, а также `MCPConnectorPresetCatalog.allPresets` и список ключей, уже сохранённых в `MacOSKeychainService`.
- `setHarnessEntityEnabled` атомарно обновляет `manifest.json` для конкретного `actorTag` и уведомляет `AgentKernel` / `MCPSessionPool` без блокировки `@MainActor`.
- `saveAgentHarnessRoleDefaults` / `resetAgentHarnessToRoleDefaults` обновляют `agents.json` и `manifest.json` через `@concurrent` I/O.
- `checkMCPServerHealth` и `authenticateMCPServerOAuth` делегируют напрямую в `MCPSessionPool` (`healthCheck(serverID:)` / OAuth flow) и возвращают обновлённый `MCPServerSessionSnapshot`.
- `openHarnessFile` вызывает `WorkspaceSystemService.openFileInExternalIDEOrDefaultApp(path:)` из `PlatformServices`.

---

## 6. Граничные случаи и деградация состояний (Edge Cases)

| Сценарий | Ожидаемое поведение UI и движка |
| :--- | :--- |
| **Пустой проект / Scratch-сессия (0 `Rules`, `Skills`, `Hooks`)** | Каждая пустая средняя зона сохраняет пропорцию `~23.3%` и отображает компактный однострочный `DSEmptyState` без схлопывания геометрии остальных зон. |
| **Неполный ряд (1–4 сущности в секции)** | `LazyVGrid` из 5 `.flexible()` колонок выравнивает карточки слева направо по сетке 1/5 ширины; одиночная карточка **не растягивается** на всю ширину экрана. |
| **Переполнение (15–50+ сущностей)** | Скроллится только внутренняя область конкретной секции с плавным `DSScrollEdgeFade` по верхнему и нижнему краю; соседние секции и верхняя/нижняя ленты остаются на месте. |
| **0 MCP-серверов** | В нижней зоне отображается компактный пустой стейт с одной кнопкой `+ Добавить сервер` (двойные кнопки `+ Add` в начале и конце появляются при `>= 1` сервере, чтобы не дублировать две одинаковые кнопки рядом в пустой ленте). |
| **Ошибка подключения / `Auth Required` на MCP** | Карточка подсвечивается семантическим тоном `theme.tone(for: snapshot.status)`, свитчер остаётся работоспособным, а в `.popover` первым блоком выводится диагностика ошибки и 1-клик действие (`Ввести Keychain-секрет` / `Войти через OAuth 2.1` / `Повторить Health Check`). |
| **Переключение сессии или удаление MCP** | Открытые `.popover`-паспорта и активный `hover`-тултип немедленно сбрасываются; удалённый `serverID` вычищается из `mcpRibbonSnapshot`, `disabledHarnessIDsByAgent` и `configuredMCPSecretKeysByServerID`. |
| **Инвариант KV-кэша и работающий ход** | Переключение тумблеров во время активного хода агента **не обрывает** текущий стрим и не мутирует `LocalPermissionMode`; новая конфигурация вступает в силу детерминированно со следующего хода (с пересчётом системного промпта и `Eager/Lazy` набора инструментов). |
| **Субагент с `hasCustomHarnessDefaults == false`** | Пока пользователь не сохранил профиль роли в `agents.json`, любой новый субагент стартует с `default-off` (все свитчеры выключены), а на карточке субагента кнопка `Reset` скрыта, пока пользователь не сделает хотя бы один `Session Override`. |

---

## 7. План поэтапной реализации и матрица тестирования

### 7.1. Поэтапный план (`4` верифицируемые фазы)

1. **Фаза 1 — Доменная модель и чистые движки (`Domain` + `DomainTests`):**
   - Расширение `SessionWorkspaceSnapshot` (`mcpRibbonSnapshot`) и `AgentManifestDescriptor` (`hasCustomHarnessDefaults`).
   - Создание `HarnessControlDeckModels.swift` и `HarnessDeckOrderAndProjectionEngine.swift` (`HarnessEffectiveStateResolver`, `HarnessMCPOrderEngine`, расчёт токенового бюджета и `Eager/Lazy`).
   - Unit-тесты в `DomainTests`: наследование `[MA]` default-on / `[SA]` default-off / `Role Default` / `Session Override`, 3-групповая сортировка MCP `Pinned → Active → Inactive` + DnD, обратная совместимость декодирования старых `manifest.json` и `agents.json`.
2. **Фаза 2 — Рантайм, стор и порты (`EngineRuntime` + `PresentationState` + `AppComposition` + тесты):**
   - Поагентное применение `disabledHarnessIDsByAgent` в `HarnessSystemPromptBuilder` / `MCPProgressiveDisclosureCompiler` и сохранение `Role Defaults` в `AgentCatalogStore`.
   - Создание `OrchestrationStore+Harness.swift`, расширение `OrchestrationSnapshot` и `OrchestrationActionPort`, проводка `@concurrent` хендлеров в `LiveOrchestrationAndInspectorPorts.swift`.
   - Unit-тесты в `PresentationStateTests` и `EngineRuntimeTests`.
3. **Фаза 3 — Локализация, 5-зонный UI и редактор MCP (`DesignSystem` + `FeatureOrchestration/Harness` + `FeatureSettings`):**
   - `AppStrings+Harness.swift`, `AppAccessibilityIDs+Harness.swift`, EN/RU ключи в `Localizable.xcstrings`.
   - Реализация 6 файлов `FeatureOrchestration/Harness/` (5 зон, `200pt ↔ 300pt`, 5-колоночные сетки, `Hover` + `.popover`-паспорта, двойной `+ Add` MCP).
   - Вынос и расширение `MCPConnectorEditorModalWidget.swift` (пресеты + мульти-секреты).
   - Smoke- и accessibility-тесты в `FeaturesTests` и `DesignSystemTests`.
4. **Фаза 4 — Синхронизация графа `.context/` и финальный гейт (`make verify`):**
   - Обновление `.context/` (`01-context-scan.py` → `02-context-sync.py` → курация `mod-feature-orchestration-harness.md` и нового контракта `con-harness-control-deck.md` → `03-context-check.py --strict` с `errors=0 | warnings=0`).
   - Полный прогон `make verify` (`make audit` + `swift test` + `xcodebuild -scheme AgenticFactoryApp`) и фиксация статуса `✅ Implemented` в настоящем SDD.

### 7.2. Матрица тестирования (`Swift Testing`)

| Тест-таргет | Проверяемые сценарии |
| :--- | :--- |
| **`DomainTests`** | `HarnessEffectiveStateResolver` (`[MA]` default-on, `[SA]` default-off, `Role Default`, `Session Override`, расчёт `estimatedRuleTokens` и порога `Eager <= 20` vs `Lazy`); `HarnessMCPOrderEngine` (`Pinned → Active → Inactive`, DnD строго внутри группы, `togglePin`, стабильность новых серверов); обратная совместимость `Codable` для `SessionWorkspaceSnapshot` и `AgentManifestDescriptor`. |
| **`EngineRuntimeTests`** | Поагентная фильтрация `Rules`/`Skills`/`Hooks`/`MCP` в `HarnessSystemPromptBuilder` и `MCPProgressiveDisclosureCompiler` для `[MA]` vs `[SA-1..N]`; сохранение и чтение `hasCustomHarnessDefaults` в `AgentCatalogStore`. |
| **`PresentationStateTests`** | Переключение `selectedHarnessAgentTag`, независимые свитчеры `[MA]` и `[SA]`, `saveCurrentHarnessAsRoleDefaults` / `resetHarnessToRoleDefaults`, `togglePinMCPServer` / `reorderMCPServer`, `checkMCPServerHealth`, `authenticateMCPServerOAuth`, очистка состояния при удалении MCP. |
| **`DesignSystemTests`** | Валидация всех новых `AppSymbols` через `NSImage(systemSymbolName:)`, 100% EN/RU паритет ключей `AppStrings+Harness` в `Localizable.xcstrings`. |
| **`FeaturesTests`** | Рендер `HarnessAndMCPWidget` (с `previewSample` и с `.empty`), наличие 5 зон и двойного `+ Add` MCP, рендер `MCPConnectorEditorModalWidget` с пресетами и мульти-секретами. |
| **`AppCompositionTests`** | Сборка `AppEnvironmentContainer` и проверка неблокирующей проводки новых `@concurrent` портов `OrchestrationActionPort`. |
