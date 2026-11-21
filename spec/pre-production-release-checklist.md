# MCP COOP — Pre-Production Checklist & Improvements Roadmap

> **Baseline:** `e229702` (`Swift 6.4`, `macOS 26.0+`, `.strictMemorySafety()` `SE-0458`, `17` source + `10` test таргетов, `401` тест, `6/6` `make verify`, оценка `9.8 / 10`).
> **Цель документа:** собрать в одном месте все задачи, необходимые для безопасного выхода в публичный прод (`v1.0`) и дальнейшего развития (`v1.1+`).

---

## P0 — Блокеры публичного релиза (`v1.0`)

Без закрытия этих пунктов приложение нельзя безопасно распространять на сторонние Mac или придётся ломать данные пользователей после релиза.

- [ ] **1. Зафиксировать финальный `PRODUCT_BUNDLE_IDENTIFIER`**
  - *Сейчас:* `org.mcp-coop-1.mcp-coop` (выглядит как временный суффикс `-1`).
  - *Почему критично:* к Bundle ID привязаны Keychain-секреты, `UserDefaults`, TCC-разрешения macOS и `Application Support`. Менять его после `v1.0` крайне болезненно.
  - *Готово, когда:* выставлен финальный ID (например, `org.mcpcoop.app`), проверены Keychain-миграция / чистый старт и `Info.plist`.

- [ ] **2. Добавить `App/Resources/MCPCOOP.entitlements` и аудит Hardened Runtime**
  - *Сейчас:* `ENABLE_HARDENED_RUNTIME = YES` включён, но файла `.entitlements` нет.
  - *Что сделать:* создать явный `.entitlements` с минимально необходимыми правами (под клиентские процессы, PTY-терминал, сетевые вызовы, при необходимости `disable-library-validation` / `allow-jit` только если реально требуются).
  - *Готово, когда:* Release-билд запускается с Hardened Runtime на чистом Mac без падений и лишних системных алертов.

- [ ] **3. Релизная подпись (`Developer ID`), Notarization, Stapling и `.dmg`**
  - *Сейчас:* `CODE_SIGN_IDENTITY = "Apple Development"`, `scripts/install-release.sh` ставит `.app` только локально — Gatekeeper на чужом Mac заблокирует запуск.
  - *Что сделать:* расширить релизный скрипт (`scripts/release-notarize.sh` или флаг в `install-release.sh`):
    1. Подпись сертификатом `Developer ID Application` с `--options runtime --timestamp`.
    2. Упаковка в `.dmg` (с фоном / симлинком на `/Applications`) или `.zip`.
    3. Отправка в Apple: `xcrun notarytool submit ... --wait`.
    4. Прикрепление тикета: `xcrun stapler staple`.
    5. Проверка: `spctl --assess --type execute --verbose=4 "MCP COOP.app"`.

- [x] **4. Зафиксировать минимальный `MACOSX_DEPLOYMENT_TARGET`**
  - *Проверено компилятором:* `macOS 15.0` не поддерживается (`SpeechAnalyzer` / `DictationTranscriber` + `macOS 26` Liquid Glass); на **`macOS 26.0` (Tahoe)** все `17` source + `10` test таргетов и `App/` собираются с `0` ошибок и `0` предупреждений. Минималка снижена с `27.0` до **`26.0`** в `Package.swift` и `project.pbxproj`.

---

## P1 — Важно до `v1.0` (стабильность, поддержка и CI)

- [ ] **5. Автообновление приложения (`Sparkle 2`)**
  - *Зачем:* AI-провайдеры, модели и MCP-протокол (`modelcontextprotocol/swift-sdk` `0.12.1`) меняются быстро; ручное перекачивание `.dmg` убивает retention.
  - *Что сделать:* подключить `Sparkle` (изолированно в `AppComposition`/`PlatformServices`), настроить EdDSA-подпись релизов, `SUFeedURL` (`appcast.xml`) и пункт меню `Check for Updates…` (EN/RU).

