/**
 * MCP COOP — Minimal Cookieless Client Analytics
 * Sends lightweight JSON beacons to `/api/e` (Cloudflare Workers Analytics Engine).
 * Zero cookies, zero PII, silent fallback if the Worker is not deployed yet.
 */

export type AnalyticsEventName =
  | "pageview"
  | "download_dmg"
  | "copy_build_cmd"
  | "outbound_click"
  | "doc_read"
  | "doc_search"
  | "doc_search_empty"
  | "doc_code_copy"
  | "doc_mermaid_zoom";

declare global {
  interface Window {
    __mcpTrack?: (event: AnalyticsEventName, meta?: string, value?: number) => void;
    __mcpAnalyticsInit?: boolean;
  }
}

const ENDPOINT = "https://mcp-coop-analytics.mcpcoop-vitali.workers.dev/api/e";

function shouldTrack(): boolean {
  const host = window.location.hostname;
  if (host === "localhost" || host === "127.0.0.1" || host.endsWith(".local")) {
    return new URLSearchParams(window.location.search).has("debug_analytics");
  }
  return true;
}

function getLocale(): "en" | "ru" {
  const lang = document.documentElement.lang?.toLowerCase();
  if (lang === "ru" || window.location.pathname.startsWith("/ru/")) return "ru";
  return "en";
}

function getExternalReferrer(): string {
  if (!document.referrer) return "";
  try {
    const ref = new URL(document.referrer);
    if (ref.hostname === window.location.hostname) return "";
    return ref.hostname.toLowerCase();
  } catch {
    return "";
  }
}

function getUtmSource(): string {
  try {
    return (new URLSearchParams(window.location.search).get("utm_source") ?? "").trim().slice(0, 48);
  } catch {
    return "";
  }
}

export function trackEvent(event: AnalyticsEventName, meta = "", value = 0): void {
  if (!shouldTrack()) return;

  const payload = JSON.stringify({
    e: event,
    p: window.location.pathname || "/",
    l: getLocale(),
    r: getExternalReferrer(),
    u: getUtmSource(),
    m: meta.slice(0, 96),
    v: Number.isFinite(value) ? Math.round(value) : 0,
  });

  try {
    if (typeof navigator.sendBeacon === "function") {
      const blob = new Blob([payload], { type: "text/plain" });
      if (navigator.sendBeacon(ENDPOINT, blob)) return;
    }
    void fetch(ENDPOINT, {
      method: "POST",
      headers: { "Content-Type": "text/plain" },
      body: payload,
      keepalive: true,
    }).catch(() => {});
  } catch {
    // Silent fail: analytics must never disrupt UX
  }
}

function setupDocsReadTracking(): void {
  const path = window.location.pathname;
  if (!path.startsWith("/docs/") && !path.startsWith("/ru/docs/")) return;

  const startedAt = Date.now();
  let sent50 = false;
  let sent90 = false;
  let rafId = 0;

  const checkDepth = () => {
    rafId = 0;
    if (sent50 && sent90) return;
    const maxScroll = document.documentElement.scrollHeight - window.innerHeight;
    if (maxScroll <= 120) return;

    const pct = (window.scrollY / maxScroll) * 100;
    const elapsedSec = (Date.now() - startedAt) / 1000;

    if (!sent50 && pct >= 50 && elapsedSec >= 10) {
      sent50 = true;
      trackEvent("doc_read", "50%", 50);
    }
    if (!sent90 && pct >= 90 && elapsedSec >= 20) {
      sent90 = true;
      trackEvent("doc_read", "90%", 90);
      window.removeEventListener("scroll", onScroll);
    }
  };

  const onScroll = () => {
    if (rafId !== 0) return;
    rafId = window.requestAnimationFrame(checkDepth);
  };

  window.addEventListener("scroll", onScroll, { passive: true });
}

function setupClickTracking(): void {
  document.addEventListener(
    "click",
    (e) => {
      if (!(e.target instanceof Element)) return;

      const copyCmdBtn = e.target.closest<HTMLElement>("[data-copy-cmd]");
      if (copyCmdBtn) {
        trackEvent("copy_build_cmd", "quick_build");
        return;
      }

      const codeCopyBtn = e.target.closest<HTMLElement>(".expressive-code .copy button");
      if (codeCopyBtn) {
        trackEvent("doc_code_copy", window.location.pathname);
        return;
      }

      const mermaidFig = e.target.closest<HTMLElement>(".mermaid-diagram");
      if (mermaidFig) {
        trackEvent("doc_mermaid_zoom", window.location.pathname);
        return;
      }

      const link = e.target.closest<HTMLAnchorElement>("a[href]");
      if (!link) return;

      const href = link.getAttribute("href") ?? "";
      if (
        link.dataset.analytics === "download-dmg" ||
        href.endsWith(".dmg") ||
        href.includes("/download/latest") ||
        href.includes("/download/dmg")
      ) {
        trackEvent("download_dmg", link.dataset.releaseVersion || "latest");
        return;
      }

      if (href.startsWith("http://") || href.startsWith("https://")) {
        try {
          const targetUrl = new URL(href);
          if (targetUrl.hostname !== window.location.hostname) {
            const label =
              targetUrl.hostname === "github.com"
                ? `${targetUrl.hostname}${targetUrl.pathname.split("/").slice(0, 4).join("/")}`
                : targetUrl.hostname;
            trackEvent("outbound_click", label);
          }
        } catch {
          // Ignore malformed URLs
        }
      }
    },
    { passive: true },
  );
}

export function initAnalytics(): void {
  if (typeof window === "undefined" || window.__mcpAnalyticsInit) return;
  window.__mcpAnalyticsInit = true;
  window.__mcpTrack = trackEvent;

  trackEvent("pageview");
  setupClickTracking();
  setupDocsReadTracking();
}

initAnalytics();
