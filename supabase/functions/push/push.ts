/**
 * The push Edge Function: the database hands it pushes (see private.push in the migration), it sends each to every phone of its
 * recipient through Firebase Cloud Messaging's HTTP v1 API, and forgets the phones FCM says are gone. Only web-standard APIs, with
 * everything it reaches given in [Env], so a test runs it against a fake FCM.
 */

export type Env = {
  /** PUSH_SECRET: the shared secret the database sends in `x-push-secret`. Unset or empty refuses every call. */
  secret?: string;
  /** SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY, which Supabase gives every function: tokens are read and removed with the service role. */
  supabaseUrl: string;
  serviceKey: string;
  /** FCM_SERVICE_ACCOUNT: the Firebase service account's JSON key, kept as a function secret. */
  serviceAccount?: string;
  /** FCM_URL: where FCM's API is; a test points it at a fake. */
  fcmUrl: string;
};

type ServiceAccount = { project_id: string; client_email: string; private_key: string; token_uri: string };

const TYPES = new Set(["friend_request", "friend_accepted", "challenge_invite", "challenge_joined", "challenge_ended"]);
const KEYS = ["user", "challenge", "mine", "place", "of"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const MAX_PUSHES = 100;

/** A display name as data: control and format characters dropped (they could reorder or hide the sentence around it), at most 40 characters. */
export function cleanName(name: unknown): string | null {
  if (typeof name !== "string") return null;
  const kept = [...name.replace(/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/gu, "")].slice(0, 40).join("").trim();
  return kept.length > 0 ? kept : null;
}

/** One push as FCM data (every value a string), or null when it is not one the database makes. */
export function data(push: unknown): Record<string, string> | null {
  if (typeof push !== "object" || push === null) return null;
  const p = push as Record<string, unknown>;
  const to = p.to, type = p.type, name = cleanName(p.name);
  if (typeof to !== "string" || !UUID.test(to) || typeof type !== "string" || !TYPES.has(type) || name === null) return null;
  const out: Record<string, string> = { to, type, name };
  for (const k of KEYS) {
    const v = p[k];
    if (typeof v === "string" && UUID.test(v)) out[k] = v;
    else if (typeof v === "boolean" || (typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= 1000)) out[k] = String(v);
  }
  return out;
}

/** Whether two strings are equal, in time that does not depend on where they differ. */
export async function sameSecret(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [x, y] = await Promise.all([crypto.subtle.digest("SHA-256", enc.encode(a)), crypto.subtle.digest("SHA-256", enc.encode(b))]);
  const u = new Uint8Array(x), v = new Uint8Array(y);
  let diff = 0;
  for (let i = 0; i < u.length; i++) diff |= u[i] ^ v[i];
  return diff === 0;
}

const b64url = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlText = (s: string) => b64url(new TextEncoder().encode(s));

/** An OAuth access token for FCM, from the service account's key (Google's JWT bearer grant). */
export async function accessToken(sa: ServiceAccount, fetcher: typeof fetch): Promise<string> {
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const unsigned = b64urlText(JSON.stringify({ alg: "RS256", typ: "JWT" })) + "." + b64urlText(JSON.stringify({
    iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: sa.token_uri, iat: now, exp: now + 3600,
  }));
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)));
  const r = await fetcher(sa.token_uri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${unsigned}.${b64url(sig)}` }),
  });
  if (!r.ok) throw new Error(`token: HTTP ${r.status}`);
  return (await r.json()).access_token;
}

/** Whether FCM's answer means the token will never work again: the app was removed, or the token belongs to another project. */
async function gone(r: Response): Promise<boolean> {
  if (r.status === 404) return true;
  if (r.status !== 400 && r.status !== 403) return false;
  const body = await r.json().catch(() => null);
  const codes = (body?.error?.details ?? []).map((d: { errorCode?: string }) => d?.errorCode);
  return codes.includes("UNREGISTERED") || codes.includes("SENDER_ID_MISMATCH");
}

const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export async function handle(req: Request, env: Env, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method !== "POST") return json(405, { error: "method" });
  if (!env.secret || !(await sameSecret(req.headers.get("x-push-secret") ?? "", env.secret))) return json(401, { error: "secret" });
  if (!env.serviceAccount) return json(503, { error: "no service account" });
  const sa: ServiceAccount = JSON.parse(env.serviceAccount);

  const body = await req.json().catch(() => null);
  const pushes = (Array.isArray(body?.pushes) ? body.pushes.slice(0, MAX_PUSHES) : []).map(data).filter((d: unknown) => d !== null) as Record<string, string>[];
  if (pushes.length === 0) return json(200, { sent: 0, gone: 0, failed: 0 });

  const db = { apikey: env.serviceKey, Authorization: `Bearer ${env.serviceKey}` };
  const users = [...new Set(pushes.map((p) => p.to))];
  const r = await fetcher(`${env.supabaseUrl}/rest/v1/push_tokens?select=token,user_id&user_id=in.(${users.join(",")})`, { headers: db });
  if (!r.ok) return json(502, { error: `tokens: HTTP ${r.status}` });
  const tokens: { token: string; user_id: string }[] = await r.json();
  if (tokens.length === 0) return json(200, { sent: 0, gone: 0, failed: 0 });

  const auth = await accessToken(sa, fetcher);
  const sends = pushes.flatMap((p) => tokens.filter((t) => t.user_id === p.to).map((t) => ({ token: t.token, data: p })));
  const results = await Promise.all(sends.map(async (s) => {
    const r = await fetcher(`${env.fcmUrl}/v1/projects/${encodeURIComponent(sa.project_id)}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${auth}`, "Content-Type": "application/json" },
      body: JSON.stringify({ message: { token: s.token, data: s.data, android: { priority: "HIGH", ttl: "86400s" } } }),
    }).catch(() => null);
    if (r === null) return "failed";
    if (r.ok) return "sent";
    return (await gone(r)) ? s.token : "failed";
  }));

  const dead = [...new Set(results.filter((x) => x !== "sent" && x !== "failed"))];
  if (dead.length > 0) {
    await fetcher(`${env.supabaseUrl}/rest/v1/push_tokens?token=in.(${dead.map((t) => `"${t}"`).join(",")})`, { method: "DELETE", headers: db });
  }
  return json(200, { sent: results.filter((x) => x === "sent").length, gone: dead.length, failed: results.filter((x) => x === "failed").length });
}
