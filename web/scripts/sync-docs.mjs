#!/usr/bin/env node
/**
 * SSOT Documentation Auto-Parser & LLM/GEO Generator
 * Reads ../docs/{en,ru} without modifying source files and outputs:
 *   1. web/src/content/docs/docs/**       (English Starlight pages -> /docs/...)
 *   2. web/src/content/docs/ru/docs/**    (Russian Starlight pages -> /ru/docs/...)
 *   3. web/public/docs-raw/{en,ru}/**     (Clean Markdown copies for AI agents)
 *   4. web/public/llms.txt                (llmstxt.org EN primary index)
 *   5. web/public/ru/llms.txt             (llmstxt.org RU index)
 *   6. web/public/llms-full.txt           (Full EN Markdown bundle)
 *   7. web/public/ru/llms-full.txt        (Full RU Markdown bundle)
 *   8. web/public/robots.txt              (Crawler & AI-bot policy + Sitemap/LLM links)
 *   9. web/public/search-index-{en,ru}.json
 */

import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(__dirname, "..");
const REPO_ROOT = path.resolve(WEB_ROOT, "..");
const DOCS_SOURCE_ROOT = path.join(REPO_ROOT, "docs");
const STARLIGHT_DOCS_ROOT = path.join(WEB_ROOT, "src", "content", "docs");
const PUBLIC_ROOT = path.join(WEB_ROOT, "public");
const RAW_DOCS_ROOT = path.join(PUBLIC_ROOT, "docs-raw");

const SITE_URL = process.env.SITE_URL || "https://mcpcoop.org";
const LOCALES = ["en", "ru"];

/**
 * Canonical pedagogical reading order across all 7 volumes.
 * Prevents alphabetical sorting (e.g. conveyor-chat before workbench-and-themes)
 * from misordering Starlight's sidebar and Prev/Next pagination links.
 */
const PREFERRED_DOC_ORDER = [
  "index.md",
  "01-workspace/workbench-and-themes.md",
  "01-workspace/conveyor-chat.md",
  "01-workspace/slash-commands-and-mentions.md",
  "01-workspace/terminal-diff-and-diagnostics.md",
  "02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md",
  "02-agents-and-orchestration/pipeline-and-subagents.md",
  "02-agents-and-orchestration/live-browser.md",
  "03-harness-and-mcp/harness-control-deck.md",
  "03-harness-and-mcp/mcp-connectors.md",
  "04-context-and-telemetry/context-graph-mission-map.md",
  "04-context-and-telemetry/caching-quotas-and-telemetry.md",
  "04-context-and-telemetry/model-readiness-and-evals.md",
  "05-security-and-sandboxes/zero-trust-and-seatbelt.md",
  "05-security-and-sandboxes/microvm-and-shadow-dry-run.md",
  "05-security-and-sandboxes/audit-and-storage.md",
  "06-settings-and-reference/unified-settings.md",
  "06-settings-and-reference/keyboard-shortcuts-and-faq.md",
  "07-developers/architecture-and-building.md",
];

const DOC_ORDER_INDEX = new Map(PREFERRED_DOC_ORDER.map((relPath, idx) => [relPath, idx]));

/** Recursively list all .md files relative to a directory in canonical reading order. */
async function walkMarkdownFiles(dir, baseDir = dir) {
  const entries = await fs.readdir(dir, { withFileTypes: true });
  const files = [];
  for (const entry of entries) {
    if (entry.name.startsWith(".")) continue;
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      files.push(...(await walkMarkdownFiles(fullPath, baseDir)));
    } else if (entry.isFile() && entry.name.endsWith(".md")) {
      files.push(path.relative(baseDir, fullPath).split(path.sep).join("/"));
    }
  }
  return files.sort((a, b) => {
    const idxA = DOC_ORDER_INDEX.has(a) ? DOC_ORDER_INDEX.get(a) : Number.MAX_SAFE_INTEGER;
    const idxB = DOC_ORDER_INDEX.has(b) ? DOC_ORDER_INDEX.get(b) : Number.MAX_SAFE_INTEGER;
    if (idxA !== idxB) return idxA - idxB;
    return a.localeCompare(b, "en");
  });
}

function escapeYamlString(value) {
  return JSON.stringify(value.replace(/\s+/g, " ").trim());
}

