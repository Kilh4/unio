import { createClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL ?? "https://fpyqpynqbnphlpvyoara.supabase.co";
const key = import.meta.env.VITE_SUPABASE_KEY ?? "sb_publishable_EIh0fpS1OMzIIUBVz7gvag_INu1AYRn";

export const supabase = createClient(url, key, {
  auth: { persistSession: true, autoRefreshToken: true, storageKey: "unio-admin-auth" },
});

/** Calls a database function and throws a readable error on failure. */
export async function rpc<T>(name: string, args: Record<string, unknown> = {}): Promise<T> {
  const { data, error } = await supabase.rpc(name, args);
  if (error) throw new Error(translateError(error.message));
  return data as T;
}

/** Runs the review worker now (checks waiting uploads and sends queued emails). */
export async function runReviewWorker(): Promise<void> {
  const { error } = await supabase.functions.invoke("review-worker", { body: {} });
  if (error) throw new Error("تعذر تشغيل الفحص الآن");
}

const KNOWN_ERRORS: Record<string, string> = {
  "admins only": "هذا الإجراء للمدير فقط",
  "reviewers only": "هذا الإجراء للجنة المراجعة فقط",
  "staff only": "هذه الصفحة للموظفين فقط",
  "lecturers only": "هذا الإجراء لأعضاء هيئة التدريس فقط",
  "a reason is required to reject": "اكتب سبب الرفض",
  "you cannot remove yourself": "ما تقدر تحذف نفسك",
  "you cannot remove your own admin role": "ما تقدر تشيل صلاحية المدير عن نفسك",
  "invalid course code": "رمز المادة غير صحيح (مثال: CS101)",
  "this person is staff at another university": "هذا الشخص مضاف في جامعة ثانية",
  "only the student who added this lecturer": "ما تقدر تعدل الاسم أو البريد أو الهاتف لهذا الدكتور",
  "rate limit": "محاولات كثيرة، جرب بعد شوي",
};

export function translateError(message: string): string {
  for (const [key, text] of Object.entries(KNOWN_ERRORS)) {
    if (message.includes(key)) return text;
  }
  return message;
}
