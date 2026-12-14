/**
 * SSOT Changelog Parser — parses root CHANGELOG.md & CHANGELOG.ru.md (Keep a Changelog 1.1.0)
 * plus optional web/public/updates/appcast.xml and dist/release-meta-*.json.
 * Outputs:
 *   - web/src/generated/changelog.json
 *   - web/src/content/docs/docs/changelog.mdx
 *   - web/src/content/docs/ru/docs/changelog.mdx
 *   - Raw markdown + search index records for sync-docs.mjs
 */

import fs from "node:fs/promises";
import path from "node:path";

const GITHUB_REPO = "MCP-COOP-ORG/mcp-coop-agentic-factory";

const SECTION_KIND_MAP = {
  improvements: "added",
  улучшения: "added",
  fixes: "fixed",
  исправления: "fixed",
  added: "added",
  добавлено: "added",
  changed: "changed",
  изменено: "changed",
  fixed: "fixed",
  исправлено: "fixed",
  security: "security",
  безопасность: "security",
  deprecated: "deprecated",
  устарело: "deprecated",
  removed: "removed",
  удалено: "removed",
  "known issues": "known-issues",
  "известные ограничения": "known-issues",
  "известные проблемы": "known-issues",
};

function toSlugAnchor(version) {
  return version
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, "")
    .trim()
    .replace(/\s+/g, "-");
}

function detectChannel(version, isUnreleased) {
  if (isUnreleased) return "next";
  return /-(beta|alpha|rc)/i.test(version) ? "beta" : "stable";
}

function classifySectionKind(heading) {
  const key = heading.trim().toLowerCase();
  return SECTION_KIND_MAP[key] || "other";
}

/**
 * Parse a Keep a Changelog 1.1.0 Markdown string into structured release entries.
 */
export function parseKeepAChangelog(markdown) {
  const lines = markdown.replace(/\r\n/g, "\n").split("\n");
  const refLinks = {};

  for (const line of lines) {
    const refMatch = line.match(/^\[([^\]]+)\]:\s*(\S+)\s*$/);
    if (refMatch) {
      refLinks[refMatch[1].trim().toLowerCase()] = refMatch[2].trim();
    }
  }

  const entries = [];
  let currentEntry = null;
  let currentSection = null;

  for (const rawLine of lines) {
    const line = rawLine.trimEnd();

    // Release heading: ## [0.9.0-beta] - 2026-12-13  or  ## [Unreleased]
    const h2Match = line.match(/^##\s+\[?([^\]\s]+)\]?(?:\s*[-–—]\s*(\d{4}-\d{2}-\d{2}))?\s*$/);
    if (h2Match) {
      const rawVer = h2Match[1].replace(/^v/i, "").trim();
      const isUnreleased = rawVer.toLowerCase() === "unreleased";
      const date = h2Match[2] || null;
      currentEntry = {
        version: isUnreleased ? "Unreleased" : rawVer,
        isUnreleased,
        anchor: toSlugAnchor(rawVer),
        channel: detectChannel(rawVer, isUnreleased),
        date,
        compareUrl: refLinks[rawVer.toLowerCase()] || null,
        sections: [],
      };
      entries.push(currentEntry);
      currentSection = null;
      continue;
    }

    if (!currentEntry) continue;

    // Category heading: ### Added / ### Добавлено
    const h3Match = line.match(/^###\s+(.+)$/);
    if (h3Match) {
      const title = h3Match[1].trim();
      currentSection = {
        kind: classifySectionKind(title),
        title,
        items: [],
      };
      currentEntry.sections.push(currentSection);
      continue;
    }

    // Bullet item
    const bulletMatch = line.match(/^-\s+(.+)$/);
    if (bulletMatch && currentSection) {
      currentSection.items.push(bulletMatch[1].trim());
      continue;
    }

    // Continuation line for previous bullet
    if (currentSection && currentSection.items.length > 0 && /^\s{2,}\S/.test(rawLine)) {
      const lastIdx = currentSection.items.length - 1;
      currentSection.items[lastIdx] += " " + line.trim();
    }
  }

  // Drop empty sections
  for (const entry of entries) {
    entry.sections = entry.sections.filter((s) => s.items.length > 0);
  }

  const unreleased = entries.find((e) => e.isUnreleased) || null;
  const releases = entries.filter((e) => !e.isUnreleased);

  return {
    releases,
    unreleased: unreleased && unreleased.sections.length > 0 ? unreleased : null,
  };
}

/**
 * Extract per-version build/enclosure metadata from web/public/updates/appcast.xml (if present).
 */
async function readAppcastMetadata(webRoot) {
  const byVersion = {};
  const appcastPath = path.join(webRoot, "public", "updates", "appcast.xml");
  let xml = "";
  try {
    xml = await fs.readFile(appcastPath, "utf8");
  } catch {
    return byVersion;
  }

  const itemBlocks = xml.match(/<item>[\s\S]*?<\/item>/g) || [];
  for (const block of itemBlocks) {
    const shortVer = block.match(/<sparkle:shortVersionString>([^<]+)<\/sparkle:shortVersionString>/)?.[1]?.trim();
    if (!shortVer) continue;
    const buildStr = block.match(/<sparkle:version>([^<]+)<\/sparkle:version>/)?.[1]?.trim();
    const minOs = block.match(/<sparkle:minimumSystemVersion>([^<]+)<\/sparkle:minimumSystemVersion>/)?.[1]?.trim();
    const enclosureUrl = block.match(/<enclosure[^>]*\burl="([^"]+)"/)?.[1]?.trim();
    const lengthStr = block.match(/<enclosure[^>]*\blength="([^"]+)"/)?.[1]?.trim();

    byVersion[shortVer] = {
      build: buildStr ? Number.parseInt(buildStr, 10) || null : null,
      minOs: minOs || "26.0",
      dmgUrl: enclosureUrl || null,
      byteLength: lengthStr ? Number.parseInt(lengthStr, 10) || 0 : 0,
    };
  }
  return byVersion;
}

