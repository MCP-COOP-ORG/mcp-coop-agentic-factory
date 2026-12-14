/**
 * MCP COOP — Beta Feedback Proxy (Resend + Cloudflare Workers Analytics Engine)
 *
 * Route:
 *   POST /api/feedback -> Validates payload + optional screenshot, applies IP rate limit,
 *                         sends email via Resend API, and logs `app_feedback` to Analytics Engine.
 */

export interface AnalyticsEngineDataPoint {
  blobs?: string[];
  doubles?: number[];
  indexes?: string[];
}

export interface AnalyticsEngineDataset {
  writeDataPoint(event?: AnalyticsEngineDataPoint): void;
}

export interface FeedbackEnv {
  ANALYTICS: AnalyticsEngineDataset;
  RESEND_API_KEY?: string;
  FEEDBACK_TO_EMAIL?: string;
  FEEDBACK_FROM_EMAIL?: string;
}

interface DiagnosticsInput {
  appVersion?: unknown;
  buildNumber?: unknown;
  osVersion?: unknown;
  architecture?: unknown;
  locale?: unknown;
  theme?: unknown;
}

interface ScreenshotInput {
  filename?: unknown;
  mimeType?: unknown;
  base64Data?: unknown;
}

interface FeedbackRequestBody {
  category?: unknown;
  message?: unknown;
  contact?: unknown;
  diagnostics?: unknown;
  screenshot?: unknown;
}

type FeedbackCategory = "bug" | "feature" | "ux";

interface NormalizedDiagnostics {
  appVersion: string;
  buildNumber: string;
  osVersion: string;
  architecture: string;
  locale: "en" | "ru";
  theme: string;
}

interface NormalizedScreenshot {
  filename: string;
  mimeType: string;
  base64Data: string;
}

interface NormalizedFeedback {
  category: FeedbackCategory;
  message: string;
  contact: string;
  diagnostics: NormalizedDiagnostics | null;
  screenshot: NormalizedScreenshot | null;
}

type ValidationResult<T> =
  | { ok: true; data: T }
  | { ok: false; error: string; status: number };

const LIMITS = {
  maxBodyBytes: 4_718_592, // 4.5 MB (base64 overhead for <= 3 MB image + JSON)
  maxMessageLen: 4_000,
  maxContactLen: 200,
  maxScreenshotBytes: 3_145_728, // 3 MB decoded
  rateLimitWindowSeconds: 600,
  rateLimitMaxRequests: 8,
} as const;

const ALLOWED_MIME_TYPES = new Set(["image/png", "image/jpeg", "image/webp"]);
const REQUIRED_APP_CLIENT = "mcp-coop-macos";
const DEFAULT_FROM_EMAIL = "MCP COOP Feedback <feedback@mcpcoop.org>";
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const BASE64_PATTERN = /^[A-Za-z0-9+/]+={0,2}$/;

const CATEGORY_LABELS: Record<FeedbackCategory, string> = {
  bug: "BUG",
  feature: "FEATURE",
  ux: "UX / OTHER",
};

export function clampStr(value: unknown, maxLen: number, fallback = ""): string {
  if (typeof value !== "string") return fallback;
  const trimmed = value.trim();
  return trimmed.length > maxLen ? trimmed.slice(0, maxLen) : trimmed;
}

