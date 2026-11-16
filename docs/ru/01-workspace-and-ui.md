# 01 · Модульный Workbench Shell, DesignSystem и нативный UI

<p align="left">
  <a href="../en/01-workspace-and-ui.md">🇺🇸 English</a> · <strong>🇷🇺 Русский</strong>
</p>

> **Навигация по презентации:** [Обзор](../../README.ru.md) · **1. Рабочая среда и UI** · [2. AI Workflows и Сквад](02-ai-workflows-and-squad.md) · [3. Harness и MCP](03-harness-and-mcp.md) · [4. Контекст и Кэш](04-context-caching-and-telemetry.md) · [5. Zero-Trust Безопасность](05-security-and-sandboxes.md) · [6. Архитектура и Тесты](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Проблема → Решение:** Однопанельные чат-окна скрывают действия агентов, а жёсткая привязка к `Sidebar / Workspace / Inspector` мешает эволюции интерфейса. **MCP COOP** переходит на **4-слотовый каркас `WorkbenchShell`**, изолированную **`DesignSystem` (`90% SwiftUI / 10% AppKit`)**, **`7` независимых виджетов `Feature*`** и единый **`ModalRouter` (`WorkbenchModalHostModifier`)**.

---

## 🖥️ Модульный 4-слотовый `WorkbenchShell` и `TabbedCardContainer`

```mermaid
flowchart LR
    subgraph Leading["Слот 1 · leadingSidebar"]
        FP["FeatureProjects — 2-уровневое дерево, поиск ⌘F и промоушен 0o700 Scratch"]
    end

    subgraph Center["Слоты 2 и 3 · centerMain + centerBottom"]
        FO["FeatureOrchestration (TabbedCardContainer) — Agents · Pipeline · Harness · Context · Telemetry"]
        FC["FeatureChat — Event-Sourced таймлайн, атомарный Undo и изолированный PromptComposerStore"]
        FT["FeatureTerminal — Пулируемый SwiftTerm PTY ($SHELL -l, ⌘J) в centerBottom"]
    end

    subgraph Trailing["Слот 4 · trailingSidebar (TabbedCardContainer)"]
        FD["FeatureDiagnostics — Поток логов, карантинные артефакты и браузер субагента"]
        FSC["FeatureSourceControl — Изменения Git, worktrees и STTextView Diff Viewer"]
    end

    Leading --> Center --> Trailing
```

---

## ✨ Ключевые возможности и `7` виджетов `Feature*`

| Модуль / Слот | Что доступно пользователю | Архитектурная изоляция |
| :--- | :--- | :--- |
| **`FeatureProjects`** (`leadingSidebar`) | Сворачивание в `52pt` **Mini-Rail**, поиск `⌘F`, пиннинг/архивация чатов и перевод `Scratch`-сессии в `Project` в один клик. | Читает `ProjectsStore`; вызывает действия через `Domain`-порт `ProjectActionPort`. |
| **`FeatureOrchestration`** (`centerMain` / дека) | Переключение между `[MA] Orchestrator` и субагентами (`[SA-1..4]`), пиннинг плиток, цепочки моделей `[THK]/[DEC]/[EXC]` и вкладки `Harness`, `Context`, `Telemetry`. | Читает `OrchestrationStore`; ноль прямых импортов `EngineRuntime`. |
| **`FeatureChat`** (`centerMain` + `centerBottom`) | Навигация по точкам промптов, аккордеоны шагов, **`Undo to this point`**, ввод с палитрами `/` и `@` и локальная диктовка `SpeechAnalyzer`. | `PromptComposerStore` изолирован от `ChatSessionStore`: набор текста не перерисовывает ленту чата. |
| **`FeatureTerminal`** (`centerBottom`, `⌘J`) | Переключение нижней карточки между промптом и login-оболочкой (`$SHELL -l`) с автосинхронизацией worktree и 16-цветной ANSI-темизацией. | Инкапсулирует `SwiftTerm` строго внутри `FeatureTerminal`. |
| **`FeatureSourceControl`** (`trailingSidebar`) | Дерево изменений Git, модальный мультифайловый **`STTextView` Diff Viewer**, откат ханков/файлов, пуш коммитов и открытие в *Xcode, Cursor, VS Code, Windsurf, Zed, Antigravity*. | Инкапсулирует `STTextView` строго внутри `FeatureSourceControl`. |
| **`FeatureDiagnostics`** (`trailingSidebar`) | Живой поток логов (newest-first) с бейджами акторов, просмотр карантина (`0o600`) и интерактивный экран `[SA-4] Browser`. | Читает `DiagnosticsStore`; без прямых зависимостей от `WebKit` или `EngineSandbox`. |
| **`FeatureSettings`** (Модальное окно `ModalRouter`) | Настройки профиля, темы/языка, провайдеров LLM (ключи в Keychain) и MCP-коннекторов внутри единого `WorkbenchModalHostModifier`. | Читает `SettingsStore`; маршрутизируется через `PresentationState.ModalRouter`. |

---

## 🎨 `DesignSystem` (`90% SwiftUI / 10% AppKit`)

- **23-слотовая `ThemePalette` (`LightTheme` и `WarmGraphiteTheme`)**: Разрешает `.system`, светлую (**Light `#FAF9F6`**) и тёмную (**Warm Graphite `#191919`**) палитры через KVO `SystemAppearanceObserver` на `NSApp.effectiveAppearance` без циклов `.preferredColorScheme`.
- **Политика Zero-Hardcode**: Все отступы, радиусы, обводки, прозрачности, метрики, типографика и анимации вынесены в `DesignSystemScaleTokens` (`DSSpacing`, `DSRadius`, `DSStroke`, `DSOpacity`, `DSControlMetrics`, `DSTypography`, `DSAnimation`), а все `67` SF Symbols — в `AppSymbols` (`AppSymbols.swift` + `AppSymbols+Features.swift`).
- **Чистые `.plain`-примитивы и `10%` AppKit-капсулы**: Контролы (`DSButton`, `DSChip`, `DSTextField`, `DSDivider`, `TabbedCardContainer`) построены на `.plain`-стилях (ноль `.bordered`/`.borderedProminent`), дополняются точечными AppKit-капсулами (`NSTextView`, `SwiftTerm`, `STTextView`) и живой сменой языка (`EN` / `RU`) без перезапуска.

---

<p align="left">
  ← <a href="../../README.ru.md">Обзор</a> &nbsp;|&nbsp; <strong>Далее:</strong> <a href="02-ai-workflows-and-squad.md">02. AI Workflows, Когнитивный Граф и Сквад →</a>
</p>
