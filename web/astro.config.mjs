import { defineConfig } from "astro/config";
import starlight from "@astrojs/starlight";
import sitemap from "@astrojs/sitemap";
import { SITE_CONFIG } from "./src/config/site";

export default defineConfig({
  site: SITE_CONFIG.siteUrl,
  trailingSlash: "always",
  integrations: [
    starlight({
      title: SITE_CONFIG.brandName,
      description:
        "Native macOS 26.0+ agentic development environment and declarative harness orchestrator built in Swift 6.4.",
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
      customCss: ["./src/styles/tokens.css"],
      components: {
        Header: "./src/components/starlight/DocsHeader.astro",
        Head: "./src/components/starlight/DocsHead.astro",
        Footer: "./src/components/starlight/DocsFooter.astro",
      },
      sidebar: [
        {
          label: "Overview",
          translations: { ru: "Обзор" },
          items: [{ label: "Quick Start & Map", translations: { ru: "Быстрый старт и карта" }, slug: "docs" }],
        },
        {
          label: "01 · Workspace & UI",
          translations: { ru: "01 · Рабочее пространство и UI" },
          autogenerate: { directory: "docs/01-workspace" },
        },
        {
          label: "02 · Agents & Orchestration",
          translations: { ru: "02 · Агенты и оркестрация" },
          autogenerate: { directory: "docs/02-agents-and-orchestration" },
        },
        {
          label: "03 · Harness & MCP",
          translations: { ru: "03 · Harness и MCP" },
          autogenerate: { directory: "docs/03-harness-and-mcp" },
        },
        {
          label: "04 · Context, Telemetry & Evals",
          translations: { ru: "04 · Контекст, телеметрия и Evals" },
          autogenerate: { directory: "docs/04-context-and-telemetry" },
        },
        {
          label: "05 · Security & Sandboxes",
          translations: { ru: "05 · Безопасность и песочницы" },
          autogenerate: { directory: "docs/05-security-and-sandboxes" },
        },
        {
          label: "06 · Settings & Reference",
          translations: { ru: "06 · Настройки и справочник" },
          autogenerate: { directory: "docs/06-settings-and-reference" },
        },
        {
          label: "07 · Developers & Architecture",
          translations: { ru: "07 · Разработчикам и архитектура" },
          autogenerate: { directory: "docs/07-developers" },
        },
      ],
    }),
    sitemap({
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
