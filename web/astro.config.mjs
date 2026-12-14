import { defineConfig } from "astro/config";
import starlight from "@astrojs/starlight";
import sitemap from "@astrojs/sitemap";
import { SITE_CONFIG } from "./src/config/site";

const EN_DOC_SLUGS = [
  "changelog",
  "01-workspace/workbench-and-themes",
  "01-workspace/conveyor-chat",
  "01-workspace/slash-commands-and-mentions",
  "01-workspace/terminal-diff-and-diagnostics",
  "02-agents-and-orchestration/cognitive-engine-loop-vs-graph",
  "02-agents-and-orchestration/pipeline-and-subagents",
  "02-agents-and-orchestration/live-browser",
  "03-harness-and-mcp/harness-control-deck",
  "03-harness-and-mcp/mcp-connectors",
  "04-context-and-telemetry/context-graph-mission-map",
  "04-context-and-telemetry/caching-quotas-and-telemetry",
  "04-context-and-telemetry/model-readiness-and-evals",
  "05-security-and-sandboxes/zero-trust-and-seatbelt",
  "05-security-and-sandboxes/microvm-and-shadow-dry-run",
  "05-security-and-sandboxes/audit-and-storage",
  "06-settings-and-reference/unified-settings",
  "06-settings-and-reference/keyboard-shortcuts-and-faq",
  "07-developers/architecture-and-building",
];

const enDocRedirects = Object.fromEntries(
  EN_DOC_SLUGS.map((slug) => [`/en/docs/${slug}/`, `/docs/${slug}/`]),
);

export default defineConfig({
  site: SITE_CONFIG.siteUrl,
  trailingSlash: "always",
  redirects: {
    "/en/": "/",
    "/en/docs/": "/docs/",
    ...enDocRedirects,
  },
  integrations: [
    starlight({
      title: SITE_CONFIG.brandName,
      description:
        "Native macOS 26.0+ agentic development workbench and declarative harness orchestrator in Swift 6.4. Supports Own API Keys LLM & Local SLM, OAuth 2.1 + Stdio MCP servers, Context Graph steering, and Seatbelt + Linux Micro-VM sandboxes.",
      logo: {
        src: "./public/icons/logo-mark.svg",
        alt: "MCP COOP Logo",
      },
      favicon: "/favicon.ico",
      head: [
        {
          tag: "link",
          attrs: {
            rel: "icon",
            type: "image/x-icon",
            href: "/favicon.ico",
            sizes: "any",
          },
        },
        {
          tag: "link",
          attrs: {
            rel: "apple-touch-icon",
            href: "/apple-touch-icon.png",
          },
        },
      ],
      defaultLocale: "root",
      locales: {
        root: {
          label: "English",
          lang: "en",
        },
        ru: {
          label: "Русский",
          lang: "ru",
        },
      },
      social: {
        github: SITE_CONFIG.socials.github,
      },
      customCss: ["./src/styles/tokens.css", "./src/styles/starlight-docs.css"],
      components: {
        Header: "./src/components/starlight/DocsHeader.astro",
        Head: "./src/components/starlight/DocsHead.astro",
        Footer: "./src/components/starlight/DocsFooter.astro",
      },
      sidebar: [
        {
          label: "Overview",
          translations: { ru: "Обзор" },
          items: [
            { label: "Quick Start & Map", translations: { ru: "Быстрый старт и карта" }, slug: "docs" },
            { label: "Changelog", translations: { ru: "История изменений" }, slug: "docs/changelog" },
          ],
        },
        {
          label: "01 · Workspace & UI",
          translations: { ru: "01 · Рабочее пространство и UI" },
          collapsed: true,
          autogenerate: { directory: "docs/01-workspace" },
        },
        {
          label: "02 · Agents & Orchestration",
          translations: { ru: "02 · Агенты и оркестрация" },
          collapsed: true,
          autogenerate: { directory: "docs/02-agents-and-orchestration" },
        },
        {
          label: "03 · Harness & MCP",
          translations: { ru: "03 · Harness и MCP" },
          collapsed: true,
          autogenerate: { directory: "docs/03-harness-and-mcp" },
        },
        {
          label: "04 · Context, Telemetry & Evals",
          translations: { ru: "04 · Контекст, телеметрия и Evals" },
          collapsed: true,
          autogenerate: { directory: "docs/04-context-and-telemetry" },
        },
        {
          label: "05 · Security & Sandboxes",
          translations: { ru: "05 · Безопасность и песочницы" },
          collapsed: true,
          autogenerate: { directory: "docs/05-security-and-sandboxes" },
        },
        {
          label: "06 · Settings & Reference",
          translations: { ru: "06 · Настройки и справочник" },
          collapsed: true,
          autogenerate: { directory: "docs/06-settings-and-reference" },
        },
        {
          label: "07 · Developers & Architecture",
          translations: { ru: "07 · Разработчикам и архитектура" },
          collapsed: true,
          autogenerate: { directory: "docs/07-developers" },
        },
      ],
    }),
    sitemap({
      filter: (page) =>
        !page.endsWith("/404/") && !page.endsWith("/404.html") && !new URL(page).pathname.startsWith("/en/"),
      i18n: {
        defaultLocale: "en",
        locales: {
          en: "en",
          ru: "ru",
        },
      },
    }),
  ],
});
