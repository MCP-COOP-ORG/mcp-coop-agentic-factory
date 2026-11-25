# Phase 3B SDD: Визуальный конструктор `DesignSystem`, Токены тем и Хост `ModalRouter`

> **Статус:** Active Implementation Contract (Фаза 3B — Финал Фазы 3)
> **Связанные документы:** [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md), [phase-3a-state-and-adapters-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3a-state-and-adapters-sdd.md)
> **Граница чтения/записи:** папки `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и `.context/` строго **`read-only` (`0` модификаций и `0` чтений легаси UI-файлов)**.

---

## 1. Архитектурные инварианты и правила Swift 6.2 (`uiSwiftSettings`)

1. **Строгая направленность зависимостей (`Package.swift` НЕ меняется):**
   - `DesignSystem` зависит **исключительно от `Domain`** (`0` импортов `PresentationState`, `Engine*`, `PlatformServices`).
   - `AppComposition` связывает `PresentationState` (`ModalRouter`, `WorkbenchStateContainer`) с компонентами `DesignSystem`.
2. **Видимость и `SE-0409` (`InternalImportsByDefault`):**
   - Внутри `DesignSystem` **строго запрещён** модификатор `public` (`0` `public`-объявлений) — все экспортируемые типы, свойства и инициализаторы имеют уровень **`package`** (включая явные `package init(...)` у структур).
   - Пиши `package import <Module>` **только тогда**, когда типы из `<Module>` фигурируют в `package`-сигнатурах этого файла (иначе обычный `import <Module>` или `internal import AppKit`, чтобы не получить варнинг `UnusedImportAccess`).
   - Внутри `package extension Foo { ... }` **не дублируй** слово `package` на методах и вычисляемых свойствах.
3. **Изоляция `.defaultIsolation(MainActor.self)` и `SE-0461` (`NonisolatedNonsendingByDefault`):**
   - Все типы в `DesignSystem`, `AppComposition` и их тест-таргетах по умолчанию изолированы на `@MainActor`. Не засоряй код лишними атрибутами `@MainActor` на `View` и `struct`.
   - Исключения:
     - реализации `Shape.path(in rect: CGRect) -> Path` обязаны иметь `nonisolated func path(in rect: CGRect) -> Path` (и любые вложенные `enum` с константами, читаемые внутри `nonisolated func path`, помечай `nonisolated`);
     - чистые константные пространства имён без `SwiftUI.View` (`DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSControlMetrics`, `AppSymbols`, `DSTone`, `AppSystemDefaults`) помечай `nonisolated package enum`, чтобы к ним можно было обращаться из любого контекста без ограничений актора;
     - если в структуре хранится `async`-замыкание UI, аннотируй его тип явно `@MainActor (...) async -> ...`.
4. **Стандарты качества (`AGENTS.md`):**
   - Никаких Бог-файлов и никакого искусственного микро-дробления: каждый файл решает одну связную задачу (`SRP`), целевой объём `100–420` строк, жёсткий потолок **`<500` строк** (проверяется `kit-dev-tools.py audit`).
   - Обязательная 4-строчная шапка `ABOUTME` на строках `1–4` каждого `.swift`-файла.
   - `Zero-Hardcode`: никаких сырых чисел, hex-кодов и строковых литералов иконок внутри `View.body` — все константы вынесены в токены `DesignSystem/Tokens` или локальный `private enum ...Tokens`.
   - Все интерактивные контролы строятся поверх `.buttonStyle(.plain)` + `.pointingHandCursor()`, чтобы системный стиль macOS Aqua не пробивал кастомную тему.

---

## 2. Шаг 1 — Токены, Примитивы и Составные Паттерны `DesignSystem`

### 2.1. Семантическая палитра и тоны (`Tokens/ThemePalette.swift`, `LightTheme.swift`, `WarmGraphiteTheme.swift`)

Обновить `Sources/DesignSystem/Tokens/ThemePalette.swift` (`<220` строк):
- `ThemePalette: Sendable, Equatable` включает `22` цветовых слота + метаданные:
  - Метаданные: `id: String`, `colorScheme: ColorScheme`, `backgroundPatternAssetName: String`.
  - Поверхности (`6`): `surfaceWindow`, `surfaceContent`, `surfaceElevated`, `surfaceInput`, `surfaceHover`, `surfaceSelected`.
  - Текст (`4`): `textPrimary`, `textSecondary`, `textMuted`, `textOnAccent`.
  - Контуры и тень (`5`): `borderStrong`, `borderSubtle`, `borderHover`, `divider`, `cardShadowColor`.
  - Акценты и статусы (`7`): `accentPrimary`, `accentViolet`, `accentTeal`, `statusSuccess`, `statusInfo`, `statusWarning`, `statusError`.
- Сохранить существующие `AppBackgroundAssetTokens`, `Color.init(hex:opacity:)`, `EnvironmentValues.theme` (`@Entry var theme: ThemePalette = .warmGraphite`) и `View.appAppearanceEnvironment(palette:locale:)`.
- Добавить `nonisolated package enum DSTone: String, CaseIterable, Sendable`:
  - Кейсы: `.neutral`, `.accent`, `.success`, `.info`, `.warning`, `.danger`, `.violet`, `.teal`.
- В `package extension ThemePalette` добавить методы:
  - `func foregroundColor(for tone: DSTone) -> Color` (`.neutral -> textSecondary`, `.accent -> accentPrimary`, `.success -> statusSuccess`, `.info -> statusInfo`, `.warning -> statusWarning`, `.danger -> statusError`, `.violet -> accentViolet`, `.teal -> accentTeal`);
  - `func subtleFillColor(for tone: DSTone) -> Color` (`.neutral -> surfaceElevated`, иначе `foregroundColor(for: tone).opacity(DSOpacity.tintSubtle)`);
  - `func subtleBorderColor(for tone: DSTone) -> Color` (`.neutral -> borderSubtle`, иначе `foregroundColor(for: tone).opacity(DSOpacity.borderTint)`);
  - Доменные мапперы (`package import Domain` в `ThemePalette.swift`):
    - `func tone(for status: MCPServerRuntimeStatus) -> DSTone` (`.connected -> .success`, `.authRequired -> .warning`, `.error -> .danger`, `.connecting -> .info`, `.disconnected -> .neutral`);
    - `func tone(for level: AgentLogLevel) -> DSTone` (`.success -> .success`, `.info -> .info`, `.warning -> .warning`, `.error -> .danger`);
    - `func tone(for badge: AtMentionBadgeKind) -> DSTone` (`.file, .directory -> .info`, `.symbol -> .violet`, `.contextNode -> .teal`, `.git -> .warning`, `.subagent -> .accent`, `.artifact -> .success`, `.mcpResource -> .teal`);
    - `func tone(for category: AtMentionCategoryKind) -> DSTone` (делегирует `tone(for: category.defaultBadge)`).

Обновить `Themes/LightTheme.swift` и `Themes/WarmGraphiteTheme.swift` точно по таблице:

| Слот | `LightTheme` (`id = "light"`) | `WarmGraphiteTheme` (`id = "warmGraphite"`) |
| :--- | :--- | :--- |
| `surfaceWindow` | `0xF3EEE7` | `0x3A6279` |
| `surfaceContent` | `0xFFFFFF` | `0x272824` |
| `surfaceElevated` | `0xF8F5F0` | `0x30322C` |
| `surfaceInput` | `0xF3EFE8` | `0x1E1F1C` |
| `surfaceHover` | `0x18181B` (`opacity: 0.05`) | `0xFFFFFF` (`opacity: 0.07`) |
| `surfaceSelected` | `0x2F5D7C` (`opacity: 0.11`) | `0x5B93B6` (`opacity: 0.18`) |
| `textPrimary` | `0x18181B` | `0xFFFFFF` |
| `textSecondary` | `0x646872` | `0xFFFFFF` (`opacity: 0.62`) |
| `textMuted` | `0x989DA8` | `0xFFFFFF` (`opacity: 0.40`) |
| `textOnAccent` | `0xFFFFFF` | `0x101518` |
| `borderStrong` | `0x18181B` | `0xFFFFFF` |
| `borderSubtle` | `0x18181B` (`opacity: 0.12`) | `0xFFFFFF` (`opacity: 0.12`) |
| `borderHover` | `0x18181B` (`opacity: 0.28`) | `0xFFFFFF` (`opacity: 0.28`) |
| `divider` | `0x18181B` (`opacity: 0.08`) | `0x3A3C36` |
| `cardShadowColor` | `0x000000` | `0x000000` |
| `accentPrimary` | `0x2F5D7C` | `0x5B93B6` |
| `accentViolet` | `0x6D4FD6` | `0xA78BFA` |
| `accentTeal` | `0x0D9488` | `0x2DD4BF` |
| `statusSuccess` | `0x169C52` | `0x4AC97E` |
| `statusInfo` | `0x1C74DA` | `0x5EA8F8` |
| `statusWarning` | `0xCC840E` | `0xEEB648` |
| `statusError` | `0xD63630` | `0xF2645C` |

### 2.2. Универсальные шкалы и иконки (`Tokens/DesignSystemScaleTokens.swift`, `Tokens/AppSymbols.swift`)

Создать `Sources/DesignSystem/Tokens/DesignSystemScaleTokens.swift` (`~220` строк):
- `nonisolated package enum DSSpacing`: `xxs: CGFloat = 2`, `xs: CGFloat = 4`, `sm: CGFloat = 6`, `md: CGFloat = 8`, `lg: CGFloat = 12`, `xl: CGFloat = 16`, `xxl: CGFloat = 20`, `xxxl: CGFloat = 24`.
- `nonisolated package enum DSRadius`: `xs: CGFloat = 4`, `sm: CGFloat = 6`, `md: CGFloat = 8`, `lg: CGFloat = 10`, `card: CGFloat = 12`.
- `nonisolated package enum DSStroke`: `subtle: CGFloat = 1`, `focused: CGFloat = 1.5`, `strong: CGFloat = 2`.
- `nonisolated package enum DSOpacity`: `tintSubtle: Double = 0.12`, `tintHover: Double = 0.20`, `borderTint: Double = 0.38`, `disabled: Double = 0.45`, `cardShadow: Double = 0.35`, `popoverShadow: Double = 0.24`, `modalBackdrop: Double = 0.42`.
- `nonisolated package enum DSControlMetrics`: `compactHeight: CGFloat = 24`, `regularHeight: CGFloat = 28`, `largeHeight: CGFloat = 32`, `iconSlot: CGFloat = 24`, `largeIconSlot: CGFloat = 28`, `tileHeight: CGFloat = 58`, `treeRowHeight: CGFloat = 28`, `treeIndentStep: CGFloat = 16`, `modalDefaultWidth: CGFloat = 560`, `modalMinHeight: CGFloat = 220`, `popoverDefaultWidth: CGFloat = 260`.
- `package enum DSTypography`:
  - `pageTitle` (`.title3.weight(.semibold)`), `sectionTitle` (`.headline`), `cardTitle` (`.subheadline.weight(.semibold)`), `body` (`.body`), `bodyMedium` (`.body.weight(.medium)`), `callout` (`.callout`), `caption` (`.caption`), `captionMedium` (`.caption.weight(.medium)`), `microBadge` (`.caption2.weight(.semibold)`), `monoBody` (`.callout.monospacedDigit()`), `monoCaption` (`.caption.monospaced()`), `monoMicro` (`.caption2.monospaced().weight(.semibold)`).
- `package enum DSAnimation`:
  - `hover = Animation.easeInOut(duration: 0.12)`, `micro = Animation.easeInOut(duration: 0.15)`, `panelSpring = Animation.spring(duration: 0.24, bounce: 0)`, `listReorder = Animation.spring(response: 0.26, dampingFraction: 0.82)`, `orbitSpin = Animation.linear(duration: 1.15).repeatForever(autoreverses: false)`, `pulse = Animation.easeInOut(duration: 0.85).repeatForever(autoreverses: true)`.

Создать `Sources/DesignSystem/Tokens/AppSymbols.swift` (`~200` строк):
- `nonisolated package enum AppSymbols` со сгруппированными константами SF Symbols для навигации, поиска (`magnifyingglass`, `xmark.circle.fill`, `xmark`), настроек (`gearshape`), тем (`circle.lefthalf.filled`, `sun.max.fill`, `moon.stars.fill`), вкладок, статусов (`checkmark.circle.fill`, `info.circle.fill`, `exclamationmark.triangle.fill`, `xmark.octagon.fill`, `exclamationmark.shield.fill`), плиток (`pin`, `pin.fill`, `info.circle`, `cpu`, `server.rack`, `link`, `bolt.fill`), деревьев (`chevron.right`, `chevron.down`, `folder`, `doc.text`), чата/промпта (`plus`, `arrow.up`, `mic`, `stop.fill`, `terminal`, `text.bubble`, `sparkles`) и Git/IDE (`arrow.triangle.branch`, `arrow.uturn.backward`, `arrow.up.forward.app`).
- `nonisolated package enum AppSystemDefaults`:
  - `initialToolTipDelayKey = "NSInitialToolTipDelay"`, `initialToolTipDelayMilliseconds = 120`, `static func configureToolTipDelay(in userDefaults: UserDefaults = .standard)`.

### 2.3. Локализация и Accessibility ID (`AppAccessibilityIDs+DesignSystem.swift`, `AppStrings+DesignSystem.swift`)

- **ВАЖНО:** все `30` двуязычных ключей (`ds.mode.*`, `ds.gallery.*`, `ds.modal.*`, `ds.banner.*`) **УЖЕ добавлены** Координатором в `Localizable.xcstrings` (`EN` + кириллический `RU`). **НЕ редактируй** `Localizable.xcstrings`!
- Создать `Sources/DesignSystem/Accessibility/AppAccessibilityIDs+DesignSystem.swift` (`<120` строк):
  - `AppAccessibilityIDs.DesignSystem` (идентификаторы переключателя режима `modeSwitcher`, стенда `galleryRoot`, демо-кнопок `demoBannerButton`, `demoEscalationButton`, `demoModalButton`, `demoPopoverButton`, `searchField`) и `AppAccessibilityIDs.Modal` (`bannerContainer`, `bannerDismissButton`, `sheetContainer`, `sheetCloseButton`, `escalationContainer`, `escalationAllowOnceButton`, `escalationAllowSessionButton`, `escalationDenyButton`) строго через `AppAccessibilityIDs.scopedID(...)`.
- Создать `Sources/DesignSystem/Localization/AppStrings+DesignSystem.swift` (`<180` строк):
  - `AppStrings.DesignSystem` и `AppStrings.Modal` поверх `AppStrings.tr(...)` и `AppStrings.trFormat(...)`, использующие готовые ключи:
    - `ds.mode.smoke`, `ds.mode.showcase`
    - `ds.gallery.title`, `ds.gallery.subtitle`, `ds.gallery.section.palette`, `ds.gallery.section.buttons`, `ds.gallery.section.inputs`, `ds.gallery.section.badges`, `ds.gallery.section.patterns`, `ds.gallery.searchPlaceholder`, `ds.gallery.clearInputTooltip`, `ds.gallery.demoBannerButton`, `ds.gallery.demoEscalationButton`, `ds.gallery.demoModalButton`, `ds.gallery.demoPopoverButton`
    - `ds.modal.closeTooltip`, `ds.modal.closeButton`, `ds.modal.escalation.title`, `ds.modal.escalation.queueFormat`, `ds.modal.escalation.allowOnce`, `ds.modal.escalation.allowSession`, `ds.modal.escalation.deny`, `ds.modal.placeholder.settingsTitle`, `ds.modal.placeholder.diffTitle`, `ds.modal.placeholder.mcpEditorTitle`, `ds.modal.placeholder.modelEditorTitle`, `ds.modal.placeholder.browserTitle`, `ds.modal.placeholder.shadowTitle`, `ds.modal.placeholder.body`, `ds.banner.dismissTooltip`.

### 2.4. Базовые атомы (`Primitives/`)

1. **`Primitives/DSButtonPrimitives.swift` (`~260` строк):**
   - `nonisolated package enum DSButtonVariant: String, CaseIterable, Sendable { case primary, secondary, ghost, destructive }`
   - `nonisolated package enum DSControlSize: String, CaseIterable, Sendable { case compact, regular, large }`
   - `package struct DSButton: View`:
     - Параметры: `title: String`, `leadingSymbol: String? = nil`, `trailingSymbol: String? = nil`, `variant: DSButtonVariant = .secondary`, `size: DSControlSize = .regular`, `isLoading: Bool = false`, `isDisabled: Bool = false`, `accessibilityID: String? = nil`, `action: () -> Void`.
     - Стиль (`2pt -> 1pt` правило):
       - `.primary`: заливка `theme.accentPrimary`, текст `theme.textOnAccent`, рамка `DSStroke.subtle` `theme.accentPrimary` (при hover лёгкое осветление/затемнение через opacity/overlay).
       - `.secondary`: заливка `isHovered ? theme.surfaceHover : theme.surfaceElevated`, текст `theme.textPrimary`, рамка `DSStroke.subtle` `isHovered ? theme.borderHover : theme.borderSubtle`.
       - `.ghost`: заливка `isHovered ? theme.surfaceHover : .clear`, текст `isHovered ? theme.textPrimary : theme.textSecondary`, без рамки.
       - `.destructive`: заливка `theme.subtleFillColor(for: .danger)`, текст `theme.statusError`, рамка `DSStroke.subtle` `theme.subtleBorderColor(for: .danger)`.
     - Строго `.buttonStyle(.plain)`, `.pointingHandCursor()`, `DSRadius.sm`.
   - `nonisolated package enum DSIconButtonVariant: Sendable, Equatable { case ghost, outlined }`
   - `package struct DSIconButton: View`:
     - Параметры: `systemImage: String`, `tooltip: String = ""`, `variant: DSIconButtonVariant = .ghost`, `size: DSControlSize = .regular`, `isActive: Bool = false`, `rotationDegrees: Double = 0`, `accessibilityID: String? = nil`, `action: () -> Void`.
     - Квадратный слот (`24×24` для `compact/regular`, `28×28` для `large`), `.help(tooltip)` (если не пуст), `.pointingHandCursor()`.

2. **`Primitives/DSInputAndSelectionPrimitives.swift` (`~320` строк):**
   - `package struct DSTextField: View`:
     - Параметры: `placeholder: String`, `text: Binding<String>`, `leadingSymbol: String? = nil`, `isSearch: Bool = false`, `clearTooltip: String = ""`, `accessibilityID: String? = nil`, `onSubmit: (() -> Void)? = nil`.
     - Внутри `@FocusState private var isFocused: Bool`. Подложка `theme.surfaceInput`, скругление `DSRadius.sm`, обводка `isFocused ? DSStroke.focused : DSStroke.subtle` цветом `isFocused ? theme.accentPrimary : (isHovered ? theme.borderHover : theme.borderSubtle)`. Если `isSearch` (иконка `AppSymbols.search` по умолчанию) и `!text.isEmpty` — справа рендерится кнопка быстрой очистки `AppSymbols.clearText`.
   - `package struct DSToggle: View`:
     - Параметры: `title: String`, `subtitle: String? = nil`, `isOn: Binding<Bool>`, `accessibilityID: String? = nil`.
     - Кастомная тактильная капсула свитчера (`surfaceInput` + `1pt borderSubtle` в выкл / `accentPrimary` во вкл, кружок `textOnAccent` / `textSecondary`) с анимацией `DSAnimation.micro` и `.pointingHandCursor()`.
   - `package struct DSSegmentItem<ID: Hashable & Sendable>: Identifiable, Sendable`:
     - `id: ID`, `title: String`, `systemImage: String? = nil`, `accessibilityID: String? = nil`.
   - `package struct DSSegmentedControl<ID: Hashable & Sendable>: View`:
     - Параметры: `items: [DSSegmentItem<ID>]`, `selection: Binding<ID>`, `size: DSControlSize = .regular`, `accessibilityID: String? = nil`.
     - Подложка трека `theme.surfaceInput` + `1pt theme.borderSubtle` (`DSRadius.md`), выбранный сегмент — плашка `theme.surfaceContent` + `1pt theme.borderHover` (`DSRadius.sm`) и `theme.textPrimary`, неактивные — `theme.textSecondary` (`theme.textPrimary` при hover).

3. **`Primitives/DSSurfaceAndBadgePrimitives.swift` (`~260` строк):**
   - `package struct DSSurfaceCard<Content: View>: View`:
     - Вложенная карточка `theme.surfaceElevated`, скругление `DSRadius.lg`, рамка `DSStroke.subtle` `theme.borderSubtle`, настраиваемый `padding: CGFloat = DSSpacing.lg`.
   - `package struct DSBadge: View`:
     - Параметры: `text: String`, `systemImage: String? = nil`, `tone: DSTone = .neutral`, `isMonospaced: Bool = false`, `accessibilityID: String? = nil`.
     - Заливка `theme.subtleFillColor(for: tone)`, рамка `DSStroke.subtle` `theme.subtleBorderColor(for: tone)`, текст `tone == .neutral ? theme.textSecondary : theme.foregroundColor(for: tone)`.
   - `package struct DSChip: View`:
     - Интерактивная плашка тега/вложения (`text`, `codePrefix: String? = nil`, `systemImage: String? = nil`, `tone: DSTone = .neutral`, `accessibilityID: String? = nil`, `onTap: (() -> Void)? = nil`, `onRemove: (() -> Void)? = nil`).
   - `package struct DSDivider: View` (`axis: Axis = .horizontal`, толщина `DSStroke.subtle`, цвет `theme.divider`).
   - `package struct DSEmptyState: View` (`systemImage: String`, `title: String`, `subtitle: String? = nil`, `actionTitle: String? = nil`, `onAction: (() -> Void)? = nil`, `accessibilityID: String? = nil`).

### 2.5. Составные Паттерны (`Patterns/`)

1. **Синхронизация `Patterns/TabbedCardContainer.swift`:**
   - В `TabbedCardMetrics` привязать `bodyCornerRadius = DSRadius.card` (`12`) и `borderWidth = DSStroke.strong` (`2`) — численные значения остаются прежними (`12` и `2`), все существующие тесты в `ThemeAndWorkbenchLayoutTests.swift` продолжают проходить 1-в-1!
   - В `TabbedCardContainer` заменить обводку активной рамки с `theme.textPrimary` на семантически точный `theme.borderStrong` (в Light и Warm Graphite его цвет идентичен `#18181B` / `#FFFFFF`, но теперь архитектурно управляется отдельным токеном контура).
