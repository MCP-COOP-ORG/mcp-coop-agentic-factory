# SDD Спецификация: Единое окно настроек «Unified Settings» (`FeatureSettings` + `PresentationState` + `DesignSystem` + `AppComposition`)

> **Документ:** Feature & Architecture Specification (SDD — Planned SSOT)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26.0+, Swift 6.4, `.strictMemorySafety()` `SE-0458`)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md)
> **Гейты качества:** [swift64-six-contour-quality-gate-sdd.md](swift64-six-contour-quality-gate-sdd.md)
> **Смежная спецификация (вне скоупа Этапа 1):** [microvm-settings-integration-sdd.md](microvm-settings-integration-sdd.md)
> **Модули `.context/`:** [mod-feature-settings.md](../.context/entities/modules/mod-feature-settings.md), [mod-presentation-state.md](../.context/entities/modules/mod-presentation-state.md), [mod-design-system.md](../.context/entities/modules/mod-design-system.md)
> **Статус:** `📐 Designed — Stage 1 Ready for Implementation`
> **Дата:** `2026-11-23`

---

## 1. Резюме и цели (Executive Summary)

Объединить 4 разрозненных конфигурационных модальных окна (`SettingsModalWidget`, `ProjectSettingsModalWidget`, `ModelEditorModalWidget`, `MCPConnectorEditorModalWidget`) в **единое двухколоночное окно настроек** внутри существующего каркаса `DSModalFrame(.large)` (`920×680`) с боковой навигацией по разделам и инлайн-редактированием моделей и MCP-коннекторов.

### Двухэтапная стратегия миграции (Safe Parallel Rollout)
- **Этап 1 (текущая спецификация):**
  - Полная реализация нового двухколоночного `SettingsModalWidget` со всеми 6 разделами (`General`, `Appearance`, `Models`, `Connectors`, `Projects -> <project>`, `Not in Project -> Conversations`).
  - Введение типизированного deep-link маршрута `WorkbenchModalDestination.settings(SettingsSection = .general)` в `ModalRouter`.
  - **Параллельный режим без слома старых точек входа:** внешние кнопки (`Project Settings` в левом сайдбаре проектов, `+ Add / Edit MCP` в Harness, `Model Editor`) временно продолжают открывать прежние модальные окна (`ProjectSettingsModalWidget`, `MCPConnectorEditorModalWidget`, `ModelEditorModalWidget`) до явной приёмки нового UI пользователем.
- **Этап 2 (после приёмки, отдельная короткая итерация):**
  - Переключение всех внешних точек входа на deep-link вызовы `modalRouter.present(.settings(...))`.
  - Удаление тонких обёрток `ProjectSettingsModalWidget`, `ModelEditorModalWidget`, `MCPConnectorEditorModalWidget` и их маршрутов в `ModalRouter`.

---

## 2. Неприкосновенные архитектурные стандарты (по `mcp-coop-architecture-v2-master-sdd.md`)

1. **Строгие границы слоёв DAG на уровне компилятора (`Package.swift`):**
   - `FeatureSettings` (`uiSwiftSettings`: `@MainActor` по умолчанию, `ExistentialAny`, `InternalImportsByDefault`, `NonisolatedNonsendingByDefault`, `.strictMemorySafety()` `SE-0458`) зависит **строго** от `["Domain", "PresentationState", "DesignSystem"]`.
   - **Запрещены** любые импорты `Engine*`, `PlatformServices`, `AppKit` и горизонтальные импорты других `Feature*` модулей; изменение UI в `FeatureSettings` пересобирает `0` модулей движка.
   - Вся работа с `UserDefaults`, Keychain, `NSOpenPanel`, MCP-диском и проектами идёт исключительно через `@Observable`-сторы `SettingsStore`, `ProjectsStore`, `OrchestrationStore` и `ModalRouter` из `@Environment` (без Prop Drilling и без `ObservableObject`/`@Published`/`@StateObject`/`AnyView`).
   - **Запрет бизнес-логики и сортировок в `View`:** списки проектов, моделей и MCP-серверов берутся из готовых проекций `PresentationState` (например, `projectsStore.projects`, `settingsStore.models`, `orchestrationStore.orderedMCPSnapshots(for: .mainAgent)`).
