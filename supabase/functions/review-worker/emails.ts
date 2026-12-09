// Email templates (Arabic, right-to-left) and sending through Resend's HTTP API.

export interface OutboxRow {
  id: number;
  to_email: string;
  template: "upload_approved" | "upload_rejected" | "review_needed" | "staff_invited";
  data: Record<string, string>;
}

const ROLE_NAMES: Record<string, string> = { admin: "مدير", reviewer: "عضو لجنة المراجعة", lecturer: "عضو هيئة تدريس" };

function escapeHtml(text: string): string {
  return text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);
}

function layout(heading: string, paragraphs: string[], buttonUrl?: string, buttonText?: string): string {
  const body = paragraphs.map((p) => `<p style="margin:0 0 12px">${p}</p>`).join("");
  const button = buttonUrl
    ? `<p style="margin:20px 0 0"><a href="${buttonUrl}" style="background:#0f766e;color:#fff;padding:10px 18px;border-radius:8px;text-decoration:none">${buttonText}</a></p>`
    : "";
  return `<!doctype html><html lang="ar" dir="rtl"><body style="margin:0;background:#f4f5f7;font-family:Tahoma,Arial,sans-serif">
<div style="max-width:520px;margin:24px auto;background:#fff;border-radius:12px;padding:24px;color:#1f2937;line-height:1.7">
<h2 style="margin:0 0 16px;color:#0f766e">${heading}</h2>${body}${button}
<p style="margin:24px 0 0;color:#6b7280;font-size:12px">Unio</p></div></body></html>`;
}

export function render(row: OutboxRow, dashboardUrl: string): { subject: string; html: string } {
  const title = escapeHtml(row.data.title ?? "");
  const course = escapeHtml(row.data.course_code ?? "");
  const note = escapeHtml(row.data.note ?? "");
  switch (row.template) {
    case "upload_approved":
      return {
        subject: `تم نشر «${row.data.title ?? ""}»`,
        html: layout("تم قبول ملفك", [
          `ملفك «${title}» صار متاح لكل الطلاب في مكتبة ${course}.`,
          "شكراً لمساهمتك.",
        ]),
      };
    case "upload_rejected":
      return {
        subject: `ما تم نشر «${row.data.title ?? ""}»`,
        html: layout("ملفك ما تم نشره", [
          `راجعنا ملفك «${title}» في مكتبة ${course} وما قدرنا ننشره.`,
          note ? `السبب: ${note}` : "",
          "تقدر تعدل الملف أو ترفع نسخة أوضح وبنراجعه من جديد.",
        ].filter(Boolean)),
      };
    case "review_needed":
      return {
        subject: "ملف جديد بانتظار المراجعة",
        html: layout("ملف بانتظار المراجعة", [
          `الفحص التلقائي ما قدر يحسم في الملف «${title}» ويحتاج رأيك.`,
        ], `${dashboardUrl}#/review`, "افتح قائمة المراجعة"),
      };
    case "staff_invited":
      return {
        subject: "تمت إضافتك في لوحة Unio",
        html: layout("أهلاً بك", [
          `تمت إضافتك بصلاحية: ${escapeHtml(ROLE_NAMES[row.data.role] ?? row.data.role ?? "")}.`,
          "ادخل للوحة بنفس بريدك الإلكتروني، وبيوصلك رمز دخول.",
        ], dashboardUrl, "افتح اللوحة"),
      };
  }
}

/** Sends one email. Throws with the provider's message on failure. */
export async function sendWithResend(apiKey: string, from: string, to: string, subject: string, html: string) {
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${apiKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from, to: [to], subject, html }),
  });
  if (!response.ok) {
    throw new Error(`Resend ${response.status}: ${(await response.text()).slice(0, 300)}`);
  }
}
