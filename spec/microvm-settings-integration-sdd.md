# Спецификация подключения `MicroVM` в настройки `MCP COOP` (`How-To SDD`)

> **Статус:** Черновик задачи для отдельной итерации (выполняется отдельным агентом после закрытия `10/10` качества)
> **Цель:** Вывести уже готовый и протестированный бэкенд `EngineSandbox/MicroVM` (`MicroVMImageStore`, `MicroVMStandbyPool`, `MicroVMSandboxBackend`) в экран `FeatureSettings`, подключить его в живой `RuntimeServiceGraph` и убрать исключение `EngineSandbox/MicroVM/**` из `.periphery.yml`.
> **Архитектурные границы:** `FeatureSettings` и `PresentationState` **не импортируют** `EngineSandbox` / `Virtualization`; вся связь идёт через `Sendable` порты в `Domain` и собирается в `AppComposition`.

---

## 1. Что уже готово в кодовой базе (не переписывать с нуля)

- **Ядро `EngineSandbox/MicroVM/`:**
  - `MicroVMImageStore` — потоковая загрузка `vmlinuz`/`rootfs`, проверка SHA-256, права `0o700`/`0o600`, регидрация манифеста и удаление образа;
  - `MicroVMStandbyPool` — пул тёплой ВМ (`<= 1` инстанс, очистка `upperDir`, idle-reclaim);
  - `MicroVMSandboxBackend` — выполнение команд с пробросом стерильного `ENV` и локального egress-прокси;
  - модульные тесты `MicroVMPoolAndBackendTests` уже покрывают эти компоненты.
- **Локализация и референс:** в архиве `../agentic-factory-archive/agentic-factory/Localizable.xcstrings` сохранены исходные EN/RU ключи `settings.sandbox.routingPolicy.preferMicroVM.*` и `settings.sandbox.microVM.*` (статусы `notInstalled`, `downloadingFormat`, `readyFormat`, `error`, кнопки скачивания и удаления).

---

## 2. Пошаговый план реализации (по слоям DAG снизу вверх)

### Шаг 1. `Domain` — Контракты состояния и порта настроек
1. Проверить наличие `SandboxRoutingPolicy` (режимы `seatbeltOnly` / `preferMicroVM`) и добавить компактный `Sendable` `MicroVMImageStatusSnapshot` (`notInstalled`, `downloading(progress: Double)`, `ready(version: String, totalBytes: Int64)`, `failed(message: String)`).
2. Расширить `SettingsActionPort` (или `SandboxSettingsActionPort`) минимальными замыканиями:
   - `loadMicroVMStatus: @Sendable () async -> MicroVMImageStatusSnapshot`
   - `downloadMicroVMImage: @Sendable (@Sendable (Double) -> Void) async throws -> MicroVMImageStatusSnapshot`
   - `removeMicroVMImage: @Sendable () async throws -> MicroVMImageStatusSnapshot`
   - `updateSandboxRoutingPolicy: @Sendable (SandboxRoutingPolicy) async -> Void`

### Шаг 2. `DesignSystem` — Токены, строки (`EN/RU`) и Accessibility ID
1. Перенести/добавить ключи `settings.sandbox.microVM.*` и `settings.sandbox.routingPolicy.*` в `Localizable.xcstrings` (`en` + `ru` паритет обязателен) и типизированные геттеры в `AppStrings`.
2. Добавить нужные SF Symbols (если отсутствуют) в `AppSymbols+Features.swift` и уникальные идентификаторы кнопок/статуса в `AppAccessibilityIDs.Settings` (проверяются `AppAccessibilityIDsIntegrityTests`).

### Шаг 3. `PresentationState` — Реактивное состояние в `SettingsStore`
1. Добавить в `@Observable SettingsStore` поля `sandboxRoutingPolicy`, `microVMStatus` и флаг `isMicroVMOperationInFlight`.
2. Добавить методы `refreshMicroVMStatus()`, `downloadMicroVMImage()`, `removeMicroVMImage()` и `setSandboxRoutingPolicy(_:)`, делегирующие работу в порт без импорта движка.
3. Обновлять прогресс скачивания на `@MainActor` без блокировки UI и с корректным сбросом ошибки при повторе.

### Шаг 4. `FeatureSettings` — Секция песочницы в UI
1. Внутри секции безопасности/песочницы `FeatureSettings` добавить компактную карточку на примитивах `DesignSystem` (`DSSurfaceCard`, `DSButton`, `DSBadge`, `DSSegmentedControl`):
   - переключатель политики (`Seatbelt` / `Prefer MicroVM`);
   - строку статуса Linux-образа (`Не установлен` / `Загрузка N%` / `Готов (размер)` / `Ошибка`);
   - кнопку `Скачать образ` (или `Удалить образ`, если уже установлен) с блокировкой на время операции.
2. Не превышать лимиты `SwiftLint` (`function_body_length <= 55`, `<= 500` строк на файл; выносить карточку в отдельный файл `FeatureSettings/Sandbox/SettingsMicroVMCardView.swift`).

### Шаг 5. `AppComposition` & `App/` — Живая склейка и Entitlements
1. В `RuntimeServiceGraph` (внутри `@concurrent` хелперов, без блокировки `@MainActor`) инстанцировать `MicroVMImageStore`, `MicroVMStandbyPool` и `MicroVMSandboxBackend`, передав их в маршрутизатор выполнения команд (`RunCommandToolExecutor` / `SandboxCommandRouter`) с учётом `preferencesStore.sandboxRoutingPolicy` и готовности образа (fail-closed / fallback на Seatbelt по политике).
2. Связать замыкания порта в `LiveProjectsAndSettingsPorts.swift` с `MicroVMImageStore` (подписка на прогресс и отмена при `shutdown()`).
3. Проверить файл прав `App/` (`*.entitlements`): для запуска `Virtualization.framework` на macOS обязателен ключ `com.apple.security.virtualization = true` (и корректная ad-hoc / Developer подпись в `install-release.sh`).

### Шаг 6. Чистка `.periphery.yml`, тесты и верификация
1. Удалить строку `- "Packages/AgenticFactoryKit/Sources/EngineSandbox/MicroVM/**"` из `.periphery.yml` — теперь весь модуль достижим из `@main` живого приложения.
2. Добавить unit-тесты в `PresentationStateTests` (состояния загрузки/ошибки/удаления в `SettingsStore`) и `AppCompositionTests` (проброс политики роутинга).
3. Прогнать скоростную воронку из `spec/swift64-six-contour-quality-gate-sdd.md`:
   - `swift build --package-path Packages/AgenticFactoryKit --build-tests -Xswiftc -continue-building-after-errors`
   - `swift test --package-path Packages/AgenticFactoryKit --parallel`
   - `make format && make audit && swiftlint --strict --quiet`
   - `python3 scripts/01-context-scan.py && python3 scripts/02-context-sync.py && python3 scripts/03-context-check.py --strict`
   - финальный `make verify` (`6/6 PASS`, `0` ворнингов, `0` `periphery:ignore`).