2. **`Patterns/DSInfoTile.swift` (`~320` строк):**
   - Чистые value-модели `DSInfoTileTag: Identifiable, Sendable, Equatable` (`id`, `label`, `systemImage: String?`, `tone: DSTone`) и `DSInfoTileModel: Identifiable, Sendable, Equatable` (`id: String`, `codeBadge: String?`, `title: String`, `tone: DSTone`, `isPinned: Bool`, `isActive: Bool`, `activeCount: Int?`, `tags: [DSInfoTileTag]`, `trailingSymbol: String?`).
   - `package struct DSInfoTile: View`:
     - Высота `DSControlMetrics.tileHeight` (`58pt`), скругление `DSRadius.lg` (`10pt`), поверхность `isSelected ? theme.surfaceSelected : theme.surfaceElevated`, обводка `isSelected ? DSStroke.focused : DSStroke.subtle` цветом `isSelected ? accentColor : (isHovered ? theme.borderHover : theme.borderSubtle)`.
     - Слева вертикальная рейка (`24pt`) с кнопкой булавки (`pin.fill` под `45°` / `pin`) и точками грипа; справа верхний ряд (`[CODE]` моно-чип + заголовок + индикатор активности/кольцо спиннера при `isActive`), `1pt` разделитель и нижний ряд `DSChip`-тегов + кнопка аксессуара (`onSelect`, `onTogglePin`, `onAccessoryTap`).
