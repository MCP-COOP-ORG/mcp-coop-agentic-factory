import type { Locale } from "../config/site";

export interface FeatureCard {
  id: string;
  eyebrow: string;
  title: string;
  description: string;
  metric: string;
  accent: "primary" | "blue" | "violet" | "teal" | "success";
  docsSlug: string;
  layout?: "wide" | "full";
  visual?: "cognitive" | "context" | "workbench";
}

export interface PipelineStep {
  id: string;
  stepNumber: string;
  title: string;
  shortLabel: string;
  summary: string;
  details: string[];
  moduleTag: string;
  artifactTitle: string;
  artifactLines: string[];
}

export interface DocSectionLink {
  number: string;
  title: string;
  description: string;
  slug: string;
}

export interface ShowcaseTab {
  id: string;
  label: string;
  status: string;
  command: string;
  lines: { prefix: string; text: string; tone?: "muted" | "accent" | "success" | "info" }[];
}

export interface LandingCopy {
  seo: {
    title: string;
    description: string;
    keywords: string;
  };
  nav: {
    walkthrough: string;
    features: string;
    workflow: string;
    docs: string;
    community: string;
    themeToggleLabel: string;
    menuOpenLabel: string;
  };
  hero: {
    badge: string;
    headlineLine1: string;
    headlineLine2: string;
    subtitle: string;
    primaryCtaGithub: string;
    primaryCtaDmg: string;
    secondaryCtaDocs: string;
    tertiaryCtaVideo: string;
    metaSpecs: string[];
  };
  videoSection: {
    eyebrow: string;
    title: string;
    subtitle: string;
    videoComingSoonBadge: string;
    watchOnYoutube: string;
    playButtonLabel: string;
    showcaseTabs: ShowcaseTab[];
  };
  bento: {
    eyebrow: string;
    title: string;
    subtitle: string;
    readDocsLabel: string;
    cards: FeatureCard[];
  };
  pipeline: {
    eyebrow: string;
    title: string;
    subtitle: string;
    stageLabel: string;
    steps: PipelineStep[];
  };
  docsMap: {
    eyebrow: string;
    title: string;
    subtitle: string;
    openAllDocs: string;
    sections: DocSectionLink[];
    developerSection: DocSectionLink;
  };
  community: {
    eyebrow: string;
    title: string;
    subtitle: string;
    discussionsTitle: string;
    discussionsBody: string;
    discussionsCta: string;
    issuesTitle: string;
    issuesBody: string;
    issuesCta: string;
  };
  footer: {
    tagline: string;
    docsHeading: string;
    communityHeading: string;
    docsLinks: { label: string; path: string }[];
    discussionsLabel: string;
    issuesLabel: string;
    licenseNote: string;
  };
}

