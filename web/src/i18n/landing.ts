import type { Locale } from "../config/site";

export interface HeroAdvantageItem {
  lead: string;
  detail: string;
}

export interface WalkthroughCallout {
  panel: string;
  detail: string;
}

export interface WorkbenchHighlight {
  lead: string;
  text: string;
}

export interface WorkbenchModeSpec {
  id: "chat" | "pipeline" | "harness" | "context" | "telemetry";
  tabLabel: string;
  kicker: string;
  headline: string;
  description: string;
  highlights: WorkbenchHighlight[];
  docsSlug: string;
  docsCta: string;
}

export interface FaqItem {
  question: string;
  answer: string;
}

export interface LandingCopy {
  seo: {
    title: string;
    description: string;
  };
  nav: {
    skipToContent: string;
    walkthrough: string;
    features: string;
    workflow: string;
    docs: string;
    community: string;
    themeToggleAria: string;
    menuOpenLabel: string;
  };
  hero: {
    eyebrow: string;
    headlineLine1: string;
    headlineLine2: string;
    subtitle: string;
    advantages: HeroAdvantageItem[];
    primaryCtaGithub: string;
    primaryCtaDmg: string;
    dmgChip: string;
    dmgFootnote: string;
    secondaryCtaDocs: string;
  };
  walkthrough: {
    eyebrow: string;
    title: string;
    subtitle: string;
    watchOnYoutube: string;
    playButtonLabel: string;
    callouts: WalkthroughCallout[];
  };
  workbench: {
    eyebrow: string;
    title: string;
    subtitle: string;
    tablistAria: string;
    modes: WorkbenchModeSpec[];
  };
}