- [ ] **6. Диагностика и крэш-репортинг (`Export Diagnostics` + Crash Reports)**
  - *Зачем:* когда у пользователя упадёт агент, MCP-сервер или локальный инструмент, без логов воспроизвести баг невозможно.
  - *Что сделать:*
    - Кнопка **Export Diagnostics** в настройках/меню: собирает `.zip` с версией приложения, версией macOS, последними `OSLog`/телеметрией **с обязательным редактированием секретов/API-ключей и путей пользователя**.
    - Опционально: opt-in сбор крэшей (`MetricKit` или Sentry).

- [ ] **7. Базовый CI/CD (`.github/workflows/`)**
  - *Сейчас:* `make verify` работает только локально.
  - *Что сделать:*
    - `ci.yml` на PR/push в `main`: `make audit` + `03-context-check.py --strict` + `SwiftFormat --lint` + `SwiftLint --strict` + `swift test`.
    - `release.yml` по git-тегу `v*`: сборка, нотаризация, публикация `.dmg` и обновление `appcast.xml`.

- [ ] **8. Smoke `XCUITest` в `UITests/` (закрывает последние `-0.2` до `10 / 10`)**
  - *Сейчас:* `UITests/` пуст (`0` файлов), `FeaturesTests` покрывают в основном монтирование без падения.
  - *Что сделать:* написать `5–7` быстрых сквозных `XCUITest`:
    1. Холодный старт и появление главного окна.
    2. Создание/открытие воркспейса и переключение веток.
    3. Отправка промпта и рендер ответа в чате.
    4. Открытие/переключение встроенного терминала.
    5. Открытие настроек, смена темы и языка EN/RU.

- [ ] **9. Автоматизация версионирования (`MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`)**
  - *Сейчас:* зафиксировано `1.0` (`build 1`).
  - *Что сделать:* добавить шаг/скрипт инкремента build number и генерации `CHANGELOG.md` перед каждым тегом.

---

## P2 — Улучшения и Roadmap `v1.1+`

- [ ] **10. Подключить `MicroVM` в UI (`FeatureSettings`) + entitlement виртуализации**
  - Движок в `EngineSandbox/MicroVM/**` уже реализован и покрыт тестами, временно удержан в `.periphery.yml`.
  - План реализации описан в [spec/microvm-settings-integration-sdd.md](microvm-settings-integration-sdd.md). После интеграции убрать `EngineSandbox/MicroVM/**` из `.periphery.yml -> retain_files`.

- [ ] **11. Углубить `FeaturesTests`**
  - Добавить поведенческие тесты для `FeatureChat`, `FeatureSourceControl`, `FeatureOrchestration` и `FeatureSettings` (проверка состояний, команд, биндингов портов, а не только рендера).

- [x] **12. Зафиксировать версии зависимостей (`Package.resolved` в Git)**
  - `Package.resolved` убран из `.gitignore` и отслеживается в Git (зафиксированы `modelcontextprotocol/swift-sdk 0.12.1`, `SwiftTerm 1.99.3`, `STTextView 2.4.1` и все транзитивные пакеты). При обновлениях `swift-sdk` до `1.0` сверяться с их changelog.

- [ ] **13. Профилирование на тяжёлых репозиториях (`Instruments`)**
  - Прогнать `Time Profiler`, `Allocations` и `SwiftUI View Body` на большом репо (`10k+` файлов, длинный чат `200+` сообщений, активный дифф): проверить память, отсутствие утечек PTY/акторов и стабильные `120 fps` при наборе текста.

- [ ] **14. Полировка First-Run Onboarding**
  - Проверить сценарий первого запуска с нуля (пустой Keychain, без настроенных LLM-ключей, без выбранного проекта): понятный мастер подключения первого провайдера, проверка доступности `git` и аккуратная обработка отказов TCC-разрешений macOS.

---

## Рекомендуемый порядок выполнения

1. **Bundle ID + `.entitlements` + решение по `MACOSX_DEPLOYMENT_TARGET`** (P0.1, P0.2, P0.4)
2. **Developer ID + Notarization + `.dmg`** (P0.3) -> первый тестовый билд на чистом Mac
3. **Sparkle автообновление + Export Diagnostics** (P1.5, P1.6)
4. **GitHub Actions CI + 5–7 smoke `XCUITest`** (P1.7, P1.8) -> **релиз `v1.0`**
5. **`MicroVM` UI + профилирование + глубокие `FeaturesTests`** (P2.10–P2.14) -> **`v1.1`**