function jsonResponse(body: Record<string, unknown>, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

function escapeHtml(text: string): string {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

function sanitizeFilename(raw: unknown): string {
  const cleaned = clampStr(raw, 80, "screenshot.png").replaceAll(/[^A-Za-z0-9._-]/g, "_");
  return cleaned.length > 0 ? cleaned : "screenshot.png";
}

function decodedBase64ByteLength(base64: string): number {
  const padding = base64.endsWith("==") ? 2 : base64.endsWith("=") ? 1 : 0;
  return Math.floor((base64.length * 3) / 4) - padding;
}

function normalizeDiagnostics(raw: unknown): NormalizedDiagnostics | null {
  if (!raw || typeof raw !== "object") return null;
  const diag = raw as DiagnosticsInput;
  return {
    appVersion: clampStr(diag.appVersion, 32, "unknown"),
    buildNumber: clampStr(diag.buildNumber, 16, "0"),
    osVersion: clampStr(diag.osVersion, 64, "macOS"),
    architecture: clampStr(diag.architecture, 16, "arm64"),
    locale: diag.locale === "ru" ? "ru" : "en",
    theme: clampStr(diag.theme, 32, "system"),
  };
}

function normalizeScreenshot(raw: unknown): ValidationResult<NormalizedScreenshot | null> {
  if (!raw || typeof raw !== "object") {
    return { ok: true, data: null };
  }
  const shot = raw as ScreenshotInput;
  const mimeType = clampStr(shot.mimeType, 32).toLowerCase();
  if (!ALLOWED_MIME_TYPES.has(mimeType)) {
    return { ok: false, error: "unsupported_image_format", status: 400 };
  }
  if (typeof shot.base64Data !== "string" || shot.base64Data.length === 0) {
    return { ok: false, error: "invalid_screenshot", status: 400 };
  }
  const compact = shot.base64Data.replaceAll(/\s+/g, "");
  if (!BASE64_PATTERN.test(compact)) {
    return { ok: false, error: "invalid_screenshot_encoding", status: 400 };
  }
  if (decodedBase64ByteLength(compact) > LIMITS.maxScreenshotBytes) {
    return { ok: false, error: "screenshot_too_large", status: 413 };
  }
  return {
    ok: true,
    data: {
      filename: sanitizeFilename(shot.filename),
      mimeType,
      base64Data: compact,
    },
  };
}

function normalizePayload(raw: FeedbackRequestBody): ValidationResult<NormalizedFeedback> {
  const category = clampStr(raw.category, 16).toLowerCase();
  if (!Object.hasOwn(CATEGORY_LABELS, category)) {
    return { ok: false, error: "invalid_category", status: 400 };
  }

  const message = clampStr(raw.message, LIMITS.maxMessageLen + 1);
  if (message.length === 0) {
    return { ok: false, error: "empty_message", status: 400 };
  }
  if (message.length > LIMITS.maxMessageLen) {
    return { ok: false, error: "message_too_long", status: 400 };
  }

  const screenshotResult = normalizeScreenshot(raw.screenshot);
  if (!screenshotResult.ok) {
    return screenshotResult;
  }

  return {
    ok: true,
    data: {
      category: category as FeedbackCategory,
      message,
      contact: clampStr(raw.contact, LIMITS.maxContactLen),
      diagnostics: normalizeDiagnostics(raw.diagnostics),
      screenshot: screenshotResult.data,
    },
  };
}

async function isRateLimited(request: Request): Promise<boolean> {
  const ip = request.headers.get("cf-connecting-ip") ?? "unknown";
  const cache = (caches as unknown as { default: Cache }).default;
  const cacheKey = new Request(`https://rate-limit.internal/feedback/${encodeURIComponent(ip)}`);
  const cached = await cache.match(cacheKey);
  const currentCount = cached ? Number(await cached.text()) || 0 : 0;
  if (currentCount >= LIMITS.rateLimitMaxRequests) {
    return true;
  }
  await cache.put(
    cacheKey,
    new Response(String(currentCount + 1), {
      headers: { "Cache-Control": `public, max-age=${LIMITS.rateLimitWindowSeconds}` },
    })
  );
  return false;
}

function buildResendEmailBody(
  feedback: NormalizedFeedback,
  fromEmail: string,
  toEmail: string,
  country: string
): Record<string, unknown> {
  const version = feedback.diagnostics?.appVersion ?? "unknown";
  const tag = CATEGORY_LABELS[feedback.category];
  const snippet = feedback.message.replaceAll(/\s+/g, " ").slice(0, 56);
  const subject = `[MCP COOP Feedback][${tag}] v${version} — ${snippet}`;

  const diagRows: Array<[string, string]> = feedback.diagnostics
    ? [
        ["App Version", `${feedback.diagnostics.appVersion} (${feedback.diagnostics.buildNumber})`],
        ["macOS", feedback.diagnostics.osVersion],
        ["Architecture", feedback.diagnostics.architecture],
        ["Locale / Theme", `${feedback.diagnostics.locale} / ${feedback.diagnostics.theme}`],
        ["Country", country],
      ]
    : [
        ["Diagnostics", "Not attached by user"],
        ["Country", country],
      ];

  const textLines = [
    `Category: ${tag}`,
    `Contact: ${feedback.contact || "Anonymous"}`,
    `Screenshot: ${feedback.screenshot ? feedback.screenshot.filename : "None"}`,
    "",
    "Message:",
    feedback.message,
    "",
    "---",
    ...diagRows.map(([k, v]) => `${k}: ${v}`),
  ];

  const htmlDiagRows = diagRows
    .map(
      ([k, v]) =>
        `<tr><td style="padding:4px 12px 4px 0;color:#64748b;font-weight:600;">${escapeHtml(k)}</td><td style="padding:4px 0;color:#0f172a;font-family:monospace;">${escapeHtml(v)}</td></tr>`
    )
    .join("");

  const html = `
<div style="font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;max-width:640px;color:#0f172a;line-height:1.5;">
  <h2 style="margin:0 0 12px;font-size:18px;">MCP COOP Feedback — ${escapeHtml(tag)}</h2>
  <p style="margin:0 0 12px;color:#475569;font-size:14px;">
    <strong>Contact:</strong> ${escapeHtml(feedback.contact || "Anonymous")}<br/>
    <strong>Screenshot:</strong> ${escapeHtml(feedback.screenshot ? feedback.screenshot.filename : "None")}
  </p>
  <div style="background:#f8fafc;border:1px solid #e2e8f0;border-radius:8px;padding:14px 16px;white-space:pre-wrap;font-size:14px;margin-bottom:16px;">${escapeHtml(feedback.message)}</div>
  <table style="border-collapse:collapse;font-size:13px;">${htmlDiagRows}</table>
</div>`.trim();

  const payload: Record<string, unknown> = {
    from: fromEmail,
    to: [toEmail],
    subject,
    text: textLines.join("\n"),
    html,
  };

  if (EMAIL_PATTERN.test(feedback.contact)) {
    payload.reply_to = feedback.contact;
  }

  if (feedback.screenshot) {
    payload.attachments = [
      {
        filename: feedback.screenshot.filename,
        content: feedback.screenshot.base64Data,
      },
    ];
  }

  return payload;
}

async function sendResendEmail(
  apiKey: string,
  emailBody: Record<string, unknown>
): Promise<boolean> {
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(emailBody),
  });
  if (!response.ok) {
    console.error(JSON.stringify({ event: "feedback_resend_failed", status: response.status }));
    return false;
  }
  return true;
}