2. **Принципы `DesignSystem` (раздел 6.1 базовой архитектуры):**
   - **Запрет бизнес-моделей в `DesignSystem`:** примитивы и паттерны `DesignSystem` принимают только POD-параметры; доменные композиции настроек (`SettingsSidebarView`, `SettingsCompactRow`, `SettingsSectionHeader`, общие формы) живут в `FeatureSettings/Shared/`.
   - **Сброс системной мишуры macOS на уровне атомов:** 100% интерактивных элементов строятся на `.plain`-примитивах `DesignSystem` (`DSButton`, `DSChip`, `DSTextField`, `DSToggle`, `DSSegmentedControl`, `DSDivider`, `DSSurfaceCard`, `DSPopoverContainer`, `DSModalFrame`) с `.contentShape(.rect)` и `.pointingHandCursor()`.
   - **Единый реестр символов (`AppSymbols`):** `0` локальных `enum Symbols` в `FeatureSettings`; все иконки берутся из `AppSymbols` (валидируется тестом `NSImage(systemSymbolName:)`).
3. **SOLID, DRY, KISS, YAGNI:**
   - **Zero Duplication между Этапом 1 и старыми модалками (DRY):** формы редактирования моделей (`ModelEditorFormView`), MCP-коннекторов (`MCPConnectorFormView`) и настроек проекта (`ProjectSettingsSectionView`) выделяются как переиспользуемые чистые SwiftUI-компоненты внутри `FeatureSettings`. Новые вкладки встраивают их инлайн, а старые модалки-обёртки (`ModelEditorModalWidget`, `MCPConnectorEditorModalWidget`, `ProjectSettingsModalWidget`) делегируют рендеринг тем же компонентам внутри `DSModalFrame` — `0` дублирования логики форм и тривиальное удаление обёрток на Этапе 2.
   - **SRP и потолок сложности:** каждый файл строго `<= 500` строк (`function_body_length <= 55`, `closure_body_length <= 45`, `cyclomatic_complexity <= 10`, `function_parameter_count <= 5` — для >5 параметров использовать типизированные `*Context`/`*Configuration` структуры).
   - **YAGNI:** не добавлять UI скачивания Linux Micro-VM Guest Image (отдельная спека [microvm-settings-integration-sdd.md](microvm-settings-integration-sdd.md)), не менять каркас `DSModalFrame` и не трогать бизнес-логику движка.
4. **Zero-Hardcode, локализация `Bundle.module` и Swift 6.4 Strict Gates:**
   - `100%` цветов (`ThemePalette`), отступов (`DSSpacing`), радиусов (`DSRadius`), типографики (`DSTypography`), строк EN/RU (`AppStrings` + `Localizable.xcstrings` через `Bundle.module`, 100% EN/RU паритет) и `AppAccessibilityIDs.Settings` берутся из `DesignSystem`.
   - Запрещены магические числа вне `private enum LayoutTokens`, `Color.black`/`Color.white`, `.buttonStyle(.bordered)`/`.borderedProminent`, force-unwraps, `Bundle.main`, `print`/`NSLog`, `TODO`/`FIXME`, `// periphery:ignore` и запрещённые `// swiftlint:disable`.
   - `0` `public` деклараций вне `AppComposition`; `package` только для реально кросс-таргетных символов; обязательный 4-строчный `ABOUTME` / `ROLE` / `BOUNDARIES` / `CONTEXT` заголовок на русском языке в каждом `.swift` файле (без временных меток `Phase`/`Stage` в комментариях кода).

---