/**
 * Optionally enrich with local dist/release-meta-<VERSION>.json (sha256, byteLength, build).
 */
async function readDistReleaseMeta(repoRoot) {
  const byVersion = {};
  const distDir = path.join(repoRoot, "dist");
  let names = [];
  try {
    names = await fs.readdir(distDir);
  } catch {
    return byVersion;
  }

  for (const name of names) {
    if (!/^release-meta-.+\.json$/.test(name)) continue;
    try {
      const data = JSON.parse(await fs.readFile(path.join(distDir, name), "utf8"));
      if (data?.version) {
        byVersion[data.version] = {
          build: typeof data.build === "number" ? data.build : null,
          dmgUrl: data.dmgUrl || null,
          sha256: data.sha256 || null,
          byteLength: typeof data.byteLength === "number" ? data.byteLength : 0,
        };
      }
    } catch {
      // Ignore malformed local dist files
    }
  }
  return byVersion;
}

function enrichReleases(releases, appcastMeta, distMeta) {
  return releases.map((rel) => {
    const appcast = appcastMeta[rel.version] || {};
    const dist = distMeta[rel.version] || {};
    const defaultDmgUrl = `https://github.com/${GITHUB_REPO}/releases/download/v${rel.version}/MCP-COOP-${rel.version}.dmg`;
    const defaultTagUrl = `https://github.com/${GITHUB_REPO}/releases/tag/v${rel.version}`;

    return {
      ...rel,
      build: dist.build ?? appcast.build ?? null,
      minOs: appcast.minOs ?? "26.0",
      dmgUrl: dist.dmgUrl || appcast.dmgUrl || defaultDmgUrl,
      tagUrl: rel.compareUrl || defaultTagUrl,
      sha256: dist.sha256 ?? null,
      byteLength: dist.byteLength || appcast.byteLength || 0,
    };
  });
}

function buildStarlightMdx(locale, localeData) {
  const isRu = locale === "ru";
  const title = isRu ? "История изменений" : "Changelog";
  const description = isRu
    ? "Все релизы и обновления MCP COOP для macOS: новые функции, исправления, безопасность, ссылки на скачивание DMG и контрольные суммы."
    : "All MCP COOP macOS releases and updates: new features, fixes, security improvements, direct DMG downloads, and release notes.";

  const importPrefix = isRu ? "../../../../" : "../../../";

  const lines = [
    "---",
    `title: ${JSON.stringify(title)}`,
    `description: ${JSON.stringify(description)}`,
    "sidebar:",
    `  label: ${JSON.stringify(title)}`,
    "  order: 2",
    "tableOfContents:",
    "  minHeadingLevel: 2",
    "  maxHeadingLevel: 2",
    "---",
    "",
    `import ChangelogOverview from "${importPrefix}components/ChangelogOverview.astro";`,
    `import ChangelogReleaseCard from "${importPrefix}components/ChangelogReleaseCard.astro";`,
    "",
    `<ChangelogOverview locale="${locale}" />`,
    "",
  ];

  localeData.releases.forEach((rel, index) => {
    lines.push(`## ${rel.version}`);
    lines.push("");
    lines.push(
      `<ChangelogReleaseCard locale="${locale}" anchor="${rel.anchor}" defaultOpen={${index === 0 ? "true" : "false"}} />`,
    );
    lines.push("");
  });

  return lines.join("\n");
}

