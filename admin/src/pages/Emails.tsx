import { Badge, Empty, ErrorNote, Loading, Page } from "../components/ui";
import { formatDate } from "../lib/format";
import { supabase } from "../lib/supabase";
import { useAsync } from "../lib/useAsync";

const TEMPLATE_LABELS: Record<string, string> = {
  upload_approved: "قبول ملف",
  upload_rejected: "رفض ملف",
  review_needed: "ملف بانتظار اللجنة",
  staff_invited: "إضافة صلاحية",
};

interface EmailRow {
  id: number; to_email: string; template: string; status: "queued" | "sent" | "failed";
  attempts: number; last_error: string | null; created_at: string; sent_at: string | null;
}

export function Emails() {
  const { data, error, loading } = useAsync(async () => {
    const { data, error } = await supabase.from("email_outbox")
      .select("id, to_email, template, status, attempts, last_error, created_at, sent_at")
      .order("created_at", { ascending: false }).limit(300);
    if (error) throw error;
    return data as EmailRow[];
  });

  return (
    <Page title="سجل الإيميلات">
      <p className="muted">الإيميلات تنرسل تلقائياً كل دقيقة. إذا بقت «بالانتظار» فترة طويلة، تأكد من إعداد مزود الإيميل (راجع دليل التشغيل).</p>
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : (data ?? []).length === 0 ? <Empty>ما انرسل شي بعد.</Empty> : (
        <table className="table">
          <thead><tr><th>إلى</th><th>النوع</th><th>الحالة</th><th>أنشئ</th><th>أرسل</th></tr></thead>
          <tbody>
            {data!.map((e) => (
              <tr key={e.id}>
                <td dir="ltr">{e.to_email}</td>
                <td>{TEMPLATE_LABELS[e.template] ?? e.template}</td>
                <td>
                  {e.status === "sent" && <Badge tone="good">أرسل</Badge>}
                  {e.status === "queued" && <Badge tone="info">بالانتظار</Badge>}
                  {e.status === "failed" && <Badge tone="bad" >فشل</Badge>}
                  {e.last_error && <div className="muted small" title={e.last_error}>{e.last_error.slice(0, 80)}</div>}
                </td>
                <td>{formatDate(e.created_at)}</td>
                <td>{formatDate(e.sent_at)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Page>
  );
}
