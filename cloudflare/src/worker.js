/**
 * Жора Диагност — Cloudflare Worker (Workers Static Assets + Security Headers + Supabase Keep-Alive Cron).
 *
 * Функции:
 * 1. Раздаёт статический Flutter Web билд через `env.ASSETS` с жёсткими HTTP-заголовками безопасности
 *    (HSTS, CSP, X-Frame-Options, X-Content-Type-Options, Referrer-Policy).
 * 2. Предоставляет `/api/health` для проверки состояния Worker и доступности Supabase.
 * 3. По расписанию Cron (`0 8 *\/3 * *`) выполняет лёгкий read-only запрос к `app_status`,
 *    чтобы бесплатный проект Supabase не уходил в паузу за неактивность.
 */

const SECURITY_HEADERS = {
  'Strict-Transport-Security': 'max-age=63072000; includeSubDomains; preload',
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'Permissions-Policy': 'geolocation=(), microphone=(), camera=(), usb=()',
  'X-Robots-Tag': 'noindex, nofollow',
  'Content-Security-Policy': [
    "default-src 'self' blob: data:",
    "script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' blob:",
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self' data: blob:",
    "connect-src 'self' https://*.supabase.co wss://*.supabase.co blob: data:",
    "worker-src 'self' blob:",
    "frame-ancestors 'none'",
    "base-uri 'self'",
  ].join('; '),
};

async function pingSupabase(env) {
  const baseUrl = (env.SUPABASE_URL || '').replace(/\/+$/, '');
  const apiKey = env.SUPABASE_PUBLISHABLE_KEY || '';
  if (!baseUrl || !apiKey) {
    return { ok: false, reason: 'missing_supabase_vars' };
  }

  const startedAt = Date.now();
  const resp = await fetch(
    `${baseUrl}/rest/v1/app_status?select=id,min_version,maintenance_mode&limit=1`,
    {
      method: 'GET',
      headers: {
        apikey: apiKey,
        Accept: 'application/json',
      },
    },
  );
  const latencyMs = Date.now() - startedAt;
  return {
    ok: resp.ok,
    status: resp.status,
    latencyMs,
  };
}

function withSecurityHeaders(response) {
  const headers = new Headers(response.headers);
  for (const [key, value] of Object.entries(SECURITY_HEADERS)) {
    headers.set(key, value);
  }
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);

    if (url.pathname === '/api/health') {
      try {
        const db = await pingSupabase(env);
        return withSecurityHeaders(
          new Response(
            JSON.stringify({
              service: 'zhora-diagnost-edge',
              ok: true,
              supabase: db,
              timestamp: new Date().toISOString(),
            }),
            {
              status: 200,
              headers: {
                'Content-Type': 'application/json; charset=utf-8',
                'Cache-Control': 'no-store',
              },
            },
          ),
        );
      } catch (err) {
        console.error(JSON.stringify({ event: 'health_check_error', error: String(err) }));
        return withSecurityHeaders(
          new Response(
            JSON.stringify({ service: 'zhora-diagnost-edge', ok: true, supabase: { ok: false } }),
            {
              status: 200,
              headers: {
                'Content-Type': 'application/json; charset=utf-8',
                'Cache-Control': 'no-store',
              },
            },
          ),
        );
      }
    }

    if (!env.ASSETS) {
      return withSecurityHeaders(
        new Response('Static assets binding (ASSETS) is not configured.', { status: 503 }),
      );
    }

    const assetResponse = await env.ASSETS.fetch(request);
    return withSecurityHeaders(assetResponse);
  },

  async scheduled(controller, env, ctx) {
    ctx.waitUntil(
      (async () => {
        try {
          const result = await pingSupabase(env);
          console.log(
            JSON.stringify({
              event: 'supabase_keepalive',
              cron: controller.cron,
              ...result,
            }),
          );
        } catch (err) {
          console.error(
            JSON.stringify({
              event: 'supabase_keepalive_failed',
              cron: controller.cron,
              error: String(err),
            }),
          );
        }
      })(),
    );
  },
};
