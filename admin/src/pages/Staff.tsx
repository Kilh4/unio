import { useState, type FormEvent } from "react";
import { ActionButton, Badge, Card, ErrorNote, Field, Loading, Page } from "../components/ui";
import { formatDate, ROLE_LABELS } from "../lib/format";
import { useSession } from "../lib/session";
import { rpc, supabase } from "../lib/supabase";
import type { StaffRole } from "../lib/types";
import { useAsync } from "../lib/useAsync";

interface StaffRow {
  user_id: string | null; email: string; role: StaffRole; full_name: string; lecturer_id: string | null;
  created_at: string; pending: boolean;
}

export function Staff() {
  const { me } = useSession();
  const { data, error, loading, reload } = useAsync(async () => {
    const [staff, { data: lecturers }] = await Promise.all([
      rpc<StaffRow[]>("admin_staff"),
      supabase.from("lecturers").select("id, name").eq("university_id", me!.university_id).order("name"),
    ]);
    return { staff, lecturers: (lecturers ?? []) as { id: string; name: string }[] };
  });

  return (
    <Page title="الصلاحيات والموظفين">
      <Card title="إضافة أو تعديل صلاحية">
        <StaffForm lecturers={data?.lecturers ?? []} onSaved={reload} />
      </Card>
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : (
        <table className="table">
          <thead><tr><th>الاسم</th><th>البريد</th><th>الصلاحية</th><th>مرتبط بـ</th><th>أضيف</th><th /></tr></thead>
          <tbody>
            {data!.staff.map((s) => (
              <tr key={s.email}>
                <td>{s.full_name || "—"} {s.pending && <Badge tone="warn">لم يسجل دخول بعد</Badge>}</td>
                <td dir="ltr">{s.email}</td>
                <td>{ROLE_LABELS[s.role]}</td>
                <td>{data!.lecturers.find((l) => l.id === s.lecturer_id)?.name ?? "—"}</td>
                <td>{formatDate(s.created_at)}</td>
                <td><ActionButton variant="danger" confirm={`إزالة صلاحية ${s.email}؟`}
                  onClick={async () => { await rpc("admin_remove_staff", { p_email: s.email }); await reload(); }}>إزالة</ActionButton></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      <Card title="وش تقدر تسوي كل صلاحية">
        <ul className="plain">
          <li><strong>مدير:</strong> كل شي: الإحصائيات، المراجعة، الإشراف، الدكاترة، الإعلانات، الصلاحيات والإعدادات.</li>
          <li><strong>لجنة المراجعة:</strong> قائمة المراجعة ومكتبات المواد (عرض فقط).</li>
          <li><strong>هيئة التدريس:</strong> ملفه وساعاته المكتبية، تقييماته بدون أسماء، رفع مواد رسمية لمواده، وإعلانات لطلاب مواده.</li>
        </ul>
      </Card>
    </Page>
  );
}

function StaffForm({ lecturers, onSaved }: { lecturers: { id: string; name: string }[]; onSaved: () => Promise<void> }) {
  const [email, setEmail] = useState("");
  const [name, setName] = useState("");
  const [role, setRole] = useState<StaffRole>("reviewer");
  const [lecturerId, setLecturerId] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await rpc("admin_set_staff", {
        p_email: email, p_role: role, p_full_name: name.trim(),
        p_lecturer: role === "lecturer" && lecturerId ? lecturerId : null,
      });
      setEmail(""); setName(""); setLecturerId("");
      await onSaved();
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setBusy(false);
    }
  };

  return (
    <form className="form-grid" onSubmit={submit}>
      <Field label="البريد الإلكتروني"><input type="email" required dir="ltr" value={email} onChange={(e) => setEmail(e.target.value)} /></Field>
      <Field label="الاسم"><input maxLength={120} value={name} onChange={(e) => setName(e.target.value)} /></Field>
      <Field label="الصلاحية">
        <select value={role} onChange={(e) => setRole(e.target.value as StaffRole)}>
          {(Object.keys(ROLE_LABELS) as StaffRole[]).map((r) => <option key={r} value={r}>{ROLE_LABELS[r]}</option>)}
        </select>
      </Field>
      {role === "lecturer" && (
        <Field label="ربطه بملف دكتور" hint="عشان يقدر يعدل ملفه ويشوف تقييماته">
          <select value={lecturerId} onChange={(e) => setLecturerId(e.target.value)}>
            <option value="">—</option>
            {lecturers.map((l) => <option key={l.id} value={l.id}>{l.name}</option>)}
          </select>
        </Field>
      )}
      <div className="row"><button className="btn btn-primary" disabled={busy}>{busy ? "…" : "حفظ"}</button></div>
      <ErrorNote message={error} />
    </form>
  );
}
