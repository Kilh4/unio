import { useState } from "react";
import { ActionButton, Badge, Card, Empty, ErrorNote, Loading, Page } from "../components/ui";
import { formatDate, KIND_LABELS, STATUS_LABELS } from "../lib/format";
import { useSession } from "../lib/session";
import { rpc, supabase } from "../lib/supabase";
import { useAsync } from "../lib/useAsync";

interface Library {
  id: string;
  course_code: string;
  title: string;
  members: number;
  resources: number;
  waiting: number;
  created_at: string;
}

interface Resource {
  id: string;
  kind: string;
  title: string;
  review_status: keyof typeof STATUS_LABELS;
  is_hidden: boolean;
  is_official: boolean;
  reports_count: number;
  created_at: string;
}

export function Libraries() {
  const [search, setSearch] = useState("");
  const [openId, setOpenId] = useState<string | null>(null);
  const { data, error, loading } = useAsync(() => rpc<Library[]>("admin_libraries"));
  const term = search.trim().toUpperCase();
  const libraries = (data ?? []).filter((l) => !term || l.course_code.includes(term) || l.title.toUpperCase().includes(term));
  const open = libraries.find((l) => l.id === openId);

  return (
    <Page title="مكتبات المواد">
      <input className="search" placeholder="ابحث برمز المادة أو اسمها" value={search} onChange={(e) => setSearch(e.target.value)} />
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : libraries.length === 0 ? <Empty>ما فيه مكتبات بعد.</Empty> : (
        <table className="table">
          <thead>
            <tr><th>المادة</th><th>الأعضاء</th><th>المحتوى</th><th>بانتظار المراجعة</th><th>أنشئت</th><th /></tr>
          </thead>
          <tbody>
            {libraries.map((l) => (
              <tr key={l.id}>
                <td><strong>{l.course_code}</strong> {l.title !== l.course_code && <span className="muted">{l.title}</span>}</td>
                <td>{l.members}</td>
                <td>{l.resources}</td>
                <td>{l.waiting > 0 ? <Badge tone="warn">{l.waiting}</Badge> : "—"}</td>
                <td>{formatDate(l.created_at)}</td>
                <td><button className="btn btn-link" onClick={() => setOpenId(l.id === openId ? null : l.id)}>
                  {l.id === openId ? "إغلاق" : "عرض المحتوى"}
                </button></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {open && <LibraryContents library={open} />}
    </Page>
  );
}

function LibraryContents({ library }: { library: Library }) {
  const { me } = useSession();
  const isAdmin = me?.role === "admin";
  const { data, error, loading, reload } = useAsync(async () => {
    const { data, error } = await supabase.from("resources")
      .select("id, kind, title, review_status, is_hidden, is_official, reports_count, created_at")
      .eq("space_id", library.id).order("created_at", { ascending: false }).limit(500);
    if (error) throw error;
    return data as Resource[];
  }, [library.id]);

  const moderate = (id: string, action: "hide" | "show" | "delete") => async () => {
    await rpc("admin_moderate", { p_target: "resource", p_id: id, p_action: action });
    await reload();
  };

  return (
    <Card title={`محتوى ${library.course_code}`}>
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : (data ?? []).length === 0 ? <Empty>المكتبة فاضية.</Empty> : (
        <table className="table">
          <thead><tr><th>العنوان</th><th>النوع</th><th>الحالة</th><th>بلاغات</th><th>التاريخ</th>{isAdmin && <th />}</tr></thead>
          <tbody>
            {data!.map((r) => (
              <tr key={r.id} className={r.is_hidden ? "dim" : ""}>
                <td>{r.title} {r.is_official && <Badge tone="info">رسمي</Badge>} {r.is_hidden && <Badge>مخفي</Badge>}</td>
                <td>{KIND_LABELS[r.kind] ?? r.kind}</td>
                <td>{STATUS_LABELS[r.review_status]}</td>
                <td>{r.reports_count || "—"}</td>
                <td>{formatDate(r.created_at)}</td>
                {isAdmin && (
                  <td className="row">
                    {r.is_hidden
                      ? <ActionButton onClick={moderate(r.id, "show")}>إظهار</ActionButton>
                      : <ActionButton onClick={moderate(r.id, "hide")}>إخفاء</ActionButton>}
                    <ActionButton variant="danger" confirm="حذف نهائي؟" onClick={moderate(r.id, "delete")}>حذف</ActionButton>
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Card>
  );
}