function buildSearchRecords(locale, localeData, webUrl) {
  const isRu = locale === "ru";
  const pageTitle = isRu ? "История изменений" : "Changelog";
  const records = [];

  for (const rel of localeData.releases) {
    const snippet = rel.sections
      .flatMap((s) => s.items)
      .join(" ")
      .replace(/[*`[\]()]/g, "")
      .slice(0, 320);

    records.push({
      title: pageTitle,
      section: `v${rel.version}${rel.date ? ` (${rel.date})` : ""}`,
      url: `${webUrl}#${rel.anchor}`,
      text: snippet,
    });
  }

  return records;
}

/**
 * Sync CHANGELOG.md (+ optional CHANGELOG.ru.md) into web/src/generated/changelog.json,
 * Starlight MDX pages, raw Markdown, and doc records for llms.txt & search indexes.
 */
export async function syncChangelog({ repoRoot, webRoot, starlightDocsRoot, rawDocsRoot, siteUrl }) {
  const enPath = path.join(repoRoot, "CHANGELOG.md");
  const ruPath = path.join(repoRoot, "CHANGELOG.ru.md");

  const enRaw = await fs.readFile(enPath, "utf8");
  let ruRaw = null;
  try {
    ruRaw = await fs.readFile(ruPath, "utf8");
  } catch {
    ruRaw = enRaw;
  }

  const [appcastMeta, distMeta] = await Promise.all([
    readAppcastMetadata(webRoot),
    readDistReleaseMeta(repoRoot),
  ]);

  const parsedEn = parseKeepAChangelog(enRaw);
  const parsedRu = parseKeepAChangelog(ruRaw);

  const enReleases = enrichReleases(parsedEn.releases, appcastMeta, distMeta);
  const ruReleases = enrichReleases(
    parsedRu.releases.length > 0 ? parsedRu.releases : parsedEn.releases,
    appcastMeta,
    distMeta,
  );

  const latest = enReleases[0] || null;
  const payload = {
    generatedAt: new Date().toISOString(),
    appcastUrl: `${siteUrl}/updates/appcast.xml`,
    latestRelease: latest
      ? {
          version: latest.version,
          date: latest.date,
          channel: latest.channel,
          anchor: latest.anchor,
          build: latest.build,
          dmgUrl: latest.dmgUrl,
          tagUrl: latest.tagUrl,
          sha256: latest.sha256,
          byteLength: latest.byteLength,
        }
      : null,
    en: {
      releases: enReleases,
      unreleased: parsedEn.unreleased,
    },
    ru: {
      releases: ruReleases,
      unreleased: parsedRu.unreleased || parsedEn.unreleased,
    },
  };

  const generatedDir = path.join(webRoot, "src", "generated");
  await fs.mkdir(generatedDir, { recursive: true });
  await fs.writeFile(path.join(generatedDir, "changelog.json"), JSON.stringify(payload, null, 2) + "\n", "utf8");

  const docEntries = {};
  for (const locale of ["en", "ru"]) {
    const mdx = buildStarlightMdx(locale, payload[locale]);
    const mdxPath =
      locale === "en"
        ? path.join(starlightDocsRoot, "docs", "changelog.mdx")
        : path.join(starlightDocsRoot, locale, "docs", "changelog.mdx");
    await fs.mkdir(path.dirname(mdxPath), { recursive: true });
    await fs.writeFile(mdxPath, mdx, "utf8");

    const rawContent = locale === "ru" ? ruRaw : enRaw;
    const rawPath = path.join(rawDocsRoot, locale, "changelog.md");
    await fs.mkdir(path.dirname(rawPath), { recursive: true });
    await fs.writeFile(rawPath, rawContent, "utf8");

    const webUrl = locale === "en" ? `${siteUrl}/docs/changelog/` : `${siteUrl}/ru/docs/changelog/`;
    const rawUrl = `${siteUrl}/docs-raw/${locale}/changelog.md`;

    docEntries[locale] = {
      relPath: "changelog.md",
      title: locale === "ru" ? "История изменений" : "Changelog",
      description:
        locale === "ru"
          ? "История релизов MCP COOP для macOS, заметки об обновлениях, ссылки на DMG и Sparkle appcast."
          : "MCP COOP macOS release history, version notes, direct DMG links, and Sparkle 2 appcast feed.",
      webUrl,
      rawUrl,
      cleanRawMarkdown: rawContent,
      searchRecords: buildSearchRecords(locale, payload[locale], webUrl),
    };
  }

  return { payload, docEntries };
}
