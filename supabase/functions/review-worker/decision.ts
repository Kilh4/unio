// Pure helpers for the upload check. No network or Deno APIs here, so they run under `node --test` too.

export type Verdict = "accept" | "reject" | "unsure";

export interface CheckResult {
  verdict: Verdict;
  confidence: number; // 0..1
  reason: string; // short Arabic sentence; shown to the uploader when the upload is rejected
}

export interface UploadInfo {
  kind: string;
  title: string;
  description: string;
  courseCode: string;
  courseTitle: string;
  url: string | null;
  mimeType: string | null;
  sizeBytes: number | null;
}

/** Formats the model can read directly. Everything else is judged from its title and description. */
export const READABLE_TYPES: Record<string, "document" | "image"> = {
  "application/pdf": "document",
  "image/jpeg": "image",
  "image/png": "image",
  "image/webp": "image",
  "image/gif": "image",
};

/** Files above this size are judged from their details only (keeps requests small and fast). */
export const MAX_READ_BYTES = 20 * 1024 * 1024;

/**
 * Cheap checks that need no model. Returns a result when the upload can be decided right away,
 * or null when it needs a closer look.
 */
export function quickCheck(upload: UploadInfo): CheckResult | null {
  if (upload.sizeBytes === 0) {
    return { verdict: "reject", confidence: 1, reason: "الملف فارغ." };
  }
  if (upload.url && !upload.url.startsWith("https://")) {
    return { verdict: "reject", confidence: 1, reason: "الرابط لازم يبدأ بـ https." };
  }
  if (upload.title.trim().length < 2) {
    return { verdict: "unsure", confidence: 0, reason: "العنوان قصير جداً." };
  }
  return null;
}

/** Keeps a model answer inside the expected shape, whatever comes back. */
export function normalize(raw: Partial<CheckResult> | null | undefined): CheckResult {
  const verdict: Verdict = raw?.verdict === "accept" || raw?.verdict === "reject" ? raw.verdict : "unsure";
  const confidence = Number.isFinite(raw?.confidence) ? Math.min(1, Math.max(0, Number(raw!.confidence))) : 0;
  const reason = (raw?.reason ?? "").toString().trim().slice(0, 600) || "بدون سبب.";
  return { verdict, confidence, reason };
}

/** The text part of the request: what the uploader told us about the file. */
export function describeUpload(upload: UploadInfo): string {
  const lines = [
    `Course: ${upload.courseCode} ${upload.courseTitle}`.trim(),
    `Type chosen by uploader: ${upload.kind}`,
    `Title: ${upload.title}`,
    upload.description ? `Description: ${upload.description}` : "",
    upload.url ? `Link: ${upload.url}` : "",
    upload.mimeType ? `File type: ${upload.mimeType}` : "",
    upload.sizeBytes != null ? `File size: ${Math.round(upload.sizeBytes / 1024)} KB` : "",
  ];
  return lines.filter(Boolean).join("\n");
}

export const REVIEW_INSTRUCTIONS = `You check uploads to a university course library used by students at Al-Asala Colleges (Saudi Arabia).
Students share past exams ("أولدات"), lecture notes, summaries, books, references, recorded-lecture links and study-group links.

Accept when the upload is genuine study material that plausibly fits the course, or a reasonable link for it.
Reject when it is clearly one of:
- unrelated to studying (memes, ads, spam, promotions, selling services such as "solve your homework for money");
- offensive, sexual, violent or hateful content;
- personal data of other people (ID cards, phone lists, other students' grades or transcripts);
- empty, corrupted or unreadable;
- a link that looks like phishing or malware.
Use "unsure" when you cannot tell, when the file does not match its title or course and you are not certain why,
or when only the title is available and it is ambiguous.

Confidence is how sure you are of the verdict, from 0 to 1. Be strict: only use 0.9 or more when the case is obvious.
Write the reason as one short sentence in Arabic (Saudi dialect is fine), addressed to the uploader.`;
