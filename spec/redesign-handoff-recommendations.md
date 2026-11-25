# Бортовая карта для UI-редизайна, стабилизации и финальной Фазы 5 (`Cutover`)

> **Назначение документа:** Актуальная архитектурная шпаргалка после завершения **Фаз 0–4 и сквозного Principal-рефакторинга**. Используется при проведении визуального редизайна, исправлении живых UX-багов в `MCP COOP.app` и выполнении финальной **Фазы 5 (`Cutover`)**.
> **Связанные спецификации:**
> - Главная архитектурная спецификация: [mcp-coop-architecture-v2-master-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/mcp-coop-architecture-v2-master-sdd.md)
> - Отчёт Principal-аудита и рефакторинга (`До / После`): [architecture-principal-audit-report.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/architecture-principal-audit-report.md)
> - Спецификации завершённых фаз 1–4: [phase-1-foundation-domain-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-1-foundation-domain-sdd.md), [phase-2-headless-engine-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-2-headless-engine-sdd.md), [phase-3a-state-and-adapters-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3a-state-and-adapters-sdd.md), [phase-3b-design-system-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-3b-design-system-sdd.md), [phase-4-features-and-workbench-sdd.md](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/spec/phase-4-features-and-workbench-sdd.md)

---

## 1. Актуальное состояние репозитория (`Фазы 0–4 + Principal Hardening завершены`)

Вся целевая модульная архитектура (`App/` + `Packages/AgenticFactoryKit/`, `17` модульных таргетов + `10` тест-таргетов = `27` таргетов, `Swift 6.2`, `macOS 26`) полностью собрана, очищена от дублей и проходит все гейты с нулём замечаний:
- **`kit-dev-tools.py audit` / `make audit` (`395` файлов в `App/` + `27` таргетах):** `0 issues`;
- **`Homebrew PMD CPD`:** все реальные `DRY`-клоны в `Domain`, `Engine*`, `Feature*` и `Tests/` устранены;
- **`swift test --package-path Packages/AgenticFactoryKit`:** `276` unit-тестов в `74` сьютах (`10` тест-таргетов) — `100% PASSED`, `0 warnings`;
- **Мгновенный двухфазный старт (`0 ms` фриза `@MainActor`):** `Frame 0` сразу рендерит `WorkbenchShell` с сохранённой темой и языком из `UserDefaults`, параллельно в `@concurrent` пуле подхватывает каталог проектов/настроек и выделяет прошлый чат, а тяжёлые `AST`/`.context/`/Git/`JSONL` доезжают в фоне без блокировки UI (`LivePorts+BackgroundExecution.swift`);
- **`xcodebuild -scheme AgenticFactoryApp` / `make install-new`:** `BUILD SUCCEEDED` (собирает Release `/Applications/MCP COOP.app`, параллельный запуск `make run-new` рядом со старым `make run`);
- **Граф контекста `.context/` (`SCHEMA.md v3.0`):** полностью переведён на `v3.0` (`66` узлов: `1` `GraphIndex`, `5` `System`, `43` `Module`, `9` `Contract`, `5` `Workflow`, `3` `DecisionLog`; `03-context-check.py --strict`: `errors=0 | warnings=0`), папочные `README.md` поглощены и удалены;
- **Легаси-контуры (`agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/` и архив `con-old/`):** перенесены за пределы корня репозитория в `../agentic-factory-archive/`.

---

## 2. Точки входа для визуального редизайна и правки UI-багов

Благодаря полному соблюдению `Zero-Hardcode` и `Single Source of Truth` визуальный редизайн выполняется централизованно в `DesignSystem` без переписывания бизнес-логики и рантайма:

1. **Палитра цветов, типографика, отступы, радиусы и иконки (`Sources/DesignSystem/Tokens/`):**
   - [ThemePalette.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/ThemePalette.swift) (`23` семантических слота, включая `modalBackdrop` и мапперы `DSTone`) и темы [LightTheme.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/Themes/LightTheme.swift) / [WarmGraphiteTheme.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/Themes/WarmGraphiteTheme.swift);
   - [DesignSystemScaleTokens.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/DesignSystemScaleTokens.swift) (`DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSControlMetrics`, `DSTypography`, `DSAnimation`);
   - [AppSymbols.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols.swift) и [AppSymbols+Features.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Tokens/AppSymbols+Features.swift) — **единственный** источник всех SF Symbols во всём приложении (`0` локальных `Symbols` в фичах; каждая иконка автоматически проверяется через `NSImage(systemSymbolName:)` в `DesignSystemTests`).
