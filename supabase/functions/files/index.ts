// Supabase Edge Function: hands out short-lived links for uploading and
// downloading files (class recordings, PDF notes, recitation recordings)
// stored in Cloudflare R2.
//
// The app calls it with the signed-in user's token:
//   POST /functions/v1/files  { "action": "upload" | "download", "key": "...", "contentType": "audio/mp4" }
// and gets back { "url": "https://...r2.cloudflarestorage.com/..." }.
//
// Secrets to set in Supabase (Edge Functions > Secrets):
//   R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET
//
// Who may upload where:
//   lessons/...            teachers and office (recordings and notes)
//   submissions/<uid>/...  that student only (their own recitation)
// Anyone signed in with a profile may download.

import { createClient } from "npm:@supabase/supabase-js@2";
import { AwsClient } from "npm:aws4fetch@1";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

// Until the four R2 secrets are set, the function answers with a clear
// "file storage is not set up yet" instead of crashing on start-up.
const r2Ready = ["R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "R2_BUCKET"]
  .every((name) => !!Deno.env.get(name));
const r2 = r2Ready
  ? new AwsClient({
    accessKeyId: Deno.env.get("R2_ACCESS_KEY_ID")!,
    secretAccessKey: Deno.env.get("R2_SECRET_ACCESS_KEY")!,
    service: "s3",
    region: "auto",
  })
  : null;
const endpoint =
  `https://${Deno.env.get("R2_ACCOUNT_ID")}.r2.cloudflarestorage.com/${Deno.env.get("R2_BUCKET")}`;

const SAFE_KEY = /^(lessons|submissions)\/[A-Za-z0-9._\/-]{1,200}$/;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("SUPABASE_PUBLISHABLE_KEY")!,
    { global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } },
  );
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return json({ error: "not signed in" }, 401);

  const { data: profile } = await supabase
    .from("profiles").select("role").eq("id", user.id).maybeSingle();
  if (!profile) return json({ error: "no profile" }, 403);

  let body: { action?: string; key?: string; contentType?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad request" }, 400);
  }
  const key = body.key ?? "";
  if (!SAFE_KEY.test(key) || key.includes("..")) return json({ error: "bad file name" }, 400);
  if (!r2) return json({ error: "file storage is not set up yet" }, 503);

  if (body.action === "upload") {
    const isStaff = profile.role === "teacher" || profile.role === "admin";
    const ownSubmission = key.startsWith(`submissions/${user.id}/`);
    if (!(key.startsWith("lessons/") ? isStaff : ownSubmission)) {
      return json({ error: "not allowed" }, 403);
    }
    const url = new URL(`${endpoint}/${key}`);
    url.searchParams.set("X-Amz-Expires", "900");
    const signed = await r2.sign(
      new Request(url, {
        method: "PUT",
        headers: { "Content-Type": body.contentType ?? "application/octet-stream" },
      }),
      { aws: { signQuery: true } },
    );
    return json({ url: signed.url });
  }

  if (body.action === "download") {
    // Students may only fetch lesson files or their own submissions;
    // teachers and office may fetch any submission to mark it.
    const isStaff = profile.role === "teacher" || profile.role === "admin";
    if (key.startsWith("submissions/") && !isStaff && !key.startsWith(`submissions/${user.id}/`)) {
      return json({ error: "not allowed" }, 403);
    }
    const url = new URL(`${endpoint}/${key}`);
    url.searchParams.set("X-Amz-Expires", "3600");
    const signed = await r2.sign(new Request(url, { method: "GET" }), { aws: { signQuery: true } });
    return json({ url: signed.url });
  }

  return json({ error: "unknown action" }, 400);
});
