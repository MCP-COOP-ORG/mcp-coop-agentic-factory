/**
 * SSOT Site Configuration — MCP COOP · Agentic Factory
 * Single source of truth for production domain (`https://mcpcoop.org`), release links,
 * OpenGraph social cards, founder metadata, and license URLs across Astro, Starlight,
 * JSON-LD `@graph`, `robots.txt`, and `llms.txt`.
 */

import changelogData from "../generated/changelog.json";

export type Locale = "en" | "ru";

export interface SocialLinks {
  github: string;
  discussions: string;
  issues: string;
  youtube?: string;
  telegram?: string;
  x?: string;
  discord?: string;
}

export interface ReleaseConfig {
  /** Set a version string (e.g. "1.0.0") when a signed DMG release is published. */
  version: string | null;
  /** Set the direct .dmg URL to automatically switch the primary hero CTA from GitHub to Download. */
  dmgUrl: string | null;
  requirements: string;
  quickBuildCommand: string;
}

export interface YouTubeConfig {
  /** Paste the 11-character YouTube video ID once uploaded to auto-enable the walkthrough player. */
  demoVideoId: string | null;
  demoTitle: Record<Locale, string>;
  demoDurationIso: string;
}

export const SITE_CONFIG = {
  brandName: "MCP COOP",
  brandSubtitle: "Agentic Factory",
  fullTitle: "MCP COOP · Agentic Factory — Native macOS Agentic Engineering Factory",
  siteUrl: "https://mcpcoop.org",
  defaultLocale: "en" as Locale,
  locales: ["en", "ru"] as const,

  githubRepo: "MCP-COOP-ORG/mcp-coop-agentic-factory",
  githubBranch: "main",

  founder: {
    name: "Vitali Shpakowski",
    url: "https://shpakowski.github.io/",
  },

  license: {
    name: "MCP Coop Source-Available & Free Use License",
    url: "https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/blob/main/LICENSE.md",
  },

  socials: {
    github: "https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory",
    discussions: "https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/discussions",
    issues: "https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/issues",
    youtube: undefined,
    telegram: undefined,
    x: undefined,
    discord: undefined,
  } satisfies SocialLinks,

  release: {
    version: changelogData.latestRelease?.version ?? "0.9.0-beta",
    dmgUrl:
      changelogData.latestRelease?.dmgUrl ??
      "https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/releases/download/v0.9.0-beta/MCP-COOP-0.9.0-beta.dmg",
    requirements: "macOS 26.0+ · Apple Silicon · Swift 6.4",
    quickBuildCommand:
      "git clone https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory.git && cd mcp-coop-agentic-factory && make ship-open",
  } satisfies ReleaseConfig,

  youtube: {
    demoVideoId: null,
    demoTitle: {
      en: "MCP COOP — Product Walkthrough & Multi-Agent Tutorial",
      ru: "MCP COOP — Обзор продукта и работа с мультиагентной средой",
    },
    demoDurationIso: "PT6M",
  } satisfies YouTubeConfig,

  logos: {
    faviconIco: "/favicon.ico",
    mark: "/icons/logo-mark.svg",
    pngFallback: "/icons/logo-dark.png",
    ogLanding: {
      en: "/og/og-en.png",
      ru: "/og/og-ru.png",
    },
    ogDocs: {
      en: "/og/og-docs-en.png",
      ru: "/og/og-docs-ru.png",
    },
  },
} as const;

export function getLocalizedPath(locale: Locale, path = "/"): string {
  const withLead = path.startsWith("/") ? path : `/${path}`;
  const clean = withLead.endsWith("/") ? withLead : `${withLead}/`;
  if (locale === SITE_CONFIG.defaultLocale) {
    return clean;
  }
  return clean === "/" ? `/${locale}/` : `/${locale}${clean}`;
}

export function getDocsEditUrl(locale: Locale, relativeFile: string): string {
  return `https://github.com/${SITE_CONFIG.githubRepo}/edit/${SITE_CONFIG.githubBranch}/docs/${locale}/${relativeFile}`;
}