3. **`Patterns/DSListBannerAndOverlayPatterns.swift` (`~380` строк):**
   - `package struct DSTreeRow<TrailingActions: View>: View` (и перегрузка без `TrailingActions`):
     - Параметры: `title: String`, `subtitle: String? = nil`, `systemImage: String`, `indentLevel: Int = 0`, `isExpandable: Bool = false`, `isExpanded: Bool = false`, `isSelected: Bool = false`, `badgeText: String? = nil`, `tone: DSTone = .neutral`, `accessibilityID: String? = nil`, `onToggleExpand: (() -> Void)? = nil`, `onSelect: () -> Void`, `@ViewBuilder trailingActions: () -> TrailingActions`.
     - Строка высоты `>= DSControlMetrics.treeRowHeight`, отступ слева `CGFloat(indentLevel) * DSControlMetrics.treeIndentStep`, подсветка `isSelected ? theme.surfaceSelected : (isHovered ? theme.surfaceHover : .clear)` и `1pt` рамка при выборе.
   - `package struct DSBanner<ActionsContent: View, DetailContent: View>: View` (плюс удобные `init` без `DetailContent` и/или с кнопкой закрытия `onDismiss`):
     - Принимает `tone: DSTone`, `leadingSymbol: String? = nil` (дефолт по `tone`), `code: String? = nil`, `title: String`, `message: String`, `accessibilityID: String? = nil`, `onDismiss: (() -> Void)? = nil`, `@ViewBuilder actions`, `@ViewBuilder detail`.
     - Карточка `theme.surfaceElevated`, скругление `DSRadius.md`, обводка `DSStroke.subtle` `theme.subtleBorderColor(for: tone)`.
   - `package struct DSPopoverContainer<Content: View>: View` + `package struct DSPopoverOptionRow: View`:
     - Всплывающий контейнер `theme.surfaceContent` с рамкой `DSStroke.subtle` `theme.borderHover`, скруглением `DSRadius.md` и тенью `DSOpacity.popoverShadow`, плюс интерактивные строки выбора с галочкой `isSelected`.
   - `package struct DSModalFrame<Content: View, FooterContent: View>: View` (и перегрузка без кастомного `FooterContent`):
     - Модальный каркас в фирменном стиле папочных карточек: `theme.surfaceContent`, скругление `DSRadius.card` (`12pt`), обводка **`DSStroke.strong` (`2pt`) `theme.borderStrong`**, тень `DSOpacity.cardShadow`, шапка с иконкой/заголовком и `DSIconButton` закрытия (`onClose`), `DSDivider`, контентная область и футер кнопок.

