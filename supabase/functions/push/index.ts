// Supabase Edge Function: sends queued phone notifications through Firebase
// Cloud Messaging (free).
//
// The database queues notifications in push_outbox (see
// supabase/migrations/0005_push.sql) and calls this function right after.
// The call carries nothing: the function only sends what is already queued,
// so anyone calling it can at most make it deliver real notifications a
// little sooner. That is why it runs without a sign-in token
// ("Verify JWT" switched off).
//
// Secret to set in Supabase (Edge Functions > Secrets):
//   FIREBASE_SERVICE_ACCOUNT  the whole JSON file from Firebase console >
//                             Project settings > Service accounts >
//                             Generate new private key
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided automatically.

import { createClient } from "npm:@supabase/supabase-js@2";

type ServiceAccount = { project_id: string; client_email: string; private_key: string };
type Queued = {
  id: number;
  user_ids: string[];
  title: string;
  body: string;
  data: Record<string, unknown>;
  created_at: string;
};

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

function readServiceAccount(): ServiceAccount | null {
  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!raw) return null;
  try {
    const sa = JSON.parse(raw);
    if (sa.project_id && sa.client_email && sa.private_key) return sa;
  } catch {
    // fall through
  }
  console.error("FIREBASE_SERVICE_ACCOUNT is not the service account JSON file");
  return null;
}

const account = readServiceAccount();

// Notifications older than this are dropped instead of sent late.
const MAX_AGE_MS = 60 * 60 * 1000;

// ---------- Google sign-in for the Firebase API ----------

let cached: { token: string; expires: number } | null = null;

function base64url(bytes: Uint8Array | string): string {
  const b = typeof bytes === "string" ? new TextEncoder().encode(bytes) : bytes;
  let s = "";
  for (const c of b) s += String.fromCharCode(c);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.expires > now + 60) return cached.token;

  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const unsigned = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" })) + "." +
    base64url(JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }));
  const signature = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)),
  );

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64url(signature)}`,
    }),
  });
  if (!res.ok) throw new Error(`Google sign-in failed: ${res.status} ${await res.text()}`);
  const json = await res.json();
  cached = { token: json.access_token, expires: now + (json.expires_in ?? 3600) };
  return cached.token;
}

// ---------- sending ----------

/** Sends one notification to one phone. Returns false when the phone is gone. */
async function sendOne(sa: ServiceAccount, token: string, n: Queued): Promise<boolean> {
  const data: Record<string, string> = {};
  for (const [k, v] of Object.entries(n.data ?? {})) data[k] = String(v);

  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${await accessToken(sa)}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      message: {
        token,
        notification: { title: n.title, body: n.body },
        data,
        android: {
          priority: "high",
          notification: { sound: "default", default_vibrate_timings: true },
        },
      },
    }),
  });
  if (res.ok) return true;

  const text = await res.text();
  if (res.status === 404 || /UNREGISTERED|SENDER_ID_MISMATCH/.test(text)) return false;
  console.error(`FCM error ${res.status}: ${text.slice(0, 300)}`);
  return true;
}

async function deliver(sa: ServiceAccount, batch: Queued[]) {
  const userIds = [...new Set(batch.flatMap((n) => n.user_ids))];
  const { data: rows, error } = await supabase
    .from("push_tokens").select("token, user_id").in("user_id", userIds);
  if (error) throw error;

  const byUser = new Map<string, string[]>();
  for (const r of rows ?? []) {
    byUser.set(r.user_id, [...(byUser.get(r.user_id) ?? []), r.token]);
  }

  const jobs: { token: string; n: Queued }[] = [];
  for (const n of batch) {
    for (const u of n.user_ids) for (const token of byUser.get(u) ?? []) jobs.push({ token, n });
  }

  const gone: string[] = [];
  let sent = 0;
  for (let i = 0; i < jobs.length; i += 50) {
    const slice = jobs.slice(i, i + 50);
    const results = await Promise.all(
      slice.map(({ token, n }) => sendOne(sa, token, n).catch((e) => (console.error(e), true))),
    );
    results.forEach((ok, j) => ok ? sent++ : gone.push(slice[j].token));
  }
  if (gone.length) await supabase.from("push_tokens").delete().in("token", gone);
  return { sent, removed: gone.length };
}

Deno.serve(async () => {
  let total = 0;
  let removed = 0;
  // A few rounds, in case many notifications were queued at once.
  for (let round = 0; round < 5; round++) {
    const { data, error } = await supabase.rpc("push_take", { how_many: 100 });
    if (error) {
      console.error(error);
      return Response.json({ error: error.message }, { status: 500 });
    }
    const batch = (data ?? []) as Queued[];
    if (batch.length === 0) break;
    if (!account) {
      console.warn(`Firebase is not set up yet; dropped ${batch.length} notification(s)`);
      continue;
    }
    const fresh = batch.filter((n) => Date.now() - Date.parse(n.created_at) < MAX_AGE_MS);
    if (fresh.length === 0) continue;
    const r = await deliver(account, fresh);
    total += r.sent;
    removed += r.removed;
  }
  return Response.json({ sent: total, removed });
});
