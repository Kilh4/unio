import { Empty, ErrorNote, Loading, Page } from "../components/ui";
import { formatDate } from "../lib/format";
import { supabase } from "../lib/supabase";
import { useAsync } from "../lib/useAsync";

const ACTION_LABELS: Record<string, string> = {
  "review.approve": "قبول ملف",
  "review.reject": "رفض ملف",
  "review.reopen": "إرجاع ملف للمراجعة",
  "staff.set": "تعديل صلاحية",
  "staff.remove": "إزالة صلاحية",
  "staff.joined": "تفعيل دعوة",
  "settings.set": "تعديل إعداد",
  "moderate.hide": "إخفاء",
  "moderate.show": "إظهار",
  "moderate.delete": "حذف",
};

interface AuditRow { id: number; actor_id: string | null; action: string; target_type: string; target_id: string | null; details: unknown; created_at: string }

export function AuditLog() {
  const { data, error, loading } = useAsync(async () => {
    const { data, error } = await supabase.from("audit_log").select("*").order("created_at", { ascending: false }).limit(300);
    if (error) throw error;
    return data as AuditRow[];
  });
  return (
    <Page title="سجل العمليات">
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : (data ?? []).length === 0 ? <Empty>ما فيه عمليات بعد.</Empty> : (
        <table className="table">
          <thead><tr><th>الوقت</th><th>العملية</th><th>على</th><th>تفاصيل</th></tr></thead>
          <tbody>
            {data!.map((r) => (
              <tr key={r.id}>
                <td>{formatDate(r.created_at)}</td>
                <td>{ACTION_LABELS[r.action] ?? r.action}</td>
                <td dir="ltr" className="small">{r.target_type} {r.target_id}</td>
                <td dir="ltr" className="small muted">{JSON.stringify(r.details)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Page>
  );
}