/** Extract clean plain-text description from the first descriptive paragraph (falling back to initial callout if needed). */
function extractDescription(body) {
  const lines = body.split("\n");
  let inCodeBlock = false;
  const paragraphLines = [];
  const calloutLines = [];

  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (line.startsWith("```")) {
      inCodeBlock = !inCodeBlock;
      continue;
    }
    if (inCodeBlock) continue;
    if (!line) {
      if (paragraphLines.length > 0) break;
      continue;
    }
    if (line.startsWith(">")) {
      if (paragraphLines.length > 0) break;
      const cleanCallout = line
        .replace(/^>\s*/, "")
        .replace(/^\[!(?:NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*/i, "")
        .trim();
      if (cleanCallout && !/^\*\*(?:Docs|Документация|Навигация|Navigation):?\*\*/i.test(cleanCallout)) {
        calloutLines.push(cleanCallout);
      }
      continue;
    }
    if (
      line.startsWith("#") ||
      line.startsWith("---") ||
      line.startsWith("|") ||
      line.startsWith("- ") ||
      line.startsWith("* ") ||
      /^\d+\.\s/.test(line)
    ) {
      if (paragraphLines.length > 0) break;
      continue;
    }
    paragraphLines.push(line);
  }

  const sourceLines = paragraphLines.length > 0 ? paragraphLines : calloutLines;
  const plain = sourceLines
    .join(" ")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/[`*_~]/g, "")
    .replace(/\s+/g, " ")
    .trim();

  if (!plain) return "Official documentation for MCP COOP Agentic Factory.";
  return plain.length > 160 ? `${plain.slice(0, 157).trimEnd()}...` : plain;
}

/** Resolve a relative .md href to a clean Starlight route or GitHub URL. */
function resolveRelativeMdHref(href, currentDir, locale) {
  if (
    href.startsWith("http://") ||
    href.startsWith("https://") ||
    href.startsWith("mailto:") ||
    href.startsWith("#") ||
    href.startsWith("/")
  ) {
    return null;
  }

  const [filePart, hashPart] = href.split("#");
  if (!filePart.endsWith(".md")) {
    return null;
  }

  const routePrefix = locale === "en" ? "/docs" : `/${locale}/docs`;
  const resolved = path.posix.normalize(
    currentDir === "." ? filePart : path.posix.join(currentDir, filePart),
  );
  if (resolved.startsWith("..")) {
    const repoRel = path.posix.normalize(path.posix.join("docs", locale, resolved));
    return `https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory/blob/main/${repoRel}${hashPart ? `#${hashPart}` : ""}`;
  }

  let slug = resolved.replace(/\.md$/, "");
  if (slug === "index") {
    slug = "";
  } else if (slug.endsWith("/index")) {
    slug = slug.slice(0, -"/index".length);
  }

  const targetUrl = slug ? `${routePrefix}/${slug}/` : `${routePrefix}/`;
  return `${targetUrl}${hashPart ? `#${hashPart}` : ""}`;
}

/** Rewrite both Markdown ](...md) and inline HTML href="...md" links to clean Starlight routes. */
function rewriteRelativeMarkdownLinks(markdown, currentRelPath, locale) {
  const currentDir = path.posix.dirname(currentRelPath);

  const afterMdLinks = markdown.replace(/\]\(([^)\s]+)\)/g, (fullMatch, href) => {
    const target = resolveRelativeMdHref(href, currentDir, locale);
    return target ? `](${target})` : fullMatch;
  });

  return afterMdLinks.replace(/href=(["'])([^"']+)\1/g, (fullMatch, quote, href) => {
    const target = resolveRelativeMdHref(href, currentDir, locale);
    return target ? `href=${quote}${target}${quote}` : fullMatch;
  });
}

/** Convert GitHub alert blockquotes (> [!TIP], > [!NOTE], > [!IMPORTANT], > [!WARNING], > [!CAUTION]) into native Starlight :::asides. */
function convertGitHubAlertsToAsides(markdown) {
  const mapType = {
    NOTE: "note",
    TIP: "tip",
    IMPORTANT: "note",
    WARNING: "caution",
    CAUTION: "danger",
  };
  const lines = markdown.split("\n");
  const out = [];

  for (let i = 0; i < lines.length; i += 1) {
    const match = lines[i].match(/^>\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*$/i);
    if (!match) {
      out.push(lines[i]);
      continue;
    }

    const kind = mapType[match[1].toUpperCase()] || "note";
    const bodyLines = [];
    while (i + 1 < lines.length && /^>\s?/.test(lines[i + 1])) {
      i += 1;
      bodyLines.push(lines[i].replace(/^>\s?/, ""));
    }

    out.push(`:::${kind}`);
    out.push(...bodyLines);
    out.push(":::");
  }

  return out.join("\n");
}

/** GitHub-slugger compatible heading ID generator (matches Astro/rehype exactly for EN & RU). */
function slugifyHeading(rawHeading, seenCounts) {
  const clean = rawHeading
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/[`*_~<>]/g, "")
    .trim();
  const base = clean
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s-]/gu, "")
    .replace(/\s/g, "-");
  const count = seenCounts.get(base) ?? 0;
  seenCounts.set(base, count + 1);
  return count === 0 ? base : `${base}-${count}`;
}

