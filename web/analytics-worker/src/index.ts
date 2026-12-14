/**
 * MCP COOP — Minimal Privacy-First Analytics & Download Redirect Worker
 *
 * Routes:
 *   POST /api/e            -> Records client events to Cloudflare Workers Analytics Engine
 *   POST /api/feedback     -> In-app feedback proxy (Resend + Analytics Engine)
 *   GET  /download/latest  -> Records direct DMG download and 302-redirects to GitHub Release
 *   GET  /download/dmg     -> Alias for /download/latest
 *
 * Dataset schema (`mcp_coop_events`):
 *   blob1: event          (pageview | download_dmg | download_dmg_direct | copy_build_cmd |
 *                          outbound_click | doc_read | doc_search | doc_search_empty |
 *                          doc_code_copy | doc_mermaid_zoom)
 *   blob2: path           (e.g. "/", "/ru/", "/docs/01-workspace/conveyor-chat/")
 *   blob3: locale         ("en" | "ru")
 *   blob4: country        (ISO 3166-1 alpha-2 from Cloudflare edge, e.g. "US", "DE", "RU")
 *   blob5: os             ("macOS" | "iOS" | "Windows" | "Linux" | "Android" | "other")
 *   blob6: referrer_host  (hostname only, or "direct")
 *   blob7: utm_source     (or "")
 *   blob8: meta           (release version, outbound host, search query, doc section, etc.)
 *   double1: count        (always 1)
 *   double2: value        (scroll depth %, search results count, or active seconds)
 *   index1: event         (sampling key)
 */

import { type AnalyticsEngineDataset, clampStr, handleFeedbackRequest } from "./feedback";

interface Env {
  ANALYTICS: AnalyticsEngineDataset;
  ALLOWED_ORIGIN: string;
  RELEASE_VERSION: string;
  RELEASE_DMG_URL: string;
  RESEND_API_KEY?: string;
  FEEDBACK_TO_EMAIL?: string;
  FEEDBACK_FROM_EMAIL?: string;
}

interface ClientEventPayload {
  e?: unknown;
  p?: unknown;
  l?: unknown;
  r?: unknown;
  u?: unknown;
  m?: unknown;
  v?: unknown;
}

const ALLOWED_EVENTS = new Set([
  "pageview",
  "download_dmg",
  "copy_build_cmd",
  "outbound_click",
  "doc_read",
  "doc_search",
  "doc_search_empty",
  "doc_code_copy",
  "doc_mermaid_zoom",
]);

function clampNum(value: unknown): number {
  if (typeof value !== "number" || !Number.isFinite(value)) return 0;
  return Math.max(0, Math.min(value, 1_000_000));
}

function detectOS(ua: string): string {
  if (/iPhone|iPad|iPod/i.test(ua)) return "iOS";
  if (/Android/i.test(ua)) return "Android";
  if (/Macintosh|Mac OS X/i.test(ua)) return "macOS";
  if (/Windows/i.test(ua)) return "Windows";
  if (/Linux/i.test(ua)) return "Linux";
  return "other";
}

function extractHost(rawUrl: string | null | undefined): string {
  if (!rawUrl) return "direct";
  try {
    const host = new URL(rawUrl).hostname.toLowerCase();
    return host || "direct";
  } catch {
    return clampStr(rawUrl, 64, "direct").toLowerCase();
  }
}

function getCountry(request: Request): string {
  const cf = (request as Request & { cf?: { country?: string } }).cf;
  return clampStr(cf?.country ?? request.headers.get("cf-ipcountry"), 8, "XX");
}

function isAllowedOrigin(request: Request, allowedOrigin: string): boolean {
  const origin = request.headers.get("origin");
  if (!origin) return true; // same-origin sendBeacon or non-browser client
  if (origin === allowedOrigin) return true;
  if (origin.startsWith("http://localhost:") || origin.startsWith("http://127.0.0.1:")) return true;
  return false;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const ua = request.headers.get("user-agent") ?? "";
    const os = detectOS(ua);
    const country = getCountry(request);

    // 1. In-app feedback proxy (Resend + Analytics Engine)
    if (url.pathname === "/api/feedback") {
      return handleFeedbackRequest(request, env, country, os);
    }

    // 2. Direct DMG download redirect + server-side counting
    if (request.method === "GET" && (url.pathname === "/download/latest" || url.pathname === "/download/dmg")) {
      const refHost = extractHost(request.headers.get("referer"));
      const utmSource = clampStr(url.searchParams.get("utm_source"), 48);
      const locale = clampStr(url.searchParams.get("lang"), 8, "en");

      env.ANALYTICS.writeDataPoint({
        blobs: [
          "download_dmg_direct",
          url.pathname,
          locale,
          country,
          os,
          refHost,
          utmSource,
          env.RELEASE_VERSION,
        ],
        doubles: [1, 0],
        indexes: ["download_dmg_direct"],
      });

      return new Response(null, {
        status: 302,
        headers: {
          Location: env.RELEASE_DMG_URL,
          "Cache-Control": "no-store",
        },
      });
    }

    // 3. Client event ingestion endpoint
    if (url.pathname === "/api/e") {
      if (request.method === "OPTIONS") {
        return new Response(null, {
          status: 204,
          headers: {
            "Access-Control-Allow-Origin": env.ALLOWED_ORIGIN,
            "Access-Control-Allow-Methods": "POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type",
            "Access-Control-Max-Age": "86400",
          },
        });
      }

      if (request.method !== "POST") {
        return new Response("Method Not Allowed", { status: 405 });
      }

      if (!isAllowedOrigin(request, env.ALLOWED_ORIGIN)) {
        return new Response("Forbidden", { status: 403 });
      }

      const contentLength = Number(request.headers.get("content-length") ?? "0");
      if (contentLength > 2048) {
        return new Response("Payload Too Large", { status: 413 });
      }

      let body: ClientEventPayload;
      try {
        body = (await request.json()) as ClientEventPayload;
      } catch {
        return new Response("Bad Request", { status: 400 });
      }

      const event = clampStr(body.e, 32);
      if (!ALLOWED_EVENTS.has(event)) {
        return new Response("Unsupported Event", { status: 400 });
      }

      const path = clampStr(body.p, 160, "/");
      const locale = body.l === "ru" ? "ru" : "en";
      const refHost = extractHost(clampStr(body.r, 256));
      const utmSource = clampStr(body.u, 48);
      const meta = clampStr(body.m, 96);
      const value = clampNum(body.v);

      env.ANALYTICS.writeDataPoint({
        blobs: [event, path, locale, country, os, refHost, utmSource, meta],
        doubles: [1, value],
        indexes: [event],
      });

      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": env.ALLOWED_ORIGIN,
          "Cache-Control": "no-store",
        },
      });
    }

    return new Response("Not Found", { status: 404 });
  },
};
