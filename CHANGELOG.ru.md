# История изменений

Все заметные пользовательские изменения в **MCP COOP** фиксируются в этом файле.

Формат соответствует [Keep a Changelog 1.1.0](https://keepachangelog.com/ru/1.1.0/), а релизы следуют [Semantic Versioning](https://semver.org/lang/ru/) (`MAJOR.MINOR.PATCH[-beta.N]`) с монотонно растущими номерами сборок `CFBundleVersion`.

---

## [Unreleased]

---

## [0.9.1-beta] - 2026-12-14

### Улучшения
- Фоновые автообновления на базе Sparkle 2 с криптографической проверкой EdDSA, тихой загрузкой в фоне, индикатором в тулбаре с обновлением в один клик (**Перезапустить и обновить**), пунктом меню `MCP COOP → Проверить обновления…` и выбором канала (Бета / Стабильный) в настройках.
- Встроенная форма обратной связи (акцентная кнопка **Отзыв** в тулбаре и пункт `Справка → Отправить отзыв…`) с выбором категории, прикреплением скриншота из файла или буфера обмена и опциональной диагностикой.
- Верхнее меню macOS сокращено с 10 до 7 пунктов по стандартам Apple HIG (`MCP COOP`, `Файл`, `Правка`, `Вид`, `Агент`, `Окно`, `Справка`), чтобы пункты меню никогда не прятались за вырезом MacBook при сохранении всех 40 настраиваемых горячих клавиш.

### Исправления
- Хранилище секретов переведено на современный **Data Protection Keychain** Apple (`keychain-access-groups` + профиль обеспечения), что полностью убрало системные запросы пароля связки ключей при запуске.
- Добавлены метаданные `LSApplicationCategoryType` (`Developer Tools`) и ключевые слова Spotlight (`MDItemKeywords`), чтобы `MCP COOP.app` мгновенно находился в Spotlight и категории «Инструменты разработчика».

---

## [0.9.0-beta] - 2026-12-13

### Улучшения
- Первая публичная бета-версия нативной среды **MCP COOP (Agentic Factory)** для macOS 26.0+ на Swift 6.4.
- Мультиагентный пульт оркестрации Thinking⇄Decision→Execution с управлением через Граф контекста и встроенным браузером Live Browser.
- Каталог LLM со своими API-ключами + поддержка локальных SLM, коннекторы OAuth 2.1 + Stdio MCP и песочницы Zero-Trust Seatbelt + Linux Micro-VM.
- Полная английская и русская локализация, нативные темы (`Classic`, `Parchment`, `Warm Graphite`, `Blueprint`) и 40 настраиваемых горячих клавиш.

[Unreleased]: https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/compare/v0.9.1-beta...HEAD
[0.9.1-beta]: https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/releases/tag/v0.9.1-beta
[0.9.0-beta]: https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/releases/tag/v0.9.0-beta
