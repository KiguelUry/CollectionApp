/// <reference path="../deno.d.ts" />
// Relais Discogs pour Flutter Web (le Worker Cloudflare est bridé par Discogs).
// Déployer : supabase functions deploy discogs-api --no-verify-jwt
// Secret : DISCOGS_TOKEN
//
// GET ?url=https://api.discogs.com/…  → réservé aux utilisateurs connectés.
// GET ?diag=1                          → quota vu par Discogs, sans donnée.

const corsHeaders: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, accept",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

/** Chemins utilisés par l'app ; rien d'autre ne sort avec le jeton. */
const ALLOWED_PATHS = [
  /^\/database\/search$/,
  /^\/releases\/\d+$/,
  /^\/masters\/\d+(\/versions)?$/,
  /^\/artists\/\d+\/releases$/,
  /^\/marketplace\/stats\/\d+$/,
  /^\/users\/[^/]+\/collection\/folders\/0\/releases$/,
];

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
    },
  });
}

async function isSignedIn(req: Request): Promise<boolean> {
  const authorization = req.headers.get("Authorization");
  const base = Deno.env.get("SUPABASE_URL");
  // La clé publique envoyée par l'app (nouveau ou ancien format) ; c'est le
  // jeton de session ci-dessus qui prouve la connexion.
  const anon = req.headers.get("apikey") ?? Deno.env.get("SUPABASE_ANON_KEY");
  if (!authorization || !base || !anon) return false;
  const res = await fetch(`${base}/auth/v1/user`, {
    headers: { Authorization: authorization, apikey: anon },
  });
  await res.body?.cancel();
  return res.ok;
}

function callDiscogs(target: URL): Promise<Response> {
  const token = (Deno.env.get("DISCOGS_TOKEN") ?? "").trim();
  return fetch(target, {
    headers: {
      Accept: "application/json",
      "User-Agent": "Paloma/1.3 +https://github.com/KiguelUry/CollectionApp",
      ...(token ? { Authorization: `Discogs token=${token}` } : {}),
    },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (req.method !== "GET") return json({ error: "method_not_allowed" }, 405);

  const params = new URL(req.url).searchParams;

  if (params.get("diag") === "1") {
    const res = await callDiscogs(
      new URL("https://api.discogs.com/releases/249504"),
    );
    await res.body?.cancel();
    return json({
      status: res.status,
      limit: res.headers.get("x-discogs-ratelimit"),
      remaining: res.headers.get("x-discogs-ratelimit-remaining"),
      used: res.headers.get("x-discogs-ratelimit-used"),
    }, 200);
  }

  let target: URL;
  try {
    target = new URL(params.get("url") ?? "");
  } catch (_) {
    return json({ error: "invalid_url" }, 400);
  }
  if (
    target.protocol !== "https:" ||
    target.hostname !== "api.discogs.com" ||
    !ALLOWED_PATHS.some((path) => path.test(target.pathname))
  ) {
    return json({ error: "forbidden_target" }, 403);
  }
  if (!(await isSignedIn(req))) return json({ error: "unauthorized" }, 401);
  target.searchParams.delete("token");

  const upstream = await callDiscogs(target);
  return new Response(await upstream.arrayBuffer(), {
    status: upstream.status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      "Cache-Control": upstream.status === 200
        ? "private, max-age=600"
        : "no-store",
    },
  });
});
