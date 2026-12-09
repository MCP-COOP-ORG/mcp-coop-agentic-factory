/**
 * SSOT Site Configuration — MCP COOP · Agentic Factory
 * Update `siteUrl`, `release.dmgUrl`, `youtube.demoVideoId`, or `socials` here
 * and the entire site (CTA buttons, SEO canonical/hreflang, JSON-LD, llms.txt) updates automatically.
 */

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
}

export interface YouTubeConfig {
  /** Paste the 11-character YouTube video ID (e.g. "dQw4w9WgXcQ") once uploaded. */
  demoVideoId: string | null;
  demoTitle: Record<Locale, string>;
  demoDurationIso: string;
}

export const SITE_CONFIG = {
  brandName: "MCP COOP",
  brandSubtitle: "Agentic Factory",
  fullTitle: "MCP COOP — Agentic Factory for macOS",
  /** Switch to "https://mcp-coop.org" when custom domain is connected. */
  siteUrl: "https://mcp-coop-87866.web.app",
  futureDomain: "https://mcp-coop.org",
  defaultLocale: "en" as Locale,
  locales: ["en", "ru"] as const,

  githubRepo: "MCP-COOP-ORG/mcp-coop-agentic-factory",
  githubBranch: "main",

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
    version: null,
    dmgUrl: null,
    requirements: "macOS 26.0+ · Apple Silicon · Swift 6.4",
  } satisfies ReleaseConfig,

  youtube: {
    demoVideoId: null,
    demoTitle: {
      en: "MCP COOP — Product Walkthrough & Multi-Agent Tutorial",
      ru: "MCP COOP — Обзор продукта и туториал по работе с агентами",
    },
    demoDurationIso: "PT6M",
  } satisfies YouTubeConfig,

  logos: {
    mark: "/icons/logo-mark.svg",
    light: "/icons/logo-mark.svg",
    dark: "/icons/logo-mark.svg",
    favicon: "/icons/logo-mark.svg",
    ogImage: "/icons/logo-dark.png",
  },
} as const;

export function getLocalizedPath(locale: Locale, path = "/"): string {
  const clean = path.startsWith("/") ? path : `/${path}`;
  if (locale === SITE_CONFIG.defaultLocale) {
    return clean;
  }
  return clean === "/" ? `/${locale}/` : `/${locale}${clean}`;
}

export function getDocsEditUrl(locale: Locale, relativeFile: string): string {
  return `https://github.com/${SITE_CONFIG.githubRepo}/edit/${SITE_CONFIG.githubBranch}/docs/${locale}/${relativeFile}`;
}
