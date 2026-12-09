// review-worker: checks new uploads and sends queued emails.
//
// Called every minute by pg_cron (header x-worker-secret), and on demand from the dashboard
// by a signed-in reviewer or admin (Authorization: Bearer <user token>).
//
// Environment (Supabase → Edge Functions → Secrets):
//   WORKER_SECRET       optional; by default the cron header is checked against the Vault
//                       secret review_worker_secret (public.worker_secret_ok)
//   ANTHROPIC_API_KEY   enables the content check; without it every upload goes to the committee
//   CHECK_MODEL         optional, defaults to claude-opus-5-5
//   RESEND_API_KEY      enables email; without it emails stay queued
//   EMAIL_FROM          sender, e.g. "Unio <noreply@your-domain>"
//   DASHBOARD_URL       link used in emails
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk@1";
import { zodOutputFormat } from "npm:@anthropic-ai/sdk@1/helpers/zod";
import { z } from "npm:zod@4";
import {
  type CheckResult,
  describeUpload,
  MAX_READ_BYTES,
  normalize,
  quickCheck,
  READABLE_TYPES,
  REVIEW_INSTRUCTIONS,
  type UploadInfo,
} from "./decision.ts";
import { type OutboxRow, render, sendWithResend } from "./emails.ts";

const UPLOADS_PER_RUN = 10;
const EMAILS_PER_RUN = 30;
const MAX_EMAIL_ATTEMPTS = 5;

const env = (name: string) => Deno.env.get(name) ?? "";

const CheckSchema = z.object({
  verdict: z.enum(["accept", "reject", "unsure"]),
  confidence: z.number(),
  reason: z.string(),
});

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });
}

/** Allows the cron secret, or a signed-in admin/reviewer. */
async function isAllowed(req: Request): Promise<boolean> {
  const given = req.headers.get("x-worker-secret");
  if (given) {
    const secret = env("WORKER_SECRET");
    if (secret) return given === secret;
    const admin = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"));
    const { data } = await admin.rpc("worker_secret_ok", { p_secret: given });
    return data === true;
  }
  const auth = req.headers.get("Authorization");
  if (!auth?.startsWith("Bearer ")) return false;
  const asUser = createClient(env("SUPABASE_URL"), env("SUPABASE_ANON_KEY"), {
    global: { headers: { Authorization: auth } },
  });
  const { data } = await asUser.rpc("whoami");
  const role = Array.isArray(data) ? data[0]?.role : undefined;
  return role === "admin" || role === "reviewer";
}

function toBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

async function checkWithModel(anthropic: Anthropic, upload: UploadInfo, file: Uint8Array | null): Promise<CheckResult> {
  const content: Anthropic.ContentBlockParam[] = [];
  const readable = upload.mimeType ? READABLE_TYPES[upload.mimeType] : undefined;
  if (file && readable === "document") {
    content.push({ type: "document", source: { type: "base64", media_type: "application/pdf", data: toBase64(file) } });
  } else if (file && readable === "image") {
    content.push({
      type: "image",
      source: { type: "base64", media_type: upload.mimeType as "image/jpeg", data: toBase64(file) },
    });
  }
  content.push({
    type: "text",
    text: `${describeUpload(upload)}\n\n${file ? "The file is attached above." : "Only these details are available."}`,
  });

  const response = await anthropic.messages.parse({
    model: env("CHECK_MODEL") || "claude-opus-5-5",
    max_tokens: 2048,
    system: REVIEW_INSTRUCTIONS,
    messages: [{ role: "user", content }],
    output_config: { effort: "low", format: zodOutputFormat(CheckSchema) },
  });
  if (response.stop_reason === "refusal") {
    return { verdict: "unsure", confidence: 0, reason: "يحتاج مراجعة من اللجنة." };
  }
  return normalize(response.parsed_output);
}

async function checkUploads(db: SupabaseClient) {
  const { data: rows, error } = await db
    .from("resources")
    .select("id, kind, title, description, url, storage_path, mime_type, size_bytes, spaces(course_code, title)")
    .eq("review_status", "pending")
    .order("created_at")
    .limit(UPLOADS_PER_RUN);
  if (error) throw error;

  const apiKey = env("ANTHROPIC_API_KEY");
  const anthropic = apiKey ? new Anthropic({ apiKey }) : null;
  const results: { id: string; status: string }[] = [];

  for (const row of rows ?? []) {
    const space = row.spaces as unknown as { course_code: string; title: string } | null;
    const upload: UploadInfo = {
      kind: row.kind,
      title: row.title,
      description: row.description ?? "",
      courseCode: space?.course_code ?? "",
      courseTitle: space?.title ?? "",
      url: row.url,
      mimeType: row.mime_type,
      sizeBytes: row.size_bytes,
    };

    let result = quickCheck(upload);
    if (!result && !anthropic) {
      result = { verdict: "unsure", confidence: 0, reason: "الفحص التلقائي غير مفعل." };
    }
    if (!result && anthropic) {
      try {
        let file: Uint8Array | null = null;
        const readable = row.mime_type && READABLE_TYPES[row.mime_type];
        if (row.storage_path && readable && (row.size_bytes ?? 0) <= MAX_READ_BYTES) {
          const { data: blob, error: downloadError } = await db.storage.from("hub").download(row.storage_path);
          if (downloadError) throw downloadError;
          file = new Uint8Array(await blob.arrayBuffer());
        }
        result = await checkWithModel(anthropic, upload, file);
      } catch (e) {
        console.error(`check failed for ${row.id}:`, e);
        result = { verdict: "unsure", confidence: 0, reason: "تعذر الفحص التلقائي." };
      }
    }

    const { data: status, error: saveError } = await db.rpc("record_auto_check", {
      p_resource: row.id,
      p_verdict: result!.verdict,
      p_confidence: result!.confidence,
      p_reason: result!.reason,
    });
    if (saveError) console.error(`saving check for ${row.id} failed:`, saveError);
    results.push({ id: row.id, status: status ?? "error" });
  }
  return results;
}

async function sendEmails(db: SupabaseClient) {
  const apiKey = env("RESEND_API_KEY");
  const from = env("EMAIL_FROM");
  if (!apiKey || !from) return { sent: 0, skipped: "email is not configured" };

  const { data: rows, error } = await db
    .from("email_outbox")
    .select("id, to_email, template, data, attempts")
    .eq("status", "queued")
    .order("created_at")
    .limit(EMAILS_PER_RUN);
  if (error) throw error;

  let sent = 0;
  for (const row of rows ?? []) {
    const { subject, html } = render(row as OutboxRow, env("DASHBOARD_URL"));
    try {
      await sendWithResend(apiKey, from, row.to_email, subject, html);
      await db.from("email_outbox").update({ status: "sent", sent_at: new Date().toISOString(), attempts: row.attempts + 1 })
        .eq("id", row.id);
      sent++;
    } catch (e) {
      const attempts = row.attempts + 1;
      await db.from("email_outbox").update({
        attempts,
        last_error: String(e).slice(0, 500),
        status: attempts >= MAX_EMAIL_ATTEMPTS ? "failed" : "queued",
      }).eq("id", row.id);
    }
  }
  return { sent };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method not allowed" }, 405);
  if (!(await isAllowed(req))) return json({ error: "unauthorized" }, 401);

  const db = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: { persistSession: false },
  });
  try {
    const checked = await checkUploads(db);
    const emails = await sendEmails(db);
    return json({ checked, emails });
  } catch (e) {
    console.error(e);
    return json({ error: String(e) }, 500);
  }
});