export const LANDING_COPY: Record<Locale, LandingCopy> = {
  en: {
    seo: {
      title: "MCP COOP · Agentic Factory — Native macOS Agentic Engineering Factory",
      description:
        "Native Swift 6.4 agentic factory for macOS. Own API Keys LLM & Local SLM, full live telemetry and context graph visibility, direct pipeline control, OAuth 2.1 MCP, and OS sandboxes.",
    },
    nav: {
      skipToContent: "Skip to main content",
      walkthrough: "Walkthrough",
      features: "Capabilities",
      workflow: "How it works",
      docs: "Docs",
      community: "Community",
      themeToggleAria: "Switch between Parchment light and Blueprint dark themes",
      menuOpenLabel: "Toggle navigation menu",
    },
    hero: {
      eyebrow: "Native macOS · Own API Keys LLM & Local SLM · Multi-Agent & MCP",
      headlineLine1: "The agentic factory for engineers.",
      headlineLine2: "Full visibility. Direct agent control.",
      subtitle:
        "Coordinate multi-agent software workflows in one transparent desktop environment. See what every agent reads, plans, and executes while steering each pipeline stage directly.",
      advantages: [
        {
          lead: "Live factory visibility",
          detail:
            "Follow every reasoning step, architecture lookup, execution log, and token cost in real time.",
        },
        {
          lead: "Direct pipeline control",
          detail:
            "Queue tasks mid-run, separate planning from build logs, and freeze sensitive modules before edits start.",
        },
        {
          lead: "Own API Keys LLM & Local SLM",
          detail:
            "Combine cloud LLMs stored in macOS Keychain with fast local SLMs across dedicated agent roles.",
        },
        {
          lead: "OS-level sandboxes & MCP",
          detail:
            "Run OAuth 2.1 MCP tools and untrusted scripts inside macOS Seatbelt, Linux Micro-VMs, and APFS clones.",
        },
      ],
      primaryCtaGithub: "View on GitHub",
      primaryCtaDmg: "Download",
      dmgChip: "Apple Silicon",
      dmgFootnote: "Beta release · Signed & notarized by Apple · macOS 26.0+",
      secondaryCtaDocs: "Read the Docs",
    },
    walkthrough: {
      eyebrow: "INTERFACE PREVIEW",
      title: "Four native panels over a calm drafting board.",
      subtitle:
        "Drag the divider to compare light Parchment and dark Blueprint themes across the real macOS window.",
      watchOnYoutube: "Watch on YouTube",
      playButtonLabel: "Play MCP COOP walkthrough video",
      callouts: [
        {
          panel: "Projects & Chats",
          detail: "Pinned repositories, instant search, and scratch sessions ready to promote into projects.",
        },
        {
          panel: "Five Workspaces",
          detail: "Dedicated folder tabs for Chat, Pipeline, Harness, Context Graph, and Telemetry.",
        },
        {
          panel: "Prompt & Terminal",
          detail: "Always-unlocked prompt queue paired with a live login terminal synced to your branch.",
        },
        {
          panel: "Changes & Artifacts",
          detail: "Attributed Git diffs, external editor handoff, and quarantined build artifacts.",
        },
      ],
    },
    workbench: {
      eyebrow: "CAPABILITIES · FIVE WORKSPACES",
      title: "Every layer of agentic work, clear on demand.",
      subtitle:
        "Switch the bottom workspace tabs to inspect how task queuing, model orchestration, MCP tools, module locks, and live telemetry operate.",
      tablistAria: "MCP COOP workspace tabs",
      modes: [
        {
          id: "chat",
          tabLabel: "Chat",
          kicker: "NON-BLOCKING CONVERSATION & QUEUE",
          headline: "Keep writing and queuing tasks while code streams.",
          description:
            "Your prompt editor never locks during a run. Align on an implementation plan in read-only mode, attach exact code symbols, and line up follow-up instructions anytime.",
          highlights: [
            {
              lead: "Read-only planning gate",
              text: "keeps files untouched until you approve the proposed plan.",
            },
            {
              lead: "Live task queue",
              text: "lets you reorder, edit, or promote queued prompts mid-run.",
            },
            {
              lead: "Safe turn undo",
              text: "rewinds agent edits while leaving your manual IDE changes intact.",
            },
          ],
          docsSlug: "01-workspace/conveyor-chat",
          docsCta: "Conveyor Chat guide →",
        },
        {
          id: "pipeline",
          tabLabel: "Pipeline",
          kicker: "MULTI-MODEL ORCHESTRATION",
          headline: "Pair your sharpest planner with your fastest coder.",
          description:
            "Use single-loop mode for quick edits, or switch to isolated graph branches so verbose compiler logs stay inside execution while architectural context remains clean.",
          highlights: [
            {
              lead: "Independent model slots",
              text: "let you assign distinct providers to planning, gating, and coding.",
            },
            {
              lead: "Automatic rate-limit failover",
              text: "rotates smoothly to fallback models when a quota limit hits.",
            },
            {
              lead: "Loop protection gate",
              text: "catches repeated tool failures early and triggers a clean replan.",
            },
          ],
          docsSlug: "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
          docsCta: "Orchestration guide →",
        },
        {
          id: "harness",
          tabLabel: "Harness",
          kicker: "VISUAL RULES, SKILLS & MCP",
          headline: "Manage every rule, skill, hook, and MCP server visually.",
          description:
            "See active project rules, reusable skills, lifecycle hooks, and MCP connectors in one structured deck with transparent per-role token weights.",
          highlights: [
            {
              lead: "Role-scoped toolsets",
              text: "give each specialist only the connectors it actually needs.",
            },
            {
              lead: "OAuth 2.1 & sandboxed MCP",
              text: "keeps credentials in Keychain and loads large tool schemas on demand.",
            },
            {
              lead: "Human-approved lessons",
              text: "turn recurring review fixes into shared rules only when you confirm.",
            },
          ],
          docsSlug: "03-harness-and-mcp/harness-control-deck",
          docsCta: "Harness & MCP guide →",
        },
        {
          id: "context",
          tabLabel: "Context",
          kicker: "ARCHITECTURE MAP & MODULE LOCKS",
          headline: "Freeze modules visually before an agent edits a line.",
          description:
            "Explore systems, modules, and contracts on a live dependency map. Mark sensitive areas read-only or frozen before starting a task.",
          highlights: [
            {
              lead: "Visual blast-radius locks",
              text: "enforce write, read-only, and frozen module boundaries across all agents.",
            },
            {
              lead: "Targeted symbol retrieval",
              text: "fetches exact Swift AST ranges instead of dumping whole files.",
            },
            {
              lead: "Live lookup radar",
              text: "highlights which modules agents are inspecting in real time.",
            },
          ],
          docsSlug: "04-context-and-telemetry/context-graph-mission-map",
          docsCta: "Context Graph guide →",
        },
        {
          id: "telemetry",
          tabLabel: "Telemetry",
          kicker: "CACHE SAVINGS, QUOTAS & EVALS",
          headline: "See cache hits, remaining quotas, and turn cost live.",
          description:
            "Track server KV-cache savings, response latency, per-agent token splits, and live provider rate-limit gauges backed by local telemetry logs.",
          highlights: [
            {
              lead: "Prefix cache pinning",
              text: "keeps system prompts and tool schemas hot across multi-turn sessions.",
            },
            {
              lead: "Live provider quota rings",
              text: "surface remaining request and token budgets directly from headers.",
            },
            {
              lead: "Local regression evals",
              text: "test new models against saved cases before switching your daily setup.",
            },
          ],
          docsSlug: "04-context-and-telemetry/caching-quotas-and-telemetry",
          docsCta: "Telemetry & Caching guide →",
        },
      ],
    },
  },

  ru: {
    seo: {
      title: "MCP COOP · Agentic Factory — Агентная фабрика разработки для macOS",
      description:
        "Нативная агентная фабрика на Swift 6.4 для macOS. Свои API-ключи LLM и локальные SLM, полная прозрачность телеметрии и графа контекста, контроль пайплайна, MCP и песочницы ОС.",
    },
    nav: {
      skipToContent: "Перейти к основному содержимому",
      walkthrough: "Обзор",
      features: "Возможности",
      workflow: "Как работает",
      docs: "Документация",
      community: "Сообщество",
      themeToggleAria: "Переключить светлую тему Parchment или тёмную Blueprint",
      menuOpenLabel: "Открыть меню навигации",
    },
    hero: {
      eyebrow: "Нативно на macOS · Свои API-ключи LLM и локальные SLM · Мультиагенты и MCP",
      headlineLine1: "Агентная фабрика для инженеров.",
      headlineLine2: "Полная прозрачность. Прямой контроль агентов.",
      subtitle:
        "Координируйте работу кодирующих агентов в единой прозрачной среде разработки. Видьте всё, что каждый агент читает, планирует и выполняет, управляя каждым этапом пайплайна напрямую.",
      advantages: [
        {
          lead: "Живая прозрачность фабрики",
          detail:
            "Отслеживайте ход рассуждений, обращения к графу архитектуры, логи команд и расход токенов в реальном времени.",
        },
        {
          lead: "Прямое управление пайплайном",
          detail:
            "Ставьте задачи в очередь на лету, отделяйте планирование от логов сборки и замораживайте критичные модули до правок.",
        },
        {
          lead: "Свои API-ключи LLM и локальные SLM",
          detail:
            "Комбинируйте облачные LLM из связки macOS Keychain и быстрые локальные SLM на отдельных ролях агентов.",
        },
        {
          lead: "Песочницы уровня ОС и MCP",
          detail:
            "Подключайте OAuth 2.1 MCP-серверы и изолируйте запуск кода в macOS Seatbelt, Linux Micro-VM и клонах APFS.",
        },
      ],
      primaryCtaGithub: "Открыть на GitHub",
      primaryCtaDmg: "Скачать",
      dmgChip: "Apple Silicon",
      dmgFootnote: "Бета-версия · Подписано и нотаризовано Apple · macOS 26.0+",
      secondaryCtaDocs: "Документация",
    },
    walkthrough: {
      eyebrow: "ИНТЕРФЕЙС ПРИЛОЖЕНИЯ",
      title: "Четыре нативные панели над чертёжным столом.",
      subtitle:
        "Потяните разделитель, чтобы вживую сравнить светлую тему Parchment и тёмную Blueprint на реальном окне приложения.",
      watchOnYoutube: "Открыть на YouTube",
      playButtonLabel: "Воспроизвести видеообзор MCP COOP",
      callouts: [
        {
          panel: "Проекты и диалоги",
          detail: "Закреплённые репозитории, быстрый поиск и черновые сессии с переводом в проект в один клик.",
        },
        {
          panel: "Пять рабочих режимов",
          detail: "Папочные вкладки для Чата, Пайплайна, Оснастки, Графа контекста и Телеметрии.",
        },
        {
          panel: "Промпт и терминал",
          detail: "Неблокируемая очередь задач в паре с живым шеллом, синхронизированным с текущей веткой.",
        },
        {
          panel: "Изменения и артефакты",
          detail: "Размеченные Git-диффы, быстрый переход во внешнюю IDE и инспектор артефактов.",
        },
      ],
    },
    workbench: {
      eyebrow: "ВОЗМОЖНОСТИ · ПЯТЬ РАБОЧИХ РЕЖИМОВ",
      title: "Каждый слой агентной работы понятен и открыт.",
      subtitle:
        "Переключайте нижние папочные вкладки, чтобы увидеть, как работают очередь диалога, оркестрация моделей, оснастка MCP, замки модулей и живая телеметрия.",
      tablistAria: "Вкладки режимов MCP COOP",
      modes: [
        {
          id: "chat",
          tabLabel: "Чат",
          kicker: "НЕБЛОКИРУЮЩИЙ ДИАЛОГ И ОЧЕРЕДЬ",
          headline: "Пишите следующие задачи, пока агент стримит код.",
          description:
            "Поле ввода остаётся активным во время выполнения. Согласуйте план в режиме чтения, прикрепляйте точные символы кода и добавляйте следующие шаги в очередь в любой момент.",
          highlights: [
            {
              lead: "Безопасное согласование плана",
              text: "держит файлы неизменными, пока вы не подтвердите старт правок.",
            },
            {
              lead: "Живая очередь задач",
              text: "позволяет редактировать, менять порядок или запускать шаги на лету.",
            },
            {
              lead: "Аккуратный откат шагов",
              text: "отменяет правки агента, не затрагивая ваши ручные изменения в IDE.",
            },
          ],
          docsSlug: "01-workspace/conveyor-chat",
          docsCta: "Подробнее про диалог →",
        },
        {
          id: "pipeline",
          tabLabel: "Пайплайн",
          kicker: "ОРКЕСТРАЦИЯ МОДЕЛЕЙ",
          headline: "Сильный архитектор в паре с быстрым кодером.",
          description:
            "Используйте быстрый цикл для мелких задач или изолированные ветки графа, чтобы шумные логи компилятора не засоряли контекст планировщика.",
          highlights: [
            {
              lead: "Раздельные слоты моделей",
              text: "позволяют сочетать разных провайдеров для планирования и написания кода.",
            },
            {
              lead: "Автопереключение при лимитах",
              text: "бесшовно переводит ход на резервную модель при исчерпании квоты.",
            },
            {
              lead: "Защита от зацикливания",
              text: "перехватывает повторяющиеся сбои инструментов и запускает перепланирование.",
            },
          ],
          docsSlug: "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
          docsCta: "Подробнее про оркестрацию →",
        },
        {
          id: "harness",
          tabLabel: "Оснастка",
          kicker: "ВИЗУАЛЬНЫЕ ПРАВИЛА, НАВЫКИ И MCP",
          headline: "Все правила, навыки, хуки и MCP-серверы на одном экране.",
          description:
            "Управляйте правилами проекта, переиспользуемыми навыками, хуками и MCP-коннекторами без ручной охоты по скрытым конфигам.",
          highlights: [
            {
              lead: "Точечные профили ролей",
              text: "выдают каждому специалисту только нужные ему инструменты.",
            },
            {
              lead: "OAuth 2.1 и ленивые схемы MCP",
              text: "хранят токены в Keychain и подгружают большие наборы тулов по запросу.",
            },
            {
              lead: "Уроки с подтверждением",
              text: "сохраняют полезные правила команды только после вашего одобрения.",
            },
          ],
          docsSlug: "03-harness-and-mcp/harness-control-deck",
          docsCta: "Подробнее про оснастку →",
        },
        {
          id: "context",
          tabLabel: "Контекст",
          kicker: "КАРТА АРХИТЕКТУРЫ И ЗАМКИ МОДУЛЕЙ",
          headline: "Замораживайте модули визуально до первой правки кода.",
          description:
            "Исследуйте системы, модули и контракты на живой карте зависимостей. Отмечайте критичные узлы только для чтения или замораживайте их перед запуском задачи.",
          highlights: [
            {
              lead: "Визуальные границы правок",
              text: "жёстко контролируют режимы записи, чтения и заморозки для всех агентов.",
            },
            {
              lead: "Точечная выборка символов",
              text: "загружает нужные срезы AST вместо чтения файлов целиком.",
            },
            {
              lead: "Радар активности",
              text: "в реальном времени подсвечивает модули, к которым обращается агент.",
            },
          ],
          docsSlug: "04-context-and-telemetry/context-graph-mission-map",
          docsCta: "Подробнее про граф контекста →",
        },
        {
          id: "telemetry",
          tabLabel: "Телеметрия",
          kicker: "ЭКОНОМИЯ КЭША, ЛИМИТЫ И EVALS",
          headline: "Видно попадания в кэш, остаток квот и стоимость шага.",
          description:
            "Следите за реальной экономией серверного KV-кэша, задержкой ответа, расходом по ролям и лимитами провайдера с локальной выгрузкой логов.",
          highlights: [
            {
              lead: "Удержание горячего KV-кэша",
              text: "сохраняет системный префикс и схемы инструментов между ходами.",
            },
            {
              lead: "Живые индикаторы квот",
              text: "показывают остаток запросов и токенов напрямую из заголовков API.",
            },
            {
              lead: "Локальные проверки моделей",
              text: "позволяют сравнить кандидатов на сохранённых кейсах до смены профиля.",
            },
          ],
          docsSlug: "04-context-and-telemetry/caching-quotas-and-telemetry",
          docsCta: "Подробнее про телеметрию →",
        },
      ],
    },
  },
};
