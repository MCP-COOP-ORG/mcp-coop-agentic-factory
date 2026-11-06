# Каталог иконок приложения (`MCP Coop: Agentic Factory`)

> Техническое задание на разработку кастомного иконочного пака (для генерации в **Stitch**).
> Источник в коде: [`agentic-factory/Core/Theme/Models/AppDesignTokens.swift`](../agentic-factory/Core/Theme/Models/AppDesignTokens.swift) (`enum AppSymbols`).
> Всего слотов: **90** (уникальных графических глифов: **74**).

---

## 1. Боковая панель и Навигация (`Sidebar & Navigation`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 1 | `sidebarLeading` | `sidebar.leading` | Боковая панель слева (кнопка показать/скрыть левый сайдбар). |
| 2 | `sidebarTrailing` | `sidebar.trailing` | Боковая панель справа (кнопка показать/скрыть правый сайдбар). |
| 3 | `moveSidebarToLeading` | `rectangle.lefthalf.inset.filled.arrow.left` | Переместить боковую панель на левый край окна. |
| 4 | `moveSidebarToTrailing` | `rectangle.righthalf.inset.filled.arrow.right` | Переместить боковую панель на правый край окна. |
| 5 | `newConversation` | `plus.bubble` | Новый диалог / создание нового чата с ИИ-агентом. |
| 6 | `plus` / `promptAddContext` | `plus` | Универсальное добавление (`+`: добавить элемент, прикрепить контекст, привязать модуль или харнес к пайплайну). |
| 7 | `search` / `processAnalyzing` | `magnifyingglass` | Поиск (строка поиска в сайдбаре и процесс анализа/поиска по кодовой базе). |
| 8 | `clearText` | `xmark.circle.fill` | Очистить поле ввода (сброс введённого текста в строке поиска). |
| 9 | `filter` | `line.3.horizontal.decrease` | Фильтрация и сортировка списка чатов и проектов в сайдбаре. |
| 10 | `newFolder` / `moveToProject` | `folder.badge.plus` | Добавить новую папку проекта / перенести черновую (`Scratch`) сессию в проект. |
| 11 | `folder` | `folder` | Папка проекта или директория файлов в дереве изменений. |
| 12 | `conversations` | `bubble.left.and.bubble.right` | Раздел «Диалоги» (список бесед и секция настроек диалогов). |
| 13 | `settings` | `gearshape` | Настройки приложения / раздел «Общие» (`General`). |
| 14 | `close` / `promptAttachmentRemove` | `xmark` | Закрыть модальное окно / удалить чип прикреплённого файла (`×`). |
| 15 | `moreActions` | `ellipsis` | Дополнительные действия (`...` контекстное меню строки). |
| 16 | `archive` | `archivebox` | Архив (отправить чат в архив / группа «Архивные»). |
| 17 | `unarchive` | `tray.and.arrow.up` | Разархивировать (вернуть чат из архива в активный список). |
| 18 | `delete` | `trash` | Удалить (чат, проект или модель из каталога). |
| 19 | `rename` | `pencil` | Переименовать (инлайн-переименование чата). |
| 20 | `copy` | `doc.on.doc` | Скопировать в буфер обмена (текст ответа, блок кода или путь к файлу). |
| 21 | `markUnread` | `bubble.left.and.exclamationmark.bubble.right` | Отметить чат как непрочитанный. |
| 22 | `markRead` | `checkmark.bubble` | Отметить чат как прочитанный. |
| 23 | `revealInFinder` | `folder.badge.gearshape` | Показать файл или папку проекта в Finder. |
| 24 | `checkmark` | `checkmark` | Галочка подтверждения / выбранный пункт меню / активная привязка харнеса к пайплайну. |

---

## 2. Центральная рабочая область (`Workspace Header & Columns`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 25 | `workspace` | `square.split.2x2` | Заголовок центральной рабочей области `Workspace` (модульная сетка панелей). |
| 26 | `agents` | `brain.head.profile` | Заголовок колонки `Agents` (оркестратор `[MA]` и субагенты `[SA]`). |
| 27 | `tabPipeline` | `point.3.connected.trianglepath.dotted` | Вкладка `Pipeline` (связанный граф выполнения агента). |
| 28 | `tabHarness` | `wrench.and.screwdriver` | Вкладка `Harness` (инструментарий и оснастка агента). |
| 29 | `tabContext` / `workspaceColumnContext` | `square.stack.3d.up` | Вкладка и колонка `Context` (многослойный стек контекста сессии). |
| 30 | `workspaceColumnHooks` / `tileTagHooks` | `link` | Колонка и тег `Hooks` (перехватчики и связующие триггеры жизненного цикла). |
| 31 | `workspaceColumnMCP` / `tileTagMCP` | `server.rack` | Колонка и тег `MCP` (подключённые серверы Model Context Protocol). |
| 32 | `workspaceColumnModels` | `cpu.fill` | Колонка `Models` (когнитивные модули LLM: `[THK]`, `[DEC]`, `[EXC]`). |
| 33 | `workspaceColumnRulesAndSkills` | `slider.horizontal.3` | Колонка `Rules / Skills` (инженерные правила и специализированные навыки). |

