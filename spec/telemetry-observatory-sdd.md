# SDD Спецификация: 3-зонная обсерватория телеметрии «Telemetry Observatory» (`FeatureOrchestration` + `PresentationState` + `DesignSystem` + `Domain` + `EngineRuntime` + `EngineSandbox` + `AppComposition`)

> **Документ:** Feature & Architecture Specification (SDD — As-Built SSOT)
> **Продукт:** `MCP COOP` (`AgenticFactoryKit`, macOS 26+, Swift 6.2+)
> **Базовая архитектура:** [mcp-coop-architecture-v2-master-sdd.md](mcp-coop-architecture-v2-master-sdd.md)
> **Референсы смежных фич:** [pipeline-mission-control-sdd.md](pipeline-mission-control-sdd.md), [context-graph-mission-map-sdd.md](context-graph-mission-map-sdd.md)
> **Контракты `.context/`:** [con-telemetry-observatory.md](../.context/entities/contracts/con-telemetry-observatory.md), [con-five-contour-kv-caching-and-telemetry.md](../.context/entities/contracts/con-five-contour-kv-caching-and-telemetry.md)
> **Workflow `.context/`:** [flow-telemetry-observatory-and-quota-pipeline.md](../.context/entities/workflows/flow-telemetry-observatory-and-quota-pipeline.md)
> **Стандарты наблюдаемости:** AAIF (Agentic AI Foundation) & OpenTelemetry GenAI Semantic Conventions (`gen_ai.*`, `mcp.*`)
> **Статус:** `✅ Implemented — As-Built SSOT (388/388 тестов в 100 сьютах, 485 Swift-файлов, 853 EN/RU ключа, 0 audit issues, 0 warnings, .context/ errors=0 | warnings=0)`
> **Дата:** `2026-11-21`

---

## 1. Резюме и цели (Executive Summary)

Вкладка **Телеметрия** (`FeatureOrchestration/Telemetry`, вкладка `.telemetry` в `OrchestrationDeckWidget`) полностью переработана из плоского набора текстовых карточек в **3-зонную оперативную обсерваторию текущей сессии («Telemetry Observatory»)** на базе нативного системного фреймворка Apple **`Swift Charts`** (`internal import Charts`, `0` сторонних пакетов), полностью помещающуюся на стандартном окне `1200×760` без вертикального скролла.

Реализованные продуктовые и архитектурные принципы:
1. **100% честные данные (Zero Fabricated Telemetry) и чистый мост к будущим настройкам моделей:** удалены любые захардкоженные таблицы тарифов и размеров контекстных окон. В `LLMModelDescriptor` добавлено опциональное обратно-совместимое поле `telemetryMetadata: LLMModelTelemetryMetadata?` (`contextWindowTokens`, `rateLimitRequestsPerMinute`, `rateLimitTokensPerMinute`, `pricingPerMillionTokens`, декодирование через `decodeIfPresent`). Пока тарифы/лимиты не заданы в Settings, UI сохраняет стабильную геометрию и честно показывает прочерк **`—`** (`theme.textMuted`), а внешнее кольцо моделей автоматически переключается в честную долю модели в сессии (`Session Share %`).
2. **Восстановление упущенных требований `con-old/` и метрики оптимизации Харнесса (AAIF + OTel GenAI):** восстановлена 3-уровневая детализация `[SUM] → [TURN] → [THK]/[DEC]/[EXC]`, инженерный паспорт шага, честное нулевое состояние до первого промпта и 5-контурная кэш-аналитика. Добавлены реальные метрики настройки харнесса (`System Prompt` токены + `%` от входа, `Harness Tools` `emitted / declared`, явные `Steps / Ops`, `Steps/Turn`, `TTFT` avg/P95, `tok/s`, `LLM vs Tools`, `Tool Success %`, `Failover / Err / Undo`).
3. **3-зонный Progressive Disclosure и откалиброванная палитра Light / Dark (`DSTelemetryPalette`):**
   - **Зона 1 (Верх — Сплит-график `Swift Charts`, `chartHeight = 138pt`):** сетка оси Y на всю ширину, столбики `T1..TN` шириной `14pt` с отступами `3pt` (шаг слота `20pt`) прижаты к левому краю, справа без лишней разделительной линии закреплён столбик **`Summary`** на собственной независимой оси Y; переключатель `Агенты / Модели` со стабильной строкой легенды (`18pt`) и 8-цветной категориальной палитрой `DSTelemetryPalette`. **Hover** по каждому цветному сегменту показывает компактную Liquid Glass `Capsule`-пилюлю прямо над курсором (`cursorY - height - 10pt`); **Click** открывает нативный `.popover` (`DSPopoverContainer(surface: .nativeGlass)`) строго сбоку от столбика и раскрывает трассировку `[THK]/[DEC]/[EXC]` внизу.
   - **Зона 2 (Середина — Лента колец моделей Apple Health, `cardHeight = 62pt`):** горизонтально скроллируемые однородные карточки моделей (`232×62pt`, без бейджей модулей) с `DSConcentricRingsView` (`44pt`: внешнее кольцо Blue/Amber/Coral Red — `Live HTTP Quota` → `contextWindowTokens` → `Session Share %`; внутреннее кольцо Violet — реальный `Cache Hit %`), Zero-Jump кнопкой `Pin` (`45°`, `DSIconButton`), горизонтальным Drag & Drop (`TelemetryModelOrderEngine`, `Pinned → Unpinned`) и полноценным клик-фильтром по модели (диммит сегменты других моделей на графике и пересчитывает все 3 нижние карточки строго по этой модели).
   - **Зона 3 (Низ — 3 равновысотные аналитические карточки + трассировка шагов):** `Tokens & Harness`, `Caching & Prefix Health` и `Execution & Reliability` строго одинаковой высоты и ширины (`ViewThatFits` + `.fixedSize(horizontal: false, vertical: true)`) + условный 4-й блок `TelemetryTurnStepsTraceView` при выбранном ходе.