function recordFeedbackAnalytics(
  env: FeedbackEnv,
  feedback: NormalizedFeedback,
  country: string,
  os: string
): void {
  const appVersion = feedback.diagnostics?.appVersion ?? "unknown";
  const locale = feedback.diagnostics?.locale ?? "en";
  const architecture = feedback.diagnostics?.architecture ?? "unknown";

  env.ANALYTICS.writeDataPoint({
    blobs: [
      "app_feedback",
      feedback.category,
      locale,
      country,
      os,
      "app",
      architecture,
      appVersion,
    ],
    doubles: [1, feedback.screenshot ? 1 : 0],
    indexes: ["app_feedback"],
  });

  console.log(
    JSON.stringify({
      event: "app_feedback_sent",
      category: feedback.category,
      appVersion,
      hasScreenshot: Boolean(feedback.screenshot),
      country,
    })
  );
}

export async function handleFeedbackRequest(
  request: Request,
  env: FeedbackEnv,
  country: string,
  os: string
): Promise<Response> {
  if (request.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  if (request.headers.get("x-app-client") !== REQUIRED_APP_CLIENT) {
    return jsonResponse({ error: "forbidden_client" }, 403);
  }

  if (!env.RESEND_API_KEY || !env.FEEDBACK_TO_EMAIL) {
    console.error(JSON.stringify({ event: "feedback_misconfigured" }));
    return jsonResponse({ error: "service_unconfigured" }, 503);
  }

  const contentLength = Number(request.headers.get("content-length") ?? "0");
  if (Number.isFinite(contentLength) && contentLength > LIMITS.maxBodyBytes) {
    return jsonResponse({ error: "payload_too_large" }, 413);
  }

  if (await isRateLimited(request)) {
    return jsonResponse({ error: "rate_limited" }, 429);
  }

  const rawText = await request.text();
  if (new TextEncoder().encode(rawText).byteLength > LIMITS.maxBodyBytes) {
    return jsonResponse({ error: "payload_too_large" }, 413);
  }

  let rawBody: FeedbackRequestBody;
  try {
    rawBody = JSON.parse(rawText) as FeedbackRequestBody;
  } catch {
    return jsonResponse({ error: "invalid_json" }, 400);
  }

  const normalized = normalizePayload(rawBody);
  if (!normalized.ok) {
    return jsonResponse({ error: normalized.error }, normalized.status);
  }

  const feedback = normalized.data;
  const emailBody = buildResendEmailBody(
    feedback,
    env.FEEDBACK_FROM_EMAIL ?? DEFAULT_FROM_EMAIL,
    env.FEEDBACK_TO_EMAIL,
    country
  );

  const delivered = await sendResendEmail(env.RESEND_API_KEY, emailBody);
  if (!delivered) {
    return jsonResponse({ error: "upstream_email_failed" }, 502);
  }

  recordFeedbackAnalytics(env, feedback, country, os);
  return jsonResponse({ ok: true }, 200);
}
