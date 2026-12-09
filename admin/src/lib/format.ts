import type { ReviewStatus, StaffRole } from "./types";

const dateFormat = new Intl.DateTimeFormat("ar-SA-u-ca-gregory-nu-latn", { dateStyle: "medium", timeStyle: "short" });

export function formatDate(value: string | null | undefined): string {
  return value ? dateFormat.format(new Date(value)) : "—";
}

export function formatSize(bytes: number | null | undefined): string {
  if (bytes == null) return "—";
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`;
  return `${(bytes / 1024 / 1024).toFixed(1)} MB`;
}

export const ROLE_LABELS: Record<StaffRole, string> = {
  admin: "مدير",
  reviewer: "لجنة المراجعة",
  lecturer: "هيئة التدريس",
};

export const STATUS_LABELS: Record<ReviewStatus, string> = {
  pending: "بانتظار الفحص",
  needs_review: "يحتاج مراجعة",
  approved: "مقبول",
  rejected: "مرفوض",
};

export const KIND_LABELS: Record<string, string> = {
  past_work: "أولدات",
  file: "ملف",
  recording: "محاضرة مسجلة",
  link: "رابط",
  book: "كتاب",
  reference: "مرجع",
  note: "ملاحظة",
  group: "قروب",
};

export const VERDICT_LABELS: Record<string, string> = {
  accept: "يبدو مناسب",
  reject: "يبدو غير مناسب",
  unsure: "غير متأكد",
};