---

## 2. Реализованная декомпозиция по слоям (`AgenticFactoryKit`)

```mermaid
flowchart TD
    subgraph AppComp["AppComposition (@MainActor + @concurrent)"]
        RESB["RuntimeEventStreamBinder\n(modelRateLimitStreamTask + Session Reset)"]
        LCAP["LiveChatAndComposerPorts\n(@concurrent Telemetry Reload + recordUndoRollback)"]
    end

    subgraph FOrch["FeatureOrchestration/Telemetry (@MainActor, 7 SRP files < 500L)"]
        TDW["TelemetryDashboardWidget\n(3-Zone Zero-Scroll Host + Honest Zero State)"]
        TSTC["TelemetryTurnsSplitChartView\n(internal import Charts: 14pt Flush-Left T1..TN + Summary + Hover/Click)"]
        THTV["TelemetryTurnHoverTooltipView\n(Capsule Hover Pill + Native Glass Click Passport)"]
        TMRR["TelemetryModelRingsRibbonView\n(232x62pt Health Ring Cards + Zero-Jump Pin + Horizontal Drag & Drop)"]
        TSAD["TelemetrySessionAnalyticsDeckView\n(3 Equal-Height Cards: Tokens & Harness, Caching, Execution)"]
        TSTV["TelemetryTurnStepsTraceView\n(Drill-Down [THK]/[DEC]/[EXC] Chain for Selected Turn)"]
        TCTM["TelemetryChartThemeMapper\n(DSTelemetryPalette Series Mapping & Ring Thresholds)"]
    end

    subgraph Shared["PresentationState & DesignSystem (@MainActor)"]
        OS["OrchestrationStore + OrchestrationStore+Telemetry\n(Grouping, Turn/Model Filter, Pin/Order, Live Quotas, Undo Count)"]
        DS["DesignSystem\n(DSConcentricRingsView, DSTelemetryPalette, AppStrings+Telemetry, Symbols, A11y)"]
    end

    subgraph Core["Domain & Engine (nonisolated, 0% SwiftUI)"]
        DOM["Domain\n(LLMModelDescriptor.telemetryMetadata, LLMModelTelemetryMetadata,\nLLMProviderRateLimitSnapshot, TelemetryModelOrderEngine,\nTelemetryObservatoryModels + ProjectionEngine)"]
        ENG["EngineRuntime & EngineSandbox\n(HTTP Rate-Limit Header Extractor, AgentEventBus.subscribeModelRateLimits,\nStep Tool/Failover Metrics, JSONLTelemetryStore)"]
    end

    RESB --> OS
    LCAP --> OS
    LCAP --> ENG

    TDW --> TSTC & TMRR & TSAD & TSTV
    TSTC --> THTV & TCTM
    TDW & TSTC & THTV & TMRR & TSAD & TSTV --> OS
    TDW & TSTC & THTV & TMRR & TSAD & TSTV --> DS
    OS --> DOM
    ENG --> DOM
```

---

## 3. Архитектурный дизайн по модулям (As-Built)