export const LANDING_COPY: Record<Locale, LandingCopy> = {
  en: {
    seo: {
      title: "MCP COOP · Agentic Factory — Native macOS 26 Agentic IDE",
      description:
        "Native macOS 26.0+ agentic development environment built in Swift 6.4. Multi-agent orchestration, MCP connectors, live Context Graph, and Zero-Trust Seatbelt + Micro-VM sandboxes.",
      keywords:
        "MCP COOP, Agentic Factory, macOS AI IDE, Swift 6.4, Model Context Protocol, AI coding agents, Zero-Trust sandbox, MicroVM, Seatbelt, Context Graph",
    },
    nav: {
      walkthrough: "Walkthrough",
      features: "Capabilities",
      workflow: "How it works",
      docs: "Docs",
      community: "Community",
      themeToggleLabel: "Toggle Light or Warm Graphite theme",
      menuOpenLabel: "Toggle navigation menu",
    },
    hero: {
      badge: "macOS 26.0+ · Swift 6.4 · Native",
      headlineLine1: "The native macOS workbench",
      headlineLine2: "for autonomous coding agents.",
      subtitle:
        "Move beyond opaque chat windows. MCP COOP gives engineers an observable, cache-optimal, Zero-Trust desktop studio with multi-agent pipelines, live Context Graph, and hardware-isolated sandboxes.",
      primaryCtaGithub: "Explore on GitHub",
      primaryCtaDmg: "Download for macOS (.dmg)",
      secondaryCtaDocs: "Documentation",
      tertiaryCtaVideo: "Watch Walkthrough",
      metaSpecs: [
        "0% Electron · Native 120 FPS",
        "Seatbelt + Linux Micro-VM",
        "OAuth 2.1 MCP Connectors",
        "Light & Warm Graphite",
      ],
    },
    videoSection: {
      eyebrow: "Product Walkthrough",
      title: "See the workbench in motion",
      subtitle:
        "From project onboarding and multi-agent delegation to safe APFS Shadow Dry-Run verification – everything stays visible in one native macOS window.",
      videoComingSoonBadge: "YouTube walkthrough coming soon",
      watchOnYoutube: "Watch on YouTube",
      playButtonLabel: "Play MCP COOP walkthrough video",
      showcaseTabs: [
        {
          id: "conveyor",
          label: "Conveyor Chat",
          status: "Graph Mode · 2 Specialists Active",
          command: "/plan Refactor OAuth token refresh with strict cancellation",
          lines: [
            { prefix: "Thinking", text: "Analyzed 3 context nodes via Context Graph (KV-cache 94% hit)", tone: "info" },
            { prefix: "Decision", text: "Delegated #H-1 to Architect, #H-2 to Swift Tester (Depth 1/3)", tone: "accent" },
            { prefix: "Execution", text: "Patched TokenVault.swift (+28 / -9) · Swift Testing 14/14 passed", tone: "success" },
            { prefix: "Queue", text: "FIFO queue ready — type next instruction without blocking", tone: "muted" },
          ],
        },
        {
          id: "sandbox",
          label: "Shadow Dry-Run",
          status: "Tier-1 Seatbelt · APFS CoW Clone",
          command: "swift test --filter SecuritySandboxTests",
          lines: [
            { prefix: "Snapshot", text: "Instant zero-copy APFS shadow clone created in 4 ms", tone: "info" },
            { prefix: "Egress", text: "Zero-Secret proxy active — Keychain credentials never enter prompt", tone: "accent" },
            { prefix: "Dry-Run", text: "0 unexpected writes outside workspace · 18/18 tests green", tone: "success" },
            { prefix: "Commit", text: "Ready to promote verified diff to working tree", tone: "muted" },
          ],
        },
        {
          id: "context",
          label: "Context & Telemetry",
          status: "Live Radar · 12-Contour Graph",
          command: "@EngineRuntime @con-zero-trust-sandbox",
          lines: [
            { prefix: "Graph", text: "Resolved 2 contracts + 4 symbol slices (1,840 tokens vs 42k raw grep)", tone: "info" },
            { prefix: "Cache", text: "Prompt prefix locked · 91.4% server KV-cache reuse ($0.014/run)", tone: "success" },
            { prefix: "Probe", text: "Model Readiness Probe passed: planning, tool-calling, structured JSON", tone: "accent" },
            { prefix: "Quotas", text: "RPM 12/60 · TPM 18k/200k · Zero rate-limit stalls", tone: "muted" },
          ],
        },
      ],
    },
    bento: {
      eyebrow: "Core Primitives",
      title: "Crafted as a native macOS tool, not a web wrapper",
      subtitle:
        "Every layer – from the 4-slot Tahoe interface to the sandboxed MCP runtime – is engineered for speed, clarity, and verifiable delivery.",
      readDocsLabel: "Read guide →",
      cards: [
        {
          id: "cognitive-engine",
          eyebrow: "Agent Kernel",
          title: "Dual Cognitive Engine: Loop & Graph",
          description:
            "Separate Thinking, Decision, and Execution slots with deterministic handoff contracts, loop protection, and automatic fallback chains.",
          metric: "Thinking ⇄ Decision → Execution",
          accent: "primary",
          docsSlug: "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
          layout: "wide",
          visual: "cognitive",
        },
        {
          id: "zero-trust",
          eyebrow: "Zero-Trust Security",
          title: "Seatbelt, Micro-VM & Zero-Secret Egress",
          description:
            "Isolate commands in macOS Seatbelt or Linux Micro-VMs, preview changes via APFS Shadow Dry-Run, and keep keys strictly inside Keychain.",
          metric: "Tier-1 Seatbelt · Tier-2 Micro-VM",
          accent: "success",
          docsSlug: "05-security-and-sandboxes/zero-trust-and-seatbelt",
        },
        {
          id: "harness-mcp",
          eyebrow: "Extensibility",
          title: "5-Ribbon Harness & OAuth 2.1 MCP",
          description:
            "Manage Rules, AAIF Skills, lifecycle Hooks, and Stdio/HTTP MCP servers with SHA-256 rug-pull pinning and Progressive Disclosure.",
          metric: "Stdio + Streamable HTTP · PKCE",
          accent: "violet",
          docsSlug: "03-harness-and-mcp/mcp-connectors",
        },
        {
          id: "context-graph",
          eyebrow: "Context & Observability",
          title: "Context Graph, KV-Cache & Model Evals",
          description:
            "Navigate architecture via a live Context Graph instead of blind grep loops. Track token budgets, cache hit rates, and run Model Readiness Probes.",
          metric: "Live Radar · Headless Evals",
          accent: "teal",
          docsSlug: "04-context-and-telemetry/context-graph-mission-map",
          layout: "wide",
          visual: "context",
        },
        {
          id: "native-ui",
          eyebrow: "macOS 26 Tahoe",
          title: "4-Slot Workbench, Conveyor Chat & Diff Viewer",
          description:
            "Non-blocking FIFO prompt queue, built-in PTY terminal, syntax-highlighted multi-file Diff Viewer, and Light & Warm Graphite themes rendered natively.",
          metric: "0% Electron · Native SwiftUI + AppKit",
          accent: "blue",
          docsSlug: "01-workspace/workbench-and-themes",
          layout: "full",
          visual: "workbench",
        },
      ],
    },
    pipeline: {
      eyebrow: "Anatomy of an Agent Run",
      title: "From intent to verified diff – without black boxes",
      subtitle:
        "Select any stage to inspect how MCP COOP coordinates context, reasoning, isolation, and verification.",
      stageLabel: "Stage",
      steps: [
        {
          id: "context",
          stepNumber: "01",
          shortLabel: "Context & Graph",
          title: "Progressive Context Retrieval",
          summary:
            "Instead of flooding prompts with blind grep dumps, MCP COOP queries the living Context Graph and AST index to pull exact symbols and contracts.",
          details: [
            "3-stage progressive retrieval preserves prompt KV-cache stability",
            "Attach files, Swift symbols, Git diffs, or architecture nodes via @-mentions",
            "Live token and quota rings prevent runaway context blowups",
          ],
          moduleTag: "EngineContext",
          artifactTitle: "context-retrieval.log",
          artifactLines: [
            "→ @mod-engine-runtime  (340 tokens · cached)",
            "→ @con-zero-trust      (290 tokens · cached)",
            "✓ 94.2% KV-cache hit · 0 blind grep loops",
          ],
        },
        {
          id: "think-decide",
          stepNumber: "02",
          shortLabel: "Thinking ⇄ Decision",
          title: "Structured Reasoning & Arbitration",
          summary:
            "Separate deep reasoning models from fast routing decisions. Use /grill-me and /plan to lock architecture before mutating files.",
          details: [
            "Switch seamlessly between Loop mode and multi-slot Graph mode",
            "Coordinator delegates isolated tasks to specialist subagents with #H-N contracts",
            "Foreman loop guard detects stalls and enforces delegation depth limits",
          ],
          moduleTag: "EngineRuntime",
          artifactTitle: "handoff-contract-#H-1.json",
          artifactLines: [
            '{ "role": "Implementer", "depth": 1, "scope": "TokenVault" }',
            '{ "guard": "Foreman", "maxTurns": 8, "fallback": "ready" }',
            "✓ Plan approved via 1-click Proceed gate",
          ],
        },
        {
          id: "sandbox",
          stepNumber: "03",
          shortLabel: "Isolated Execution",
          title: "Zero-Trust Sandbox & Live Browser",
          summary:
            "Commands execute inside Seatbelt or Linux Micro-VM boundaries, while web tasks run in an ephemeral Split-Horizon WebKit browser.",
          details: [
            "APFS Shadow Dry-Run previews destructive commands before touching your working tree",
            "Zero-Secret Egress injects credentials at the boundary – never inside prompts",
            "Human Handoff lets you take over authenticated browser sessions cleanly",
          ],
          moduleTag: "EngineSandbox",
          artifactTitle: "sandbox-exec.audit",
          artifactLines: [
            "sandbox: Tier-1 Seatbelt + APFS Shadow Clone",
            "egress:  Zero-Secret proxy (0 leaked tokens)",
            "✓ Working tree untouched until explicit apply",
          ],
        },
        {
          id: "verify",
          stepNumber: "04",
          shortLabel: "Diff & Verification",
          title: "Observable Review & Evals",
          summary:
            "Review every change in the multi-file Diff Viewer, filter execution logs, and promote edge cases straight into your Golden Eval Dataset.",
          details: [
            "Built-in PTY terminal and flat Git Changes panel with Commit/Push",
            "1-click log flagging turns real regressions into repeatable eval tests",
            "Model Readiness Probes verify tool-calling reliability before trusting a model",
          ],
          moduleTag: "Workbench & Evals",
          artifactTitle: "verification-summary.diff",
          artifactLines: [
            "M  TokenVault.swift          +28  -9",
            "A  TokenVaultTests.swift     +64  -0",
            "✓ 14/14 Swift Testing suites green · Ready to ship",
          ],
        },
      ],
    },
    docsMap: {
      eyebrow: "Documentation",
      title: "Clear guides for every layer of the studio",
      subtitle:
        "Browse by topic in English or Russian – complete with instant full-text search and architecture diagrams.",
      openAllDocs: "Browse full documentation →",
      sections: [
        {
          number: "01",
          title: "Workspace & macOS UI",
          description: "4-slot WorkbenchShell, Conveyor Chat, slash commands, PTY terminal, and Diff Viewer.",
          slug: "01-workspace/workbench-and-themes",
        },
        {
          number: "02",
          title: "Agents & Orchestration",
          description: "Loop vs Graph cognitive engine, Pipeline Mission Control, 11-role tree, and Live Browser.",
          slug: "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
        },
        {
          number: "03",
          title: "Harness & MCP Ecosystem",
          description: "5-Ribbon Harness Control Deck, Rules, AAIF Skills, Hooks, and OAuth 2.1 MCP connectors.",
          slug: "03-harness-and-mcp/harness-control-deck",
        },
        {
          number: "04",
          title: "Context, Telemetry & Evals",
          description: "Context Graph Mission Map, KV-cache optimization, quota rings, and Model Readiness Evals.",
          slug: "04-context-and-telemetry/context-graph-mission-map",
        },
        {
          number: "05",
          title: "Security & Sandboxes",
          description: "Zero-Trust Seatbelt profiles, Tier-2 Linux Micro-VM, APFS Shadow Dry-Run, and audit trails.",
          slug: "05-security-and-sandboxes/zero-trust-and-seatbelt",
        },
        {
          number: "06",
          title: "Settings & Reference",
          description: "Unified settings, Keychain model setup, keyboard shortcuts, and troubleshooting FAQ.",
          slug: "06-settings-and-reference/unified-settings",
        },
      ],
      developerSection: {
        number: "07",
        title: "For Contributors & Architecture",
        description:
          "Explore the 5-layer Swift 6.4 package architecture, strict memory safety rules, quality gates, and building from source.",
        slug: "07-developers/architecture-and-building",
      },
    },
    community: {
      eyebrow: "Open Source & Feedback",
      title: "Built in the open with engineers",
      subtitle:
        "Share workflows, request MCP presets, or report edge cases directly on GitHub.",
      discussionsTitle: "GitHub Discussions",
      discussionsBody: "Propose features, share Harness rules & skills, and discuss multi-agent workflows.",
      discussionsCta: "Join Discussions →",
      issuesTitle: "Issue Tracker",
      issuesBody: "Found a bug or sandbox edge case? Open a structured issue directly in the repository.",
      issuesCta: "Report an Issue →",
    },
    footer: {
      tagline: "Native macOS 26.0+ agentic development environment & harness orchestrator.",
      docsHeading: "Documentation",
      communityHeading: "Community",
      docsLinks: [
        { label: "Quick Start", path: "/docs/" },
        { label: "Workspace & UI", path: "/docs/01-workspace/workbench-and-themes/" },
        { label: "MCP Connectors", path: "/docs/03-harness-and-mcp/mcp-connectors/" },
        { label: "Security & Sandboxes", path: "/docs/05-security-and-sandboxes/zero-trust-and-seatbelt/" },
      ],
      discussionsLabel: "Discussions",
      issuesLabel: "Issues",
      licenseNote: "Open Source · Built in Swift 6.4",
    },
  },

  ru: {
    seo: {
      title: "MCP COOP · Agentic Factory — Нативная агентная IDE для macOS 26",
      description:
        "Нативная среда агентной разработки для macOS 26.0+ на Swift 6.4. Мультиагентные пайплайны, MCP-коннекторы, живой Context Graph и Zero-Trust песочницы Seatbelt + Micro-VM.",
      keywords:
        "MCP COOP, Agentic Factory, macOS AI IDE, Swift 6.4, Model Context Protocol, ИИ-агенты для кода, Zero-Trust песочница, MicroVM, Seatbelt, Context Graph",
    },
    nav: {
      walkthrough: "Обзор",
      features: "Возможности",
      workflow: "Как работает",
      docs: "Документация",
      community: "Сообщество",
      themeToggleLabel: "Переключить светлую или графитовую тему",
      menuOpenLabel: "Открыть меню навигации",
    },
    hero: {
      badge: "macOS 26.0+ · Swift 6.4 · Нативное приложение",
      headlineLine1: "Нативная среда macOS",
      headlineLine2: "для автономных ИИ-агентов.",
      subtitle:
        "Выйдите за рамки обычного чата. MCP COOP даёт инженерам наблюдаемую, кэш-оптимальную Zero-Trust студию с мультиагентными пайплайнами, живым Context Graph и аппаратной изоляцией.",
      primaryCtaGithub: "Открыть на GitHub",
      primaryCtaDmg: "Скачать для macOS (.dmg)",
      secondaryCtaDocs: "Документация",
      tertiaryCtaVideo: "Смотреть обзор",
      metaSpecs: [
        "0% Electron · Нативные 120 FPS",
        "Seatbelt + Linux Micro-VM",
        "OAuth 2.1 MCP-коннекторы",
        "Темы Light и Warm Graphite",
      ],
    },
    videoSection: {
      eyebrow: "Обзор продукта",
      title: "Посмотрите рабочую среду в действии",
      subtitle:
        "От подключения проекта и делегирования задач агентам до безопасной проверки в APFS Shadow Dry-Run — всё прозрачно в одном нативном окне macOS.",
      videoComingSoonBadge: "Видеообзор на YouTube скоро выйдет",
      watchOnYoutube: "Открыть на YouTube",
      playButtonLabel: "Воспроизвести видеообзор MCP COOP",
      showcaseTabs: [
        {
          id: "conveyor",
          label: "Conveyor Chat",
          status: "Режим Graph · 2 агента активны",
          command: "/plan Рефакторинг обновления OAuth-токена со строгой отменой",
          lines: [
            { prefix: "Thinking", text: "Прочитано 3 узла Context Graph (попадание в KV-кэш 94%)", tone: "info" },
            { prefix: "Decision", text: "Делегировано #H-1 Архитектору, #H-2 Тестировщику (Глубина 1/3)", tone: "accent" },
            { prefix: "Execution", text: "Обновлён TokenVault.swift (+28 / -9) · Swift Testing 14/14 пройдено", tone: "success" },
            { prefix: "Очередь", text: "FIFO-очередь свободна — можно писать следующую задачу без ожидания", tone: "muted" },
          ],
        },
        {
          id: "sandbox",
          label: "Shadow Dry-Run",
          status: "Tier-1 Seatbelt · APFS CoW Клон",
          command: "swift test --filter SecuritySandboxTests",
          lines: [
            { prefix: "Снимок", text: "Мгновенный zero-copy APFS shadow-клон создан за 4 мс", tone: "info" },
            { prefix: "Egress", text: "Zero-Secret прокси активен — ключи Keychain не попадают в промпт", tone: "accent" },
            { prefix: "Dry-Run", text: "0 записей вне рабочей папки · 18/18 тестов зелёные", tone: "success" },
            { prefix: "Commit", text: "Проверенный diff готов к переносу в рабочую копию", tone: "muted" },
          ],
        },
        {
          id: "context",
          label: "Контекст и телеметрия",
          status: "Live Radar · 12 контуров графа",
          command: "@EngineRuntime @con-zero-trust-sandbox",
          lines: [
            { prefix: "Граф", text: "Загружено 2 контракта и 4 среза символов (1 840 токенов вместо 42k)", tone: "info" },
            { prefix: "Кэш", text: "Префикс промпта стабилен · 91.4% повторного KV-кэша ($0.014/запуск)", tone: "success" },
            { prefix: "Проба", text: "Model Readiness Probe пройден: планирование, tool-calling, JSON", tone: "accent" },
            { prefix: "Квоты", text: "RPM 12/60 · TPM 18k/200k · Без задержек по лимитам", tone: "muted" },
          ],
        },
      ],
    },
    bento: {
      eyebrow: "Ключевые примитивы",
      title: "Создано как нативный инструмент macOS, а не веб-обёртка",
      subtitle:
        "Каждый слой — от 4-слотового интерфейса Tahoe до изолированного MCP-рантайма — сделан ради скорости, ясности и проверяемого результата.",
      readDocsLabel: "Читать гайд →",
      cards: [
        {
          id: "cognitive-engine",
          eyebrow: "Agent Kernel",
          title: "Двойной движок: Loop и Graph",
          description:
            "Раздельные слоты Thinking, Decision и Execution с детерминированными контрактами передачи, защитой от зацикливания и цепочками фолбэков.",
          metric: "Thinking ⇄ Decision → Execution",
          accent: "primary",
          docsSlug: "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
          layout: "wide",
          visual: "cognitive",
        },
        {
          id: "zero-trust",
          eyebrow: "Безопасность Zero-Trust",
          title: "Seatbelt, Micro-VM и Zero-Secret Egress",
          description:
            "Изолируйте команды в macOS Seatbelt или Linux Micro-VM, проверяйте правки в APFS Shadow Dry-Run и храните ключи только в Keychain.",
          metric: "Tier-1 Seatbelt · Tier-2 Micro-VM",
          accent: "success",
          docsSlug: "05-security-and-sandboxes/zero-trust-and-seatbelt",
        },
        {
          id: "harness-mcp",
          eyebrow: "Расширяемость",
          title: "5-ленточный Harness и OAuth 2.1 MCP",
          description:
            "Управляйте Rules, AAIF Skills, Hooks и Stdio/HTTP MCP-серверами с SHA-256 защитой от подмены и ленивой загрузкой инструментов.",
          metric: "Stdio + Streamable HTTP · PKCE",
          accent: "violet",
          docsSlug: "03-harness-and-mcp/mcp-connectors",
        },
        {
          id: "context-graph",
          eyebrow: "Контекст и наблюдаемость",
          title: "Context Graph, KV-кэш и Model Evals",
          description:
            "Ориентируйтесь по живому графу архитектуры вместо слепых grep-циклов. Контролируйте бюджет токенов, KV-кэш и пробы готовности моделей.",
          metric: "Live Radar · Headless Evals",
          accent: "teal",
          docsSlug: "04-context-and-telemetry/context-graph-mission-map",
          layout: "wide",
          visual: "context",
        },
        {
          id: "native-ui",
          eyebrow: "macOS 26 Tahoe",
          title: "4-слотовый Workbench, Conveyor Chat и Diff Viewer",
          description:
            "Неблокирующая FIFO-очередь промптов, встроенный PTY-терминал, мультифайловый Diff Viewer с подсветкой и нативные темы Light и Warm Graphite.",
          metric: "0% Electron · SwiftUI + AppKit",
          accent: "blue",
          docsSlug: "01-workspace/workbench-and-themes",
          layout: "full",
          visual: "workbench",
        },
      ],
    },
    pipeline: {
      eyebrow: "Анатомия запуска агента",
      title: "От задачи до проверенного diff — без «чёрных ящиков»",
      subtitle:
        "Выберите любой этап, чтобы увидеть, как MCP COOP связывает контекст, планирование, изоляцию и верификацию.",
      stageLabel: "Этап",
      steps: [
        {
          id: "context",
          stepNumber: "01",
          shortLabel: "Контекст и граф",
          title: "Прогрессивный сбор контекста",
          summary:
            "Вместо засорения окна слепым поиском MCP COOP обращается к живому Context Graph и AST-индексу, подгружая только нужные символы и контракты.",
          details: [
            "3-этапная выборка сохраняет стабильность префикса серверного KV-кэша",
            "Точное прикрепление файлов, символов Swift, Git diff и узлов графа через @",
            "Кольца токенов и квот в реальном времени защищают от перерасхода",
          ],
          moduleTag: "EngineContext",
          artifactTitle: "context-retrieval.log",
          artifactLines: [
            "→ @mod-engine-runtime  (340 токенов · кэш)",
            "→ @con-zero-trust      (290 токенов · кэш)",
            "✓ 94.2% попадание в KV-кэш · 0 слепых grep-циклов",
          ],
        },
        {
          id: "think-decide",
          stepNumber: "02",
          shortLabel: "Thinking ⇄ Decision",
          title: "Структурное планирование и арбитраж",
          summary:
            "Отделяйте глубокое рассуждение от быстрых решений маршрутизации. Используйте /grill-me и /plan, чтобы утвердить архитектуру до правок кода.",
          details: [
            "Переключение между режимами Loop и многослотовым Graph",
            "Coordinator делегирует изолированные задачи сабагентам по контрактам #H-N",
            "Защита Foreman отслеживает зацикливание и глубину делегирования",
          ],
          moduleTag: "EngineRuntime",
          artifactTitle: "handoff-contract-#H-1.json",
          artifactLines: [
            '{ "role": "Implementer", "depth": 1, "scope": "TokenVault" }',
            '{ "guard": "Foreman", "maxTurns": 8, "fallback": "ready" }',
            "✓ План подтверждён кнопкой Proceed в 1 клик",
          ],
        },
        {
          id: "sandbox",
          stepNumber: "03",
          shortLabel: "Изолированный запуск",
          title: "Zero-Trust песочница и Live Browser",
          summary:
            "Команды выполняются внутри Seatbelt или Linux Micro-VM, а веб-сценарии — в эфемерном Split-Horizon WebKit-браузере.",
          details: [
            "APFS Shadow Dry-Run показывает результат опасных команд до изменения рабочей копии",
            "Zero-Secret Egress подставляет секреты на границе — они не попадают в промпт",
            "Human Handoff позволяет перехватить браузер для входа и вернуть агенту",
          ],
          moduleTag: "EngineSandbox",
          artifactTitle: "sandbox-exec.audit",
          artifactLines: [
            "sandbox: Tier-1 Seatbelt + APFS Shadow Clone",
            "egress:  Zero-Secret proxy (0 утечек токенов)",
            "✓ Рабочая копия не затронута до подтверждения",
          ],
        },
        {
          id: "verify",
          stepNumber: "04",
          shortLabel: "Diff и верификация",
          title: "Наблюдаемое ревью и Evals",
          summary:
            "Проверяйте изменения в мультифайловом Diff Viewer, фильтруйте логи выполнения и отправляйте сложные кейсы прямо в Golden Eval Dataset.",
          details: [
            "Встроенный PTY-терминал и панель Git Changes с Commit/Push",
            "Пометка ошибки в логах в 1 клик превращается в регрессионный тест",
            "Model Readiness Probes проверяют надёжность tool-calling до подключения модели",
          ],
          moduleTag: "Workbench & Evals",
          artifactTitle: "verification-summary.diff",
          artifactLines: [
            "M  TokenVault.swift          +28  -9",
            "A  TokenVaultTests.swift     +64  -0",
            "✓ 14/14 Swift Testing пройдено · Готово к релизу",
          ],
        },
      ],
    },
    docsMap: {
      eyebrow: "Документация",
      title: "Понятные руководства по каждому слою среды",
      subtitle:
        "Изучайте разделы на русском или английском — с мгновенным поиском и архитектурными диаграммами.",
      openAllDocs: "Открыть всю документацию →",
      sections: [
        {
          number: "01",
          title: "Рабочее пространство и UI",
          description: "4-слотовый WorkbenchShell, Conveyor Chat, слэш-команды, PTY-терминал и Diff Viewer.",
          slug: "01-workspace/workbench-and-themes",
        },
        {
          number: "02",
          title: "Агенты и оркестрация",
          description: "Движок Loop vs Graph, Pipeline Mission Control, иерархия 11 ролей и Live Browser.",
          slug: "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
        },
        {
          number: "03",
          title: "Harness и экосистема MCP",
          description: "5-ленточный Harness Control Deck, Rules, AAIF Skills, Hooks и OAuth 2.1 MCP-коннекторы.",
          slug: "03-harness-and-mcp/harness-control-deck",
        },
        {
          number: "04",
          title: "Контекст, телеметрия и Evals",
          description: "Карта Context Graph, оптимизация KV-кэша, кольца квот и пробы готовности моделей.",
          slug: "04-context-and-telemetry/context-graph-mission-map",
        },
        {
          number: "05",
          title: "Безопасность и песочницы",
          description: "Профили Seatbelt, Tier-2 Linux Micro-VM, APFS Shadow Dry-Run и аудит-логи.",
          slug: "05-security-and-sandboxes/zero-trust-and-seatbelt",
        },
        {
          number: "06",
          title: "Настройки и справочник",
          description: "Единые настройки, хранение ключей в Keychain, горячие клавиши и FAQ.",
          slug: "06-settings-and-reference/unified-settings",
        },
      ],
      developerSection: {
        number: "07",
        title: "Разработчикам и архитектура",
        description:
          "5-слойная архитектура пакетов Swift 6.4, правила строгой безопасности памяти, контуры верификации и сборка из исходников.",
        slug: "07-developers/architecture-and-building",
      },
    },
    community: {
      eyebrow: "Open Source и обратная связь",
      title: "Развиваем открыто вместе с инженерами",
      subtitle:
        "Делитесь пайплайнами и правилами Harness, предлагайте MCP-пресеты или сообщайте об ошибках прямо на GitHub.",
      discussionsTitle: "GitHub Discussions",
      discussionsBody: "Обсуждение идей, обмен правилами Harness, скиллами и сценариями оркестрации.",
      discussionsCta: "Перейти в Discussions →",
      issuesTitle: "Трекер задач и багов",
      issuesBody: "Нашли ошибку или краевой случай в песочнице? Откройте тикет прямо в репозитории.",
      issuesCta: "Сообщить о проблеме →",
    },
    footer: {
      tagline: "Нативная среда агентной разработки и оркестратор Harness для macOS 26.0+.",
      docsHeading: "Документация",
      communityHeading: "Сообщество",
      docsLinks: [
        { label: "Быстрый старт", path: "/ru/docs/" },
        { label: "Рабочее пространство", path: "/ru/docs/01-workspace/workbench-and-themes/" },
        { label: "MCP-коннекторы", path: "/ru/docs/03-harness-and-mcp/mcp-connectors/" },
        { label: "Безопасность и песочницы", path: "/ru/docs/05-security-and-sandboxes/zero-trust-and-seatbelt/" },
      ],
      discussionsLabel: "Обсуждения",
      issuesLabel: "Баг-трекер",
      licenseNote: "Open Source · Написано на Swift 6.4",
    },
  },
};
