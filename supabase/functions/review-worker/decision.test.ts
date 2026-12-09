// Run with: node --test supabase/functions/review-worker/decision.test.ts  (Node 22.18+)
import { test } from "node:test";
import assert from "node:assert/strict";
import { describeUpload, normalize, quickCheck, type UploadInfo } from "./decision.ts";

const base: UploadInfo = {
  kind: "past_work", title: "Midterm 2025", description: "", courseCode: "CS101", courseTitle: "Intro",
  url: null, mimeType: "application/pdf", sizeBytes: 2048,
};

test("empty file is rejected without a model call", () => {
  assert.equal(quickCheck({ ...base, sizeBytes: 0 })?.verdict, "reject");
});

test("non-https link is rejected", () => {
  assert.equal(quickCheck({ ...base, url: "http://x.test", mimeType: null, sizeBytes: null })?.verdict, "reject");
});

test("normal upload needs a closer look", () => {
  assert.equal(quickCheck(base), null);
});

test("normalize clamps and fills gaps", () => {
  assert.deepEqual(normalize({ verdict: "accept", confidence: 3, reason: " ok " }), { verdict: "accept", confidence: 1, reason: "ok" });
  assert.equal(normalize(null).verdict, "unsure");
  assert.equal(normalize({ verdict: "maybe" as never, confidence: Number.NaN }).confidence, 0);
});

test("description lists the details the uploader gave", () => {
  const text = describeUpload(base);
  assert.match(text, /CS101/);
  assert.match(text, /Midterm 2025/);
  assert.doesNotMatch(text, /Link:/);
});