---

## 3. Информационные плитки и чипы-теги (`Info Tiles & Tag Chips`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 34 | `tilePinFilled` | `pin.fill` | Закреплённая булавка плитки (активный пин вверху колонки). |
| 35 | `tilePinOutline` | `pin` | Незакреплённая булавка плитки (контурный пин). |
| 36 | `tileInfo` | `info.circle` | Информация о плитке (`i` — всплывающий паспорт/тултип сущности). |
| 37 | `tileTagScopeLocal` | `folder.fill` | Локальная область видимости харнеса (`Local` — внутри папки проекта). |
| 38 | `tileTagScopeGlobal` | `globe` | Глобальная область видимости харнеса (`Global` — на уровне пользователя). |
| 39 | `tileTagSkills` | `bolt.fill` | Тег количества навыков (`Skills` — быстрые способности агента). |
| 40 | `tileTagScripts` / `processCommandActivity` | `terminal.fill` | Тег скриптовых файлов (`Scripts`) / активное выполнение консольной команды. |
| 41 | `tileTagEvents` | `bell.fill` | Тег событий (`Events` — подписки на триггеры). |
| 42 | `tileTagCommands` | `command` | Тег слеш-команд и системных директив (`Commands`, `⌘`). |
| 43 | `tileTagResources` | `shippingbox.fill` | Тег ресурсов MCP-сервера (`Resources`). |
| 44 | `tileTagTokens` | `number` | Тег лимита или расхода токенов (`Tokens`, `#`). |
| 45 | `tileTagRules` | `checklist` | Тег архитектурных правил и ограничений (`Rules`). |
| 46 | `tileTagSuites` | `checkmark.seal.fill` | Тег проверочных наборов / верификации (`Suites`). |
| 47 | `tileTagFiles` | `doc.text.fill` | Тег количества файлов (`Files`). |
| 48 | `tileTagModules` | `square.stack.3d.up.fill` | Тег модулей графа контекста (`Modules`). |
| 49 | `tileTagModels` | `cpu` | Тег моделей ИИ и раздел «Модели» в настройках (`Models`). |

---

## 4. Каталог моделей LLM и Темы оформления (`Models & Appearance`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 50 | `modelDefaultStarFilled` | `star.fill` | Модель по умолчанию (активная звезда `Default`). |
| 51 | `modelDefaultStarOutline` | `star` | Сделать модель дефолтной (неактивная контурная звезда). |
| 52 | `themeSystem` | `circle.lefthalf.filled` | Системная тема оформления (`System` — авто-переключение день/ночь). |
| 53 | `themeDark` | `moon.stars.fill` | Тёмная тема оформления (`Dark / Warm Graphite`). |
| 54 | `themeLight` | `sun.max.fill` | Светлая тема оформления (`Light`). |

---

## 5. Правая панель Инспектора (`Inspector: Logs, Changes, Artifacts`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 55 | `tabLogs` | `text.alignleft` | Вкладка `Logs` (поток системной телеметрии и логов агентов). |
| 56 | `tabChanges` / `gitBranch` / `processSubagentActivity` | `arrow.triangle.branch` | Вкладка `Changes` / Git-ветка / разветвление задачи на субагента. |
| 57 | `tabArtifacts` | `shippingbox` | Вкладка `Artifacts` (собранные артефакты, планы, отчёты и файлы сессии). |
| 58 | `sortResetAll` | `square.grid.2x2` | Сброс фильтра / показать все элементы (`All`). |
| 59 | `logSuccess` | `checkmark.circle.fill` | Статус лога `Success` (успешное завершение операции). |
| 60 | `logInfo` | `info.circle.fill` | Статус лога `Info` (информационное событие рантайма). |
| 61 | `logWarning` | `exclamationmark.triangle.fill` | Статус лога `Warning` (предупреждение безопасности или некритичный сбой). |
| 62 | `logError` | `xmark.octagon.fill` | Статус лога `Error` (ошибка выполнения или блокировка песочницы). |
| 63 | `changeAdded` | `a.square.fill` | Бейдж `A` (`Added` — новый созданный файл в Git diff). |
| 64 | `changeModified` | `m.square` | Бейдж `M` (`Modified` — изменённый файл в Git diff). |
| 65 | `changeDeleted` | `d.square.fill` | Бейдж `D` (`Deleted` — удалённый файл в Git diff). |
| 66 | `artifactPlan` | `map` | Артефакт типа «Архитектурный план» (`Plan`). |
| 67 | `artifactWalkthrough` | `text.badge.checkmark` | Артефакт типа «Отчёт о проверке / Walkthrough». |
| 68 | `artifactImage` | `photo.on.rectangle` | Артефакт или вложение типа «Изображение / Скриншот» (`Image`). |
| 69 | `artifactAttachment` | `paperclip` | Прикреплённый файл контекста (`Attached File`). |