2. **Атомы, составные паттерны, каркас окна и витрина (`Sources/DesignSystem/`):**
   - `Primitives/` (`DSButton`, `DSIconButton`, `DSTextField`, `DSToggle`, `DSSegmentedControl`, `DSSurfaceCard`, `DSBadge`, `DSChip`, `DSDivider`, `DSEmptyState`);
   - `Patterns/` (`TabbedCardContainer`, `DSInfoTile`, `DSTreeRow`, `DSBanner`, `DSPopoverContainer`, `DSPopoverOptionRow`, `DSModalFrame`);
   - `Shell/` (`WorkbenchShell`, `WorkbenchHeaderBar`, `WorkbenchLayoutState`, `WorkbenchSidebarTabs`);
   - `Gallery/` ([DesignSystemGalleryView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Gallery/DesignSystemGalleryView.swift)) — интерактивный `#Preview`-стенд для быстрой обкатки нового стиля в обеих темах.
3. **Сборка экранов и живых адаптеров (`Sources/AppComposition/` и `Sources/Feature*`):**
   - Корневая раскладка вкладок главного окна: [WorkbenchRootView.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchRootView.swift) и модальный хост [WorkbenchModalHostModifier.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift);
   - При починке функциональных связок UI ↔ движок проверяются гексагональные адаптеры `Live*Ports.swift` и `RuntimeEventStreamBinder.swift` в `AppComposition/`, а также `@Observable`-сторы в `PresentationState/`.

> [!WARNING]
> **Флаг `MCP_COOP_DISABLE_KEYCHAIN=1` в схеме Xcode (`⌘R`):**
> В схеме [AgenticFactoryApp.xcscheme](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory.xcodeproj/xcshareddata/xcschemes/AgenticFactoryApp.xcscheme) выставлен `MCP_COOP_DISABLE_KEYCHAIN=1` (`InMemoryKeychainStore`), чтобы ad-hoc пересборки при редизайне не вызывали системный запрос пароля связки ключей macOS. Для проверки сохранения реальных API-ключей между перезапусками снимите этот флаг в схеме (либо запускайте через `make run-new`).

---

## 3. Что осталось по плану миграции: Фаза 5 (`Cutover`)

В архитектурном плане осталась **ровно одна финальная фаза — Фаза 5 (`Cutover`)**:
1. **Порядок выполнения:** рекомендуется проводить Фазу 5 **после** завершения визуального редизайна и вычистки живых продуктовых багов в `MCP COOP.app`, пока старый монолит `agentic-factory` ещё доступен для параллельного запуска (`make run`) как эталон поведения. Если референс старого приложения больше не нужен, Фазу 5 можно выполнить сразу.
2. **Чеклист Фазы 5 (`Cutover`):**
   - переключить основную схему Xcode, `Makefile` (`make run` / `make install`) и `./scripts/install-release.sh` на новый модульный таргет `MCP COOP` (`App/`), убрать временный dev-флаг `MCP_COOP_DISABLE_KEYCHAIN=1` из релизного/основного контура;
   - перенести и актуализировать сквозные `XCUITest`-сценарии в `UITests/` поверх `AppAccessibilityIDs`;
   - одним чистым коммитом удалить легаси-директории `agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/`, архив `con-old/` и старые таргеты из `.xcodeproj`;
   - убрать `agentic-factory*` из `index.md -> workspace.ignored_dirs` и прогнать синхронизацию уже переведённого графа `.context/` (`01-context-scan.py -> 02-context-sync.py -> 03-context-check.py --strict`) с учётом перенесённых `UITests/`.

---

## 4. Незыблемые инженерные инварианты при любых правках (`AGENTS.md`)

- **Никакого обхода `DesignSystem`:** запрещены локальные `enum Symbols`, сырые строки SF Symbols, `.bordered`/`.borderedProminent`, сырые `Color.black` / hex-цвета, `AnyView` и `ObservableObject`.
- **Потолок файлов `< 500` строк (`AC-6`):** все файлы в `App/`, `Sources/` и `Tests/` обязаны оставаться связными и строго короче `500` строк.
- **Вневременные комментарии и чистая локализация:** в `.swift` файлах запрещены упоминания `Phase / Фаза / Slice / Слайс / spec/phase-*`; в [Localizable.xcstrings](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/DesignSystem/Localization/Resources/Localizable.xcstrings) (`650` ключей) запрещены временные заглушки и всегда поддерживается 100% EN/RU паритет.
- **Запрет блокировки `@MainActor` (`SE-0461`):** в `AppComposition` (`uiSwiftSettings`) любые новые вызовы дискового I/O, Git-процессов, Keychain или AST-сканеров обязаны оборачиваться в `@concurrent` функции в [LivePorts+BackgroundExecution.swift](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+BackgroundExecution.swift), чтобы никогда не блокировать главный поток UI.
- **Автоматизированные гейты (`Makefile`):** `make prep MODULE=<Target>` перед стартом задачи, `make audit` для мгновенной проверки инвариантов + `PMD CPD` и **`make verify`** как единый финальный паспорт (`audit` + `swift test` + `xcodebuild`).