/** Strip Markdown, table syntax, and alert markers into clean searchable plain text. */
function stripMarkdownToText(md) {
  return md
    .replace(/```[\s\S]*?```/g, " ")
    .replace(/^\s*\|?[\s:-]+\|[\s|:-]*$/gm, " ")
    .replace(/\|/g, " ")
    .replace(/\[!(?:NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]/gi, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/!\[([^\]]*)\]\([^)]+\)/g, "$1")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/^[>\s#*-]+/gm, " ")
    .replace(/[`*_~]/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

/** Extract section records (page root + every H2/H3 with exact anchor slug) for instant search. */
function extractSearchRecords(markdown, pageTitle, relPath, locale) {
  const routePrefix = locale === "en" ? "/docs" : `/${locale}/docs`;
  const slug = relPath === "index.md" ? "" : relPath.replace(/\.md$/, "");
  const pageUrl = slug ? `${routePrefix}/${slug}/` : `${routePrefix}/`;
  const folder = path.posix.dirname(relPath);
  const sectionLabel =
    folder === "."
      ? locale === "ru"
        ? "Обзор"
        : "Overview"
      : folder.replace(/^(\d+)-/, "$1 · ").replace(/-/g, " ");

  const lines = markdown.split("\n");
  const seenSlugs = new Map();
  const records = [];
  let currentHeading = pageTitle;
  let currentAnchor = "";
  let buffer = [];
  let inCode = false;
  let inMermaid = false;

  const flush = () => {
    const body = stripMarkdownToText(buffer.join("\n"));
    if (body.length > 0 || currentAnchor === "") {
      records.push({
        pageTitle,
        heading: currentHeading,
        section: sectionLabel,
        url: currentAnchor ? `${pageUrl}#${currentAnchor}` : pageUrl,
        body: body.slice(0, 1200),
      });
    }
    buffer = [];
  };

  for (const line of lines) {
    const trimmed = line.trim();
    if (trimmed.startsWith("```")) {
      if (!inCode) {
        inCode = true;
        inMermaid = /^```mermaid\b/i.test(trimmed);
      } else {
        inCode = false;
        inMermaid = false;
      }
      continue;
    }
    if (inMermaid) {
      continue;
    }
    if (!inCode) {
      const headingMatch = line.match(/^(#{2,3})\s+(.+)$/);
      if (headingMatch) {
        flush();
        const headingText = headingMatch[2]
          .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
          .replace(/[`*_~]/g, "")
          .trim();
        currentHeading = headingText;
        currentAnchor = slugifyHeading(headingMatch[2], seenSlugs);
        continue;
      }
    }
    buffer.push(line);
  }
  flush();

  return records;
}

