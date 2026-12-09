import { useState } from "react";
import { LecturerForm } from "../components/LecturerForm";
import { Card, Empty, ErrorNote, Loading, Page } from "../components/ui";
import { useSession } from "../lib/session";
import { rpc, supabase } from "../lib/supabase";
import type { Lecturer } from "../lib/types";
import { useAsync } from "../lib/useAsync";

interface Summary { lecturer_id: string; ratings: number; explanation: number; grading: number; manner: number }

export function Lecturers() {
  const [editing, setEditing] = useState<Lecturer | "new" | null>(null);
  const [search, setSearch] = useState("");
  const { me } = useSession();
  const university = me!.university_id;
  const { data, error, loading, reload } = useAsync(async () => {
    const [{ data: lecturers, error }, summaries] = await Promise.all([
      supabase.from("lecturers").select("id, name, department, email, phone, office, office_hours")
        .eq("university_id", university).order("name"),
      rpc<Summary[]>("university_lecturer_summaries", { p_university: university }),
    ]);
    if (error) throw error;
    const byId = new Map(summaries.map((s) => [s.lecturer_id, s]));
    return (lecturers as Lecturer[]).map((l) => ({ ...l, summary: byId.get(l.id) }));
  });

  const list = (data ?? []).filter((l) => !search || l.name.includes(search) || l.department.includes(search));

  return (
    <Page title="دليل الدكاترة" actions={<button className="btn btn-primary" onClick={() => setEditing("new")}>إضافة دكتور</button>}>
      {editing && (
        <Card title={editing === "new" ? "دكتور جديد" : `تعديل ${editing.name}`}>
          <LecturerForm key={editing === "new" ? "new" : editing.id} lecturer={editing === "new" ? {} : editing}
            onSaved={async () => { setEditing(null); await reload(); }} />
          <button className="btn btn-link" onClick={() => setEditing(null)}>إلغاء</button>
        </Card>
      )}
      <input className="search" placeholder="ابحث بالاسم أو القسم" value={search} onChange={(e) => setSearch(e.target.value)} />
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : list.length === 0 ? <Empty>ما فيه دكاترة مضافين.</Empty> : (
        <table className="table">
          <thead><tr><th>الاسم</th><th>القسم</th><th>المكتب</th><th>الساعات المكتبية</th><th>التقييم</th><th /></tr></thead>
          <tbody>
            {list.map((l) => (
              <tr key={l.id}>
                <td><strong>{l.name}</strong>{l.email && <div className="muted" dir="ltr">{l.email}</div>}</td>
                <td>{l.department || "—"}</td>
                <td>{l.office || "—"}</td>
                <td>{l.office_hours || "—"}</td>
                <td>{l.summary
                  ? <span title="الشرح / الدرجات / الأسلوب">{l.summary.explanation} / {l.summary.grading} / {l.summary.manner} <span className="muted">({l.summary.ratings})</span></span>
                  : "—"}</td>
                <td><button className="btn btn-link" onClick={() => setEditing(l)}>تعديل</button></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Page>
  );
}