### 3.1. `Domain` (`nonisolated`, Pure `Foundation`)
- `Domain/Entities/LLMProviderModels.swift`: добавлено опциональное обратно-совместимое поле `telemetryMetadata: LLMModelTelemetryMetadata? = nil` (`decodeIfPresent`).
- `Domain/ValueObjects/LLMModelTelemetryMetadata.swift`: `LLMModelTelemetryMetadata` (`contextWindowTokens`, `rateLimitRequestsPerMinute`, `rateLimitTokensPerMinute`, `pricingPerMillionTokens`), `LLMModelTokenPricing` (`estimateCostUSD`, `estimateCacheSavingsUSD` строго по `cacheReadInputTokens`), `LLMModelCapabilitiesTokens` — `0` захардкоженных тарифов/контекстов.
- `Domain/ValueObjects/LLMProviderRateLimitSnapshot.swift`: `LLMQuotaMeasurementSource` (`.providerHTTPHeaders`, `.localThrottleWindow`, `.configuredContextWindow`, `.sessionShareFallback`) и `LLMProviderRateLimitSnapshot`.
- `Domain/ValueObjects/AgentTelemetryRecords.swift`: обратно-совместимые опциональные поля `toolExecutionDurationMilliseconds` (`tool_duration_ms`), `toolFailuresCount` (`tool_failures_count`), `wasFailoverAttempt` (`was_failover`) через `decodeIfPresent`.
- `Domain/ValueObjects/TelemetryModelOrderEngine.swift`: детерминированный движок `Pinned → Unpinned` (`orderedKeys`, `togglePin`, внутригрупповой `move`).
- `Domain/ValueObjects/TelemetryObservatoryModels.swift` + `TelemetryObservatoryAnalyticsModels.swift`: неизменяемые `Sendable` проекции всех 3 зон и `TelemetryObservatoryTokens`.
- `Domain/ValueObjects/TelemetryObservatoryProjectionEngine.swift` + `TelemetryObservatoryProjectionEngine+Analytics.swift`: чистый проектор, объединяющий `[MA]` + `[SA-*]` в `T1..TN`, применяющий `telemetryMetadata`, `TelemetryModelOrderEngine`, фильтрацию по `selectedTurnID` и `selectedModelKey`, честный `nil` для `Tools` в legacy `JSONL` и честное нулевое состояние.

### 3.2. `EngineSandbox` и `EngineRuntime` (`nonisolated`, `0%` SwiftUI)
- `EngineSandbox/Persistence/AgentEventBus.swift`: эфемерный поток `subscribeModelRateLimits()` / `publishModelRateLimit(_:)` (`0` записей в `JSONL`, автоочистка подписчиков).
- `EngineRuntime/LLM/LLMHTTPErrorMapper.swift` + `URLSessionLLMStreamingClient.swift`: `LLMRateLimitHeaderTokens` + `extractRateLimitSnapshot(from:modelKey:now:)` для OpenAI/OpenRouter/DeepSeek/Anthropic заголовков и `retry-after` при `429` с колбэком `onRateLimitSnapshot`.
- `EngineRuntime/LLM/LLMModelFailoverChainRunner.swift`, `CognitiveNodeChainExecutor.swift`, `AgentKernel+TurnExecution.swift`, `SubagentOrchestrationService.swift`: прокидка `toolExecutionDurationMilliseconds`, `toolFailuresCount` и `wasFailoverAttempt` в `AgentTelemetryStepRecord`.

### 3.3. `PresentationState` и `AppComposition` (`@MainActor` + `@concurrent`)
- `PresentationState/OrchestrationStore+Telemetry.swift` (+ поля в `OrchestrationStore.swift`): состояние `telemetryGroupingMode`, `selectedTelemetryTurnID`, `selectedTelemetryModelKey`, `pinnedTelemetryModelKeys`, `orderedTelemetryModelKeys`, `modelRateLimitsByKey`, `sessionUndoRollbacksCount` и проекция `telemetryObservatory`.
- `AppComposition/RuntimeEventStreamBinder.swift` + `RuntimeServiceGraph.swift` + `LiveChatAndComposerPorts.swift`: подписка `modelRateLimitStreamTask` (с отменой в `stop()`), сброс выборов при смене чата и `recordUndoRollback()` при `Undo`.

### 3.4. `DesignSystem` (`@MainActor`, `0%` бизнес-логики)
- `DesignSystem/Primitives/DSConcentricRingsView.swift`: переиспользуемые концентрические кольца прогресса Apple Health (зарегистрированы в `DesignSystemGalleryView.swift`).
- `DesignSystem/Tokens/DSTelemetryPalette.swift`: откалиброванная палитра для Light и WarmGraphite (`theme.telemetryPalette`) — 8 категориальных цветов серий, Blue/Amber/Coral Red внешнее кольцо + Violet внутреннее кольцо, спокойные цвета 5 контуров.
- `DesignSystem/Localization/AppStrings+Telemetry.swift` + `Localizable.xcstrings` (`855` ключей, 100% EN/RU), `AppAccessibilityIDs+Orchestration.swift`, `AppSymbols+Features.swift`.