/** Parse one Markdown file from ../docs/<locale>/ into Starlight-ready Markdown + metadata. */
function transformDoc(rawContent, relPath, locale, orderIndex) {
  let content = rawContent.replace(/\r\n/g, "\n").trimStart();

  // Strip existing frontmatter if any
  let existingTitle = null;
  if (content.startsWith("---\n")) {
    const endIdx = content.indexOf("\n---\n", 4);
    if (endIdx !== -1) {
      const fmBlock = content.slice(4, endIdx);
      const titleMatch = fmBlock.match(/^title:\s*["']?(.+?)["']?$/m);
      if (titleMatch) existingTitle = titleMatch[1].trim();
      content = content.slice(endIdx + 5).trimStart();
    }
  }

  // Extract first H1 as page title and remove it from body (Starlight renders H1 from frontmatter)
  let title = existingTitle;
  const h1Match = content.match(/^#\s+(.+)\n+/);
  if (h1Match) {
    if (!title) {
      title = h1Match[1].replace(/`/g, "").trim();
    }
    content = content.slice(h1Match[0].length).trimStart();
  }
  if (!title) {
    title = path.posix.basename(relPath, ".md").replace(/-/g, " ");
  }

  // Remove GitHub-only top breadcrumb blockquote (`> **Docs:** ...` or `> **Документация:** ...`)
  content = content
    .replace(/^>\s*\*\*(?:Docs|Документация|Навигация|Navigation):?\*\*[^\n]*\n+(?:---\n+)?/i, "")
    .trimStart();

  // Remove redundant GitHub-only bottom Prev/Next or Start Reading blocks (Starlight provides native pagination)
  content = content
    .replace(/\n*---\n*<p align="(?:center|right|left)">[\s\S]*?<\/p>\s*$/i, "")
    .replace(
      /\n*<p align="(?:center|right|left)">\s*(?:←|<strong>(?:Start Reading|Начать чтение|Open Full|Back to Cover))[\s\S]*?<\/p>\s*$/i,
      "",
    )
    .replace(/\n+---\n+(?:\*\*)?←\s*\[[^\n]*\s*$/i, "")
    .trimEnd();

  const description = extractDescription(content);
  const withAsides = convertGitHubAlertsToAsides(content);
  const rewrittenBody = rewriteRelativeMarkdownLinks(withAsides, relPath, locale);

  const frontmatter = [
    "---",
    `title: ${escapeYamlString(title)}`,
    `description: ${escapeYamlString(description)}`,
    "sidebar:",
    `  order: ${orderIndex}`,
    "---",
    "",
  ].join("\n");

  const routePrefix = locale === "en" ? "/docs" : `/${locale}/docs`;
  const slug = relPath === "index.md" ? "" : relPath.replace(/\.md$/, "");
  const webUrl = slug ? `${SITE_URL}${routePrefix}/${slug}/` : `${SITE_URL}${routePrefix}/`;
  const rawUrl = `${SITE_URL}/docs-raw/${locale}/${relPath}`;

  const searchRecords = extractSearchRecords(content, title, relPath, locale);

  return {
    title,
    description,
    relPath,
    webUrl,
    rawUrl,
    starlightMarkdown: `${frontmatter}${rewrittenBody}\n`,
    cleanRawMarkdown: `# ${title}\n\n${content}\n`,
    searchRecords,
  };
}

/** Generate llmstxt.org compliant /llms.txt (English primary index + Optional RU/full bundles). */
function buildLlmsTxt(docsByLocale) {
  const lines = [
    "# MCP COOP · Agentic Factory",
    "",
    "> Native macOS 26.0+ agentic development workbench & declarative harness orchestrator built in Swift 6.4. Features BYOK multi-model Loop/Graph orchestration, OAuth 2.1 + sandboxed Stdio MCP client, Context Graph visual Write/Read/Freeze steering, Model Readiness Evals, and Zero-Trust Seatbelt + Apple Silicon Linux Micro-VM sandboxes.",
    "",
    "## Key Facts",
    "",
    "- **Platform:** macOS 26.0+",
    "- **Implementation:** Native Swift 6.4 for macOS 26.0+ (SE-0458 strict memory safety)",
    "- **AI Providers:** BYOK via macOS Keychain (Anthropic, OpenAI, Google Gemini, DeepSeek, OpenRouter, Ollama / local OpenAI-compatible)",
    "- **MCP Client:** Sandboxed Stdio & Streamable HTTP with native OAuth 2.1 + PKCE and SHA-256 schema pinning",
    "- **Sandboxing:** Deny-default macOS Seatbelt, Apple Silicon Linux Micro-VM, APFS Copy-on-Write Shadow Dry-Run & Race 2x",
    "- **License:** Free to use & open-code under MCP Coop Source-Available & Free Use License",
    `- **Website:** ${SITE_URL}/`,
    "- **Repository:** https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory",
    "",
    "## English Documentation",
    "",
  ];

  for (const doc of docsByLocale.en) {
    lines.push(`- [${doc.title}](${doc.webUrl}) ([Raw MD](${doc.rawUrl})): ${doc.description}`);
  }

  lines.push(
    "",
    "## Optional",
    "",
    `- [Complete English Documentation Bundle (llms-full.txt)](${SITE_URL}/llms-full.txt): Single-file concatenated English Markdown manual for full-context ingestion.`,
    `- [Russian Documentation Index (ru/llms.txt)](${SITE_URL}/ru/llms.txt): Russian-language documentation index and key facts.`,
    `- [Complete Russian Documentation Bundle (ru/llms-full.txt)](${SITE_URL}/ru/llms-full.txt): Single-file concatenated Russian Markdown manual.`,
    `- [Russian Website](${SITE_URL}/ru/): Russian landing page.`,
  );

  for (const doc of docsByLocale.ru) {
    lines.push(`- [${doc.title}](${doc.webUrl}) ([Raw MD](${doc.rawUrl})): ${doc.description}`);
  }

  lines.push("");
  return lines.join("\n");
}

/** Generate llmstxt.org compliant /ru/llms.txt in Russian. */
function buildRuLlmsTxt(docsByLocale) {
  const lines = [
    "# MCP COOP · Agentic Factory (Русская документация)",
    "",
    "> Нативная среда агентной разработки и декларативный оркестратор оснастки для macOS 26.0+ на Swift 6.4. Поддерживает собственные API-ключи (BYOK) и локальные LLM, когнитивный движок Loop/Graph, OAuth 2.1 + Stdio MCP-клиент, Context Graph с визуальной блокировкой Write/Read/Freeze и песочницы Seatbelt + Linux Micro-VM.",
    "",
    "## Ключевые факты",
    "",
    "- **Платформа:** macOS 26.0+",
    "- **Реализация:** Нативный Swift 6.4 для macOS 26.0+ (строгая безопасность памяти SE-0458)",
    "- **AI-провайдеры:** BYOK через macOS Keychain (Anthropic, OpenAI, Google Gemini, DeepSeek, OpenRouter, Ollama / локальные OpenAI-совместимые серверы)",
    "- **MCP-клиент:** Изолированный Stdio и Streamable HTTP с нативным OAuth 2.1 + PKCE и SHA-256 пиннингом схем",
    "- **Песочницы:** Deny-default macOS Seatbelt, Linux Micro-VM на Apple Silicon, APFS Copy-on-Write Shadow Dry-Run и Race 2x",
    "- **Лицензия:** Бесплатное использование и открытый код по лицензии MCP Coop Source-Available & Free Use License",
    `- **Сайт:** ${SITE_URL}/ru/`,
    "- **Репозиторий:** https://github.com/MCP-COOP-ORG/mcp-coop-agentic-factory",
    "",
    "## Документация на русском",
    "",
  ];

  for (const doc of docsByLocale.ru) {
    lines.push(`- [${doc.title}](${doc.webUrl}) ([Raw MD](${doc.rawUrl})): ${doc.description}`);
  }

  lines.push(
    "",
    "## Optional",
    "",
    `- [Полная документация на русском одним файлом (ru/llms-full.txt)](${SITE_URL}/ru/llms-full.txt): Единый Markdown-файл всей русской документации.`,
    `- [English Documentation Index (llms.txt)](${SITE_URL}/llms.txt): Основной англоязычный индекс документации.`,
    `- [Complete English Documentation Bundle (llms-full.txt)](${SITE_URL}/llms-full.txt): Полная английская документация одним файлом.`,
    `- [English Website](${SITE_URL}/): Англоязычная главная страница.`,
  );

  for (const doc of docsByLocale.en) {
    lines.push(`- [${doc.title}](${doc.webUrl}) ([Raw MD](${doc.rawUrl})): ${doc.description}`);
  }

  lines.push("");
  return lines.join("\n");
}

function buildLlmsFullTxt(docs, locale) {
  const header =
    locale === "en"
      ? "# MCP COOP · Agentic Factory — Complete English Documentation\n\n"
      : "# MCP COOP · Agentic Factory — Полная документация на русском языке\n\n";

  return (
    header +
    docs
      .map((doc) => `<!-- Source: docs/${locale}/${doc.relPath} | URL: ${doc.webUrl} -->\n\n${doc.cleanRawMarkdown}`)
      .join("\n---\n\n")
  );
}

/** Generate web/public/robots.txt allowing search engines and major AI crawlers. */
function buildRobotsTxt() {
  return [
    "# Allow classic search engines and AI/LLM search crawlers",
    "User-agent: *",
    "Allow: /",
    "",
    "User-agent: GPTBot",
    "Allow: /",
    "",
    "User-agent: OAI-SearchBot",
    "Allow: /",
    "",
    "User-agent: ChatGPT-User",
    "Allow: /",
    "",
    "User-agent: ClaudeBot",
    "Allow: /",
    "",
    "User-agent: PerplexityBot",
    "Allow: /",
    "",
    "User-agent: Google-Extended",
    "Allow: /",
    "",
    "User-agent: Applebot-Extended",
    "Allow: /",
    "",
    "# Sitemaps & Machine-Readable LLM Guides",
    `Sitemap: ${SITE_URL}/sitemap-index.xml`,
    `# LLM Index: ${SITE_URL}/llms.txt`,
    "",
  ].join("\n");
}

async function main() {
  // Clean generated directories cleanly (idempotent)
  await fs.rm(STARLIGHT_DOCS_ROOT, { recursive: true, force: true });
  await fs.rm(RAW_DOCS_ROOT, { recursive: true, force: true });

  const docsByLocale = { en: [], ru: [] };

  for (const locale of LOCALES) {
    const sourceDir = path.join(DOCS_SOURCE_ROOT, locale);
    const targetDir =
      locale === "en"
        ? path.join(STARLIGHT_DOCS_ROOT, "docs")
        : path.join(STARLIGHT_DOCS_ROOT, locale, "docs");
    const rawTargetDir = path.join(RAW_DOCS_ROOT, locale);

    const files = await walkMarkdownFiles(sourceDir);

    for (let i = 0; i < files.length; i += 1) {
      const relPath = files[i];
      const rawContent = await fs.readFile(path.join(sourceDir, relPath), "utf8");
      const parsed = transformDoc(rawContent, relPath, locale, i + 1);
      docsByLocale[locale].push(parsed);

      const destPath = path.join(targetDir, relPath);
      await fs.mkdir(path.dirname(destPath), { recursive: true });
      await fs.writeFile(destPath, parsed.starlightMarkdown, "utf8");

      const rawDestPath = path.join(rawTargetDir, relPath);
      await fs.mkdir(path.dirname(rawDestPath), { recursive: true });
      await fs.writeFile(rawDestPath, parsed.cleanRawMarkdown, "utf8");
    }
  }

  // Write LLM / GEO artifacts, robots.txt, and instant section search indexes
  await fs.mkdir(path.join(PUBLIC_ROOT, "ru"), { recursive: true });
  await fs.writeFile(path.join(PUBLIC_ROOT, "llms.txt"), buildLlmsTxt(docsByLocale), "utf8");
  await fs.writeFile(path.join(PUBLIC_ROOT, "ru", "llms.txt"), buildRuLlmsTxt(docsByLocale), "utf8");
  await fs.writeFile(
    path.join(PUBLIC_ROOT, "llms-full.txt"),
    buildLlmsFullTxt(docsByLocale.en, "en"),
    "utf8",
  );
  await fs.writeFile(
    path.join(PUBLIC_ROOT, "ru", "llms-full.txt"),
    buildLlmsFullTxt(docsByLocale.ru, "ru"),
    "utf8",
  );
  await fs.writeFile(path.join(PUBLIC_ROOT, "robots.txt"), buildRobotsTxt(), "utf8");

  for (const locale of LOCALES) {
    const indexRecords = docsByLocale[locale].flatMap((doc) => doc.searchRecords);
    await fs.writeFile(
      path.join(PUBLIC_ROOT, `search-index-${locale}.json`),
      JSON.stringify(indexRecords),
      "utf8",
    );
  }

  console.log(
    `[sync-docs] Synced ${docsByLocale.en.length} EN + ${docsByLocale.ru.length} RU docs, robots.txt, search indexes, and llms.txt`,
  );
}

main().catch((err) => {
  console.error("[sync-docs] Failed:", err);
  process.exit(1);
});