---

## 3. Шаг 2 — Стенд `DesignSystemGalleryView`, Хост `ModalRouter` и Живой Smoke Showcase

### 3.1. Стенд компонентов (`Gallery/DesignSystemGalleryView.swift`, `~340` строк)
- `package struct DesignSystemGalleryView: View`:
  - Опциональные колбэки живых демо-триггеров (`onTriggerBanner: (() -> Void)? = nil`, `onTriggerEscalation: (() -> Void)? = nil`, `onTriggerModal: (() -> Void)? = nil`), чтобы стенд работал одинаково чисто и автономно в `#Preview`, и внутри живого окна `BootstrapSmokeDiagnosticsView`!
  - Скроллируемая витрина с живым фильтром `DSTextField(isSearch: true)` по секциям:
    1. Свотчи ключевых слотов `ThemePalette` и всех `8` тонов `DSTone` (`DSBadge`).
    2. Все варианты и размеры `DSButton` (`primary`, `secondary`, `ghost`, `destructive`, `isLoading`) и `DSIconButton` + кнопка открытия живого `.popover` с `DSPopoverContainer` / `DSPopoverOptionRow` (и демо-кнопки `Banner / Escalation / Modal`, если переданы колбэки).
    3. Интерактивные `DSTextField`, `DSToggle` и `DSSegmentedControl`.
    4. `DSSurfaceCard`, удаляемые `DSChip` и `DSEmptyState`.
    5. Живые интерактивные `DSInfoTile` (с кликабельным пином и выбором), дерево `DSTreeRow` (с раскрытием узла) и примеры `DSBanner`.