## 3. Декомпозиция по слоям и компонентам

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor)"]
        WMHM["WorkbenchModalHostModifier\n(.settings(section) -> SettingsModalWidget)"]
    end

    subgraph PState["PresentationState (@MainActor)"]
        MR["ModalRouter\n(SettingsSection + WorkbenchModalDestination.settings)"]
        SS["SettingsStore"]
        PS["ProjectsStore"]
        OS["OrchestrationStore\n(mcpConnectorPresets, mcpSnapshots, CRUD)"]
    end

    subgraph DS["DesignSystem (@MainActor)"]
        DSF["DSModalFrame(.large 920x680)"]
        DSP["DSPopoverContainer, DSSurfaceCard,\nDSSegmentedControl, DSToggle, DSBadge, DSChip"]
        STR["AppStrings+Settings + Localizable.xcstrings (EN/RU)"]
        AID["AppAccessibilityIDs+Settings"]
    end

    subgraph FSet["FeatureSettings (@MainActor, SRP files <= 500L)"]
        SMW["SettingsModalWidget\n(2-Column Host: Sidebar + Detail Pane)"]
        SNAV["SettingsSidebarView\n(Settings / Projects / Not in Project)"]
        GEN["RuntimeSandboxSectionView\n(General: Engineering, Context Graph, Rate Limits, Sandbox)"]
        APP["AppearanceSectionView\n(Compact Theme, Language, External IDE Popover)"]
        MOD["ModelsCatalogSectionView\n(List + Inline ModelEditorFormView + Auto-Scroll)"]
        CON["ConnectorsSectionView\n(List + Horizontal Presets + Inline MCPConnectorFormView)"]
        PRJ["ProjectSettingsSectionView\n(Trust Toggle + Allowed Domains)"]
        CNV["ConversationsSettingsSectionView\n(Scratch Auto-Clean)"]
        SHF["Shared Forms:\nModelEditorFormView, MCPConnectorFormView,\nSettingsSectionHeader"]
    end

    WMHM --> MR & SMW
    SMW --> SNAV & GEN & APP & MOD & CON & PRJ & CNV
    MOD --> SHF
    CON --> SHF
    SMW & SNAV & GEN & APP & MOD & CON & PRJ & CNV --> SS & PS & OS & MR & DS