### 3.5. `FeatureOrchestration/Telemetry` (`@MainActor`, `7` SRP-файлов `< 500` строк)
1. `TelemetryDashboardWidget.swift` — 3-зонный компактный хост на `theme.surfaceContent` без заглушки `DSEmptyState`.
2. `TelemetryTurnsSplitChartView.swift` (`internal import Charts`) — `14pt` столбики от левого края (`20pt` слот), независимый `Summary` справа, стабильная легенда (`18pt`), cursor-tracked `Capsule` hover, side `.popover` click, димминг сегментов по `selectedModelKey`.
3. `TelemetryTurnHoverTooltipView.swift` — компактная `Capsule` пилюля для сегментного ховера + `DSPopoverContainer(surface: .nativeGlass)` паспорт хода для клика.
4. `TelemetryModelRingsRibbonView.swift` — однородные карточки моделей `232×62pt` с `DSConcentricRingsView`, Zero-Jump кнопкой `Pin` (`45°`) и горизонтальным `.draggable` / `.dropDestination`.
5. `TelemetrySessionAnalyticsDeckView.swift` — 3 равновысотные карточки (`Tokens & Harness`, `Caching & Prefix Health`, `Execution & Reliability`).
6. `TelemetryTurnStepsTraceView.swift` — условная цепочка шагов `[THK]/[DEC]/[EXC]` при выбранном ходе.
7. `TelemetryChartThemeMapper.swift` — детерминированный маппер `DSTelemetryPalette` и форматирование `—`.

---

## 4. Сводная матрица Acceptance Criteria (`AC-1` .. `AC-9`)

| ID | Критерий приёмки | Статус | Верификация |
| :--- | :--- | :---: | :--- |
| **`AC-1`** | 3-зонный компактный zero-scroll лэйаут (`1200×760`) и честное нулевое состояние без заглушки `DSEmptyState` | ✅ | `TelemetryDashboardWidget`, `TelemetryObservatoryProjectionTests` |
| **`AC-2`** | Сплит-график `Swift Charts`: `14pt` столбики `T1..TN` от левого края + независимый `Summary` справа, `Агенты / Модели` и `DSTelemetryPalette` | ✅ | `TelemetryTurnsSplitChartView`, `TelemetryChartThemeMapperTests` |
| **`AC-3`** | Per-segment `Capsule` ховер над курсором + боковой `.popover` паспорт хода по клику + трассировка `[THK]/[DEC]/[EXC]` | ✅ | `TelemetryTurnsSplitChartView`, `TelemetryTurnHoverTooltipView`, `TelemetryTurnStepsTraceView` |
| **`AC-4`** | Средняя зона: однородные `232×62pt` кольца Apple Health (`Live Quota → Context → Session Share` + `Cache Hit %`), `Pin` + горизонтальный Drag & Drop + полный фильтр по модели | ✅ | `TelemetryModelRingsRibbonView`, `TelemetryModelOrderEngine`, `OrchestrationStoreTelemetryTests` |
| **`AC-5`** | Нижняя зона: 3 равновысотные карточки (`Tokens & Harness`, `Caching & Prefix Health`, `Execution & Reliability`) с `System Prompt`, `Tools`, `Steps/Ops`, 5 контурами и честными `—` | ✅ | `TelemetrySessionAnalyticsDeckView`, `TelemetryObservatoryProjectionTests` |
| **`AC-6`** | Мост `LLMModelDescriptor.telemetryMetadata` без хардкода, эфемерный `AgentEventBus` rate-limit поток и обратная совместимость `JSONL` (`decodeIfPresent`) | ✅ | `LLMRateLimitHeaderExtractorTests`, `AgentEventBusRateLimitTests` |
| **`AC-7`** | Live-реактивность, смена диалога и синхронный `Undo` через `@concurrent` загрузку без блокировки `@MainActor` | ✅ | `RuntimeEventStreamBinder`, `LiveChatAndComposerPorts`, `OrchestrationStoreTelemetryTests` |
| **`AC-8`** | Строгие границы DAG, `internal import Charts`, `Zero-Hardcode`, `< 500` строк на файл, 4-строчные русские шапки, 100% EN/RU (`855` ключей) | ✅ | `make audit` (`0 issues`), `TelemetryDesignSystemTests` |
| **`AC-9`** | Полный `make verify` (`audit` + 10 тест-таргетов + `xcodebuild`) и `.context/` (`01 → 02 → 03 --strict`, `errors=0 \| warnings=0`) | ✅ | `make verify`, `03-context-check.py --strict` |