- Внизу файла два `#Preview` макроса: `"DesignSystem — Warm Graphite"` (`.warmGraphite`) и `"DesignSystem — Light"` (`.light`).

### 3.2. Хост модалок и баннеров в `AppComposition` (`WorkbenchModalHostModifier.swift`, `~240` строк)
- Создать `Sources/AppComposition/WorkbenchModalHostModifier.swift`:
  - `package extension View { func workbenchModalHost(router: ModalRouter, manager: LanguageManager) -> some View }`
  - Реактивно отображает поверх окна:
    1. **Верхний неблокирующий баннер (`router.activeBanner`):** плавающий `DSBanner` по центру сверху (под `WorkbenchHeaderBar`, с отступом и `maxWidth: 620`), маппящий `WorkbenchAlertSeverity` (`.info -> .info`, `.warning -> .warning`, `.error -> .danger`), `code`, `title`, `message` и кнопку закрытия `router.dismissBanner()`.
    2. **Диалог эскалации безопасности (`router.pendingEscalation`)** или **Модальный лист (`router.activeSheet`)**:
       - Полупрозрачный затемняющий оверлей `Color.black.opacity(DSOpacity.modalBackdrop)` + центрированный `DSModalFrame` (приоритет у `pendingEscalation`, если открыты оба; закрытие `activeSheet` по кнопке `X` или клику на фон вызывает `router.dismissSheet()`).
       - Для `WorkbenchEscalationRequest` рендерит детали (`commandLine` + `verdict.summary`, `hook` + `actualSHA256`, либо `mcp` сервер/инструмент), бейдж очереди `router.escalationQueueCount` (если `> 1`) и 3 кнопки `DSButton`: `Deny` (`.destructive` -> `.deny`), `Allow for Session` (`.secondary` -> `.approveForSession`), `Allow Once` (`.primary` -> `.approveOnce`).
       - Для `WorkbenchModalDestination` рендерит локализованный заголовок маршрута (`settings`, `diffViewer`, `mcpConnectorEditor`, `modelEditor`, `browserTakeover`, `shadowDryRunReview`), идентификатор маршрута `destination.id` моно-бейджем `DSBadge`, информативное тело `AppStrings.Modal.placeholderBody(manager:)` и кнопку `Close` (`router.dismissSheet()`).