```

---

## 4. UX/UI-спецификация и геометрия

### 4.1. Каркас и адаптивность (`DSModalFrame(.large)`)
- **Внешний контейнер:** неизменённый `DSModalFrame(title:systemImage:configuration: DSModalConfiguration(size: .large, placement: .center), onClose:)`, габариты `920×680` (полезная ширина внутри `innerContentBlock` ≈ `880pt`).
- **Двухколоночная композиция (`HStack(spacing: 0)`):**
  - **Левый сайдбар (`width: 204pt`):** независимый `ScrollView(.vertical)`, 3 группы с компактными заголовками секций (`DSTypography.microUppercase` / `theme.textMuted`):
    1. **Settings:** `General`, `Appearance`, `Models`, `Connectors`
    2. **Projects:** динамический список `projectsStore.projects` (при пустом списке — компактный muted-плейсхолдер, не ломающий навигацию)
    3. **Not in Project:** `Conversations`
  - **Разделитель:** вертикальный `DSDivider(axis: .vertical)` (или 1pt `theme.borderSubtle`).
  - **Правая панель (`.frame(maxWidth: .infinity, maxHeight: .infinity)`):**
    - Единый баннер ошибок `DSBanner(tone: .danger)` при `settingsStore.lastErrorMessage != nil` (над скроллом, чтобы ошибка всегда была видна).
    - `ScrollViewReader` + независимый `ScrollView(.vertical)` с единым заголовком раздела (`SettingsSectionHeader`: заголовок + 1-строчный подзаголовок) и карточками `DSSurfaceCard`.
- **Защита от переполнения по ширине и высоте:**
  - Все текстовые значения переменной длины (имена проектов в сайдбаре, пути к папкам, URL/команды MCP, ID моделей, домены) обязаны иметь `.lineLimit(1)` + `.truncationMode(.tail)` / `.middle` и `.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)`.
  - Кнопки действий и правые контролы в строках имеют `.fixedSize(horizontal: true, vertical: false)`, чтобы текст никогда не выталкивал их за правый край.
  - Горизонтальные коллекции переменной ширины (**Popular Connectors Catalog** в `Connectors`, **чипы пресетов провайдеров** в `Models`) используют `ScrollView(.horizontal, showsIndicators: false)`.

### 4.2. Контент 6 разделов

| Раздел | Состав UI | Сторы / Действия |
| :--- | :--- | :--- |
| **General** | 1. Карточка *Agent Runtime*: `Engineering Mode`, `Context Graph (.context/)`, `API Rate Limits (RPM / TPM)`<br>2. Карточка *Sandbox*: `Sandbox Routing Policy`<br>*(без блока Micro-VM Guest Image)* | `SettingsStore` (`setEngineeringMode`, `setContextGraphMode`, `setAPIRateLimitMode`, `setSandboxRoutingPolicy`) |
| **Appearance** | Единая компактная карточка `DSSurfaceCard` из 3 горизонтальных строк с `DSDivider`:<br>1. `Theme` — компактный 3-иконочный `DSSegmentedControl` справа<br>2. `Language` — компактный `DSSegmentedControl` / поповер справа<br>3. `External IDE` — кнопка-селектор справа (`Sublime Text ⌄` / `None ⌄`), открывающая `DSPopoverContainer` со списком `None` + `displayedIDEs` + `Refresh` + `Choose App…` | `SettingsStore` (`setThemeMode`, `setLanguageCode`, `setExternalIDE`, `refreshInstalledIDEs`, `pickAndSelectCustomIDE`) |
| **Models** | 1. Секция *Connected Models*: компактные строки с бейджем `[THK]`/`[DEC]`/`[EXC]`, названием, бейджем `Default`, статусом Keychain, строкой `provider • modelID`, и 3 иконочными действиями (`Edit`, `Set Default`, `Delete`). Активная редактируемая строка визуально подсвечивается.<br>2. Секция *Add New Model / Edit Model* (инлайн-форма `ModelEditorFormView` с якорем прокрутки): Title, Provider + горизонтальный `ScrollView` чипов `LLMProviderPreset`, Model ID, API Key (+ кнопка удаления ключа при редактировании), Recommended Tag, `isDefault`, `Cancel` / `Save`. | `SettingsStore` (`upsertModel`, `deleteModel`, `deleteAPIKey`) |
| **Connectors** | 1. Секция *Configured MCP Servers*: строки серверов из `orchestrationStore` (индикатор статуса, `serverKey`, бейдж `Local`/`Global`, счётчик инструментов, иконки `Edit`, `Reconnect / Health Check`, `Delete`).<br>2. Секция *Popular Connectors Catalog*: горизонтальный `ScrollView` карточек пресетов из `orchestrationStore.mcpConnectorPresets` (фиксированная ширина карточки ~`176pt`, 2 строки описания, бейдж транспорта). Клик по карточке заполняет форму и скроллит к ней.<br>3. Секция *Add or Update MCP Connector* (инлайн-форма `MCPConnectorFormView` с якорем прокрутки): Scope (`Local`/`Global`), Transport (`Stdio`/`HTTP`), Server Key, Command/URL, Arguments (для `stdio`), динамический список `Env Key + Secret` (Keychain-only), `Cancel` / `Save`. | `OrchestrationStore` (`mcpConnectorPresets`, `orderedMCPSnapshots`, `saveMCPServer`, `saveMCPSecret`, `deleteMCPServer`, `checkMCPServerHealth`) |
| **Projects → `<Name>`** | 1. Заголовок = имя проекта + путь к корню (`.textSelection(.enabled)`, `.truncationMode(.middle)`).<br>2. Карточка *Repository Trust & Local Harness*: `Trusted Repository` toggle.<br>3. Карточка *Allowed Network Domains*: поле ввода + `Add`, список доменов с иконкой и кнопкой удаления. | `ProjectsStore` (`setProjectTrusted`, `addAllowedNetworkDomain`, `removeAllowedNetworkDomain`) |
| **Not in Project → `Conversations`** | Карточка настроек standalone/scratch-диалогов: переключатель `Auto-clean empty scratch sessions` с подзаголовком. | `SettingsStore` (`setAutoCleanScratch`) |

### 4.3. Deep-Link маршрутизация (`PresentationState/ModalRouter.swift`)
```swift
/// Целевой раздел единого окна настроек для навигации и deep-link переходов.
package enum SettingsSection: Hashable, Sendable {
    case general
    case appearance
    case models(editingModelID: UUID? = nil)
    case connectors(editingServerKey: String? = nil)
    case project(id: UUID)
    case conversations
}
```
- В `WorkbenchModalDestination`: `case settings(SettingsSection = .general)` (обратная совместимость: `.settings` без аргументов заменяется на `.settings()` или дефолтный параметр; `id` включает детерминированный идентификатор секции или единый `modal.settings` чтобы смена секции внутри уже открытого окна не пересоздавала `DSModalFrame`).
- **Сброс черновика:** при переключении вкладки в сайдбаре или закрытии окна локальный `@State` черновик инлайн-формы `Models` / `Connectors` сбрасывается молча (без алертов).

---

## 5. Use Cases (Пользовательские сценарии)

- **UC-1 (Навигация):** Пользователь открывает Settings, переключается между `General`, `Appearance`, `Models`, `Connectors`, проектами и `Conversations` в левом сайдбаре. Правая панель обновляется мгновенно, активный пункт подсвечен.
- **UC-2 (Компактный Appearance + IDE):** В `Appearance` пользователь меняет тему, язык и через поповер-селектор `External IDE` выбирает IDE, обновляет список или вызывает `Choose App…` (`NSOpenPanel`).
- **UC-3 (Инлайн CRUD моделей):** В `Models` пользователь добавляет новую модель через нижнюю форму (выбирая пресет провайдера) или кликает `Edit` у существующей — форма заполняется, правая панель плавно скроллится к форме, `Cancel` сбрасывает обратно в `Add New Model`, `Save` сохраняет модель и ключ в Keychain.
- **UC-4 (Инлайн CRUD MCP + Каталог):** В `Connectors` пользователь скроллит горизонтальный каталог популярных пресетов, кликает на карточку (например, `Git MCP`) — форма снизу заполняется и скроллится в видимую область; настроенные серверы сверху можно редактировать, переподключать (`checkMCPServerHealth`) и удалять.
- **UC-5 (Настройки проекта внутри Settings):** Пользователь выбирает проект в секции `Projects` сайдбара, переключает `Trusted Repository` и управляет белым списком `Allowed Network Domains`.
- **UC-6 (Deep-Link готовность):** Вызов `modalRouter.present(.settings(.project(id:)))`, `.settings(.models(editingModelID:))` или `.settings(.connectors(editingServerKey:))` открывает окно сразу на нужной вкладке с предзаполнением формы.
- **UC-7 (Безопасный параллельный режим Этапа 1):** Существующие кнопки `Project Settings`, `MCP Connector` и `Model Editor` вне окна настроек продолжают открывать прежние модалки без регрессий до явной приёмки.

---

## 6. Acceptance Criteria (Критерии приёмки)

1. **Каркас и дизайн:** `SettingsModalWidget` рендерится в `DSModalFrame(.large)` с двухколоночным макетом строго на `DesignSystem` (EN/RU паритет, Light & Dark темы, `0` хардкода цветов/строк/магических чисел).
2. **Все 6 разделов работают на живых сторах:** `General`, `Appearance`, `Models`, `Connectors`, `Projects -> <project>`, `Conversations` используют `SettingsStore`, `ProjectsStore`, `OrchestrationStore`.
3. **DRY без дублирования форм:** `ModelEditorFormView`, `MCPConnectorFormView` и `ProjectSettingsSectionView` переиспользуются как внутри вкладок `SettingsModalWidget`, так и в сохраняемых на Этапе 1 отдельных модалках.
4. **Инлайн-редактирование и автоскролл:** В `Models` и `Connectors` выбор `Edit` или карточки пресета заполняет форму и плавно скроллит к ней (`ScrollViewReader`); `Cancel` сбрасывает черновик в режим создания; переключение вкладки сбрасывает несохранённый черновик без алертов.
5. **Отсутствие клиппинга:** Левый сайдбар и правая область независимо скроллятся по вертикали; каталог MCP-пресетов и чипы провайдеров скроллятся по горизонтали; длинные пути/домены/URL и русская локализация не обрезают контролы.
6. **Deep-link и Stage 1 изоляция:** `SettingsSection` работает в `ModalRouter`, но старые внешние клики не переключены до приёмки.
7. **6-контурный гейт `make verify`:** все файлы `<= 500` строк, `SwiftFormat --lint`, `SwiftLint --strict`, `make audit` (`xcstrings` EN/RU, `ABOUTME`, DAG, CPD), `swift test` (включая новые тесты `ModalRouter` и smoke-тесты всех 6 разделов), `xcodebuild` (`0` warnings, `SE-0458`), `Periphery --strict` и `.context/` (`03-context-check.py --strict`: `errors=0 | warnings=0`).
