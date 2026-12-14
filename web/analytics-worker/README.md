# MCP COOP Analytics Worker (Cloudflare Workers Analytics Engine)

Минимальный cookieless Worker внутри Cloudflare:
- `POST https://mcp-coop-analytics.mcpcoop-vitali.workers.dev/api/e` — приём клиентских событий сайта (`pageview`, `download_dmg`, `copy_build_cmd`, `outbound_click`, `doc_read`, `doc_search`, `doc_search_empty`, `doc_code_copy`, `doc_mermaid_zoom`).
- `POST https://mcp-coop-analytics.mcpcoop-vitali.workers.dev/api/feedback` — приём обратной связи из `MCP COOP.app` (валидация, rate-limit, отправка письма через Resend с `reply_to` и вложением скриншота + запись события `app_feedback` в Analytics Engine).
- `GET https://mcp-coop-analytics.mcpcoop-vitali.workers.dev/download/latest` — серверный подсчёт прямых скачиваний DMG (`download_dmg_direct`) + `302` редирект на GitHub Release.

## Деплой (2 команды)

```bash
cd web/analytics-worker
npx wrangler login
npx wrangler secret put RESEND_API_KEY
npx wrangler secret put FEEDBACK_TO_EMAIL
npx wrangler deploy
```

Датасет `mcp_coop_events` создастся автоматически при первом событии. После деплоя можно при желании заменить `dmgUrl` в `web/src/config/site.ts` на `https://mcpcoop.org/download/latest` (и при обновлении релиза менять `RELEASE_VERSION` / `RELEASE_DMG_URL` в `wrangler.jsonc`).

## Готовые SQL-запросы (Cloudflare Dashboard → Workers & Pages → Analytics Engine → SQL)

### 1. Кто приходит за последние 7 дней (страны + ОС)
```sql
SELECT
  blob4 AS country,
  blob5 AS os,
  blob3 AS locale,
  SUM(_sample_interval * double1) AS views
FROM mcp_coop_events
WHERE blob1 = 'pageview'
  AND timestamp >= NOW() - INTERVAL '7' DAY
GROUP BY country, os, locale
ORDER BY views DESC
LIMIT 30
```

### 2. Источники трафика (рефереры и UTM)
```sql
SELECT
  blob6 AS referrer,
  blob7 AS utm_source,
  SUM(_sample_interval * double1) AS views
FROM mcp_coop_events
WHERE blob1 = 'pageview'
  AND timestamp >= NOW() - INTERVAL '30' DAY
GROUP BY referrer, utm_source
ORDER BY views DESC
LIMIT 25
```

### 3. Скачивания DMG и копирование команды сборки
```sql
SELECT
  blob1 AS event,
  blob8 AS version_or_target,
  blob5 AS os,
  blob3 AS locale,
  SUM(_sample_interval * double1) AS total
FROM mcp_coop_events
WHERE blob1 IN ('download_dmg', 'download_dmg_direct', 'copy_build_cmd', 'outbound_click')
  AND timestamp >= NOW() - INTERVAL '30' DAY
GROUP BY event, version_or_target, os, locale
ORDER BY total DESC
```

### 4. Какие страницы документации читают и дочитывают
```sql
SELECT
  blob2 AS path,
  blob3 AS locale,
  SUM(CASE WHEN blob1 = 'pageview' THEN _sample_interval * double1 ELSE 0 END) AS views,
  SUM(CASE WHEN blob1 = 'doc_read' AND double2 = 50 THEN _sample_interval * double1 ELSE 0 END) AS read_50pct,
  SUM(CASE WHEN blob1 = 'doc_read' AND double2 = 90 THEN _sample_interval * double1 ELSE 0 END) AS read_90pct
FROM mcp_coop_events
WHERE blob2 LIKE '%/docs/%'
  AND timestamp >= NOW() - INTERVAL '30' DAY
GROUP BY path, locale
ORDER BY views DESC
LIMIT 30
```

### 5. Что ищут в документации (и где 0 результатов)
```sql
SELECT
  blob1 AS event,
  blob8 AS query,
  blob3 AS locale,
  SUM(_sample_interval * double1) AS searches
FROM mcp_coop_events
WHERE blob1 IN ('doc_search', 'doc_search_empty')
  AND timestamp >= NOW() - INTERVAL '30' DAY
GROUP BY event, query, locale
ORDER BY searches DESC
LIMIT 30
```

### 6. Отзывы из приложения по версиям и категориям
```sql
SELECT
  blob8 AS app_version,
  blob2 AS category,
  blob3 AS locale,
  blob4 AS country,
  SUM(_sample_interval * double1) AS total,
  SUM(_sample_interval * double2) AS with_screenshot
FROM mcp_coop_events
WHERE blob1 = 'app_feedback'
  AND timestamp >= NOW() - INTERVAL '90' DAY
GROUP BY app_version, category, locale, country
ORDER BY app_version DESC, total DESC
LIMIT 50
```