### 3.3. Интеграция в `AppEnvironmentContainer.swift` и `BootstrapSmokeDiagnosticsView.swift`
- В `AppEnvironmentContainer.init(...)` вызвать `AppSystemDefaults.configureToolTipDelay(in: userDefaults)`.
- Обновить `BootstrapSmokeDiagnosticsView.swift` (`<300` строк):
  - **Сохранить все существующие `AppAccessibilityIDs.Smoke.*` идентификаторы** (`rootContainer`, `metricsSummaryLabel`, `activeLocaleLabel`, `createScratchButton`, `languageSegmentEnglish`, `languageSegmentRussian`, `languageSegmentSystem`), чтобы все существующие тесты в `AppCompositionTests` оставались на `100%` зелёными!
  - Заменить системные `.bordered` / `.borderedProminent` и хардкод `.green` / `.quaternary` на `DSBadge(tone: .success)`, `DSSegmentedControl` (для `AppThemeMode` и переключателя режима `Smoke Diagnostics ↔ DesignSystem Showcase`), `DSButton` (`.secondary` для кнопок локали с сохранением их `AppAccessibilityIDs.Smoke.languageSegment*` и `.primary` для `New Scratch Session`) и `DSDivider`.
  - Подключить `.workbenchModalHost(router: workbench.modalRouter, manager: manager)` к корневому `WorkbenchShell`.
  - В режиме `DesignSystem Showcase` рендерить `DesignSystemGalleryView` с живыми колбэками в `workbench.modalRouter` (`showBanner`, `enqueueEscalation`, `present(.settings)`), а также добавить эти 3 быстрые демо-кнопки в диагностическую панель `Smoke`, чтобы модалки и баннеры проверялись в один клик.