---

## 6. Нижняя панель управления, Селектор Git / Worktree, Промпт и Терминал (`Bottom Control Bar, Prompt & Terminal`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 70 | `chevronRight` | `chevron.right` | Шеврон свёрнутой группы или переход глубже (`>`). |
| 71 | `chevronDown` | `chevron.down` | Шеврон раскрытой группы или выпадающего селектора (`⌄`). |
| 72 | `gitCommit` | `arrow.up.circle` | Неотправленный локальный Git-коммит (`Unpushed Commit`). |
| 73 | `gitPush` | `arrow.up.circle.fill` | Кнопка отправки коммитов в удалённый репозиторий (`Git Push`). |
| 74 | `worktreeSplit` | `arrow.triangle.split` | Изолированное рабочее дерево (`Work in a New Worktree` / APFS-снэпшот). |
| 75 | `scratchSandbox` | `lock.shield` | Изолированная временная песочница (`Scratch` без привязки к папке проекта). |
| 76 | `workspaceInputModePrompt` | `text.bubble` | Переключатель нижнего слота в режим «Ввод промпта» (`Prompt Mode`). |
| 77 | `workspaceInputModeTerminal` / `processRunningCommand` | `terminal` | Переключатель нижнего слота в режим «Встроенный терминал» (`Terminal Mode`, `⌘J`) / шаг запуска команды. |
| 78 | `promptVoiceInput` | `mic` | Кнопка запуска голосового ввода (диктовка промпта). |
| 79 | `promptVoiceRecording` | `stop.circle.fill` | Индикатор и кнопка остановки активной записи голоса. |
| 80 | `promptVoicePermissionDenied` | `mic.slash.fill` | Доступ к микрофону запрещён (переход в настройки конфиденциальности macOS). |
| 81 | `promptSend` | `arrow.up` | Кнопка отправки промпта агенту. |

---

## 7. Лента диалога и Карта процессов агента (`AgentOutput & Process Visual Map`)

| № | Идентификатор (`AppSymbols`) | Текущий SF Symbol | Что отражает иконка (смысл и функция в UI) |
| :--- | :--- | :--- | :--- |
| 82 | `chatUndo` | `arrow.uturn.backward` | Откат диалога и файловых изменений к выбранному чекпоинту (`Undo Turn`). |
| 83 | `chatConfirmReturn` | `return` | Подтверждение действия по клавише `Enter / Return` в модальном окне отката. |
| 84 | `processThinking` | `sparkles` | Фаза размышления модели (`Thinking` / генерация идей). |
| 85 | `processThinkingActivity` | `brain` | Активный нейронный процесс рассуждения (`[THK]`). |
| 86 | `processReadingFile` | `doc.text.magnifyingglass` | Инструмент чтения и инспекции файла (`read_file`). |
| 87 | `processWritingFile` | `doc.badge.plus` | Инструмент создания нового файла (`write_file`). |
| 88 | `processEditingFile` | `pencil.line` | Инструмент точечного редактирования файла (`edit_file`). |
| 89 | `processMutatingActivity` | `pencil.and.outline` | Индикатор активной модификации кода на диске. |
| 90 | `processExternalHook` | `bolt.horizontal.fill` | Выполнение внешнего скриптового хука (`External Hook`). |
| 91 | `processHookActivity` | `bolt.shield` | Проверка безопасности и верификация `SHA-256` хука. |
| 92 | `processSubagent` | `person.2.wave.2` | Делегирование задачи субагенту и межагентная коммуникация. |
| 93 | `processDefaultFallback` | `gearshape.2` | Универсальный фоновый технический процесс (спаренные шестерёнки). |
| 94 | `processDefaultFallbackActivity` | `bolt.horizontal.circle` | Активный импульс выполнения системной операции. |
| 95 | `codeBlockIcon` | `chevron.left.forwardslash.chevron.right` | Заголовок блока исходного кода (`</>` в Markdown-ответах). |