### 3.4. Модульные и интеграционные тесты (`Tests/`)
1. `Tests/DesignSystemTests/Phase3BDesignSystemTests.swift` (`~260` строк):
   - Тесты полноты и различия цветовых слотов `LightTheme` и `WarmGraphiteTheme`, контрастных пар `accentPrimary / textOnAccent` и `borderStrong`.
   - Тесты резолвера `DSTone` для всех кейсов `MCPServerRuntimeStatus`, `AgentLogLevel`, `AtMentionBadgeKind`, `AtMentionCategoryKind`.
   - Тесты шкал `DSSpacing`, `DSRadius`, `DSStroke`, `DSControlMetrics`, `AppSymbols`, `AppSystemDefaults.configureToolTipDelay(in:)` на изолированном `UserDefaults(suiteName:)`.
   - Тесты двуязычной локализации (`EN` vs кириллический `RU`) всех методов `AppStrings.DesignSystem` и `AppStrings.Modal`, детерминированности `AppAccessibilityIDs.DesignSystem` / `AppAccessibilityIDs.Modal` и инициализации `DSInfoTileModel` / `DesignSystemGalleryView`.
2. `Tests/AppCompositionTests/ModalHostAndShowcaseTests.swift` (`~150` строк):
   - Тесты жизненного цикла `ModalRouter` совместно с `AppEnvironmentContainer` (показ/сброс `WorkbenchAlertBanner`, FIFO-разрешение двух подряд эскалаций `commandPermission` и `untrustedHook`, открытие/закрытие `present(.settings)` и проверка регистрации `NSInitialToolTipDelay == 120` в переданном `UserDefaults`).
