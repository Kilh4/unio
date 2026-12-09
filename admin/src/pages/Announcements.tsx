import { useState, type FormEvent } from "react";
import { ActionButton, Badge, Card, Empty, ErrorNote, Field, Loading, Page } from "../components/ui";
import { formatDate } from "../lib/format";
import { useSession } from "../lib/session";
import { supabase, translateError } from "../lib/supabase";
import { useAsync } from "../lib/useAsync";

type Audience = "everyone" | "students" | "lecturers";
const AUDIENCE_LABELS: Record<Audience, string> = { everyone: "الكل", students: "الطلاب", lecturers: "هيئة التدريس" };

interface Announcement {
  id: string; title: string; body: string; audience: Audience; course_code: string | null;
  is_pinned: boolean; created_by: string; created_at: string; expires_at: string | null;
}

export function Announcements() {
  const { me, session } = useSession();
  const { data, error, loading, reload } = useAsync(async () => {
    const { data, error } = await supabase.from("announcements").select("*").order("created_at", { ascending: false }).limit(200);
    if (error) throw error;
    return data as Announcement[];
  });
  const canDelete = (a: Announcement) => me?.role === "admin" || a.created_by === session?.user.id;

  return (
    <Page title="الإعلانات">
      <Card title="إعلان جديد"><AnnouncementForm onSaved={reload} /></Card>
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : (data ?? []).length === 0 ? <Empty>ما فيه إعلانات.</Empty> : (
        <div className="cards">
          {data!.map((a) => (
            <div key={a.id} className="item-card">
              <strong>{a.title}</strong> {a.is_pinned && <Badge tone="info">مثبت</Badge>}
              <p className="pre">{a.body}</p>
              <div className="list-meta">
                <span>{AUDIENCE_LABELS[a.audience]}{a.course_code ? ` · ${a.course_code}` : ""}</span>
                <span>{formatDate(a.created_at)}</span>
                {a.expires_at && <span>ينتهي {formatDate(a.expires_at)}</span>}
              </div>
              {canDelete(a) && (
                <ActionButton variant="danger" confirm="حذف الإعلان؟" onClick={async () => {
                  const { error } = await supabase.from("announcements").delete().eq("id", a.id);
                  if (error) throw new Error(translateError(error.message));
                  await reload();
                }}>حذف</ActionButton>
              )}
            </div>
          ))}
        </div>
      )}
    </Page>
  );
}

function AnnouncementForm({ onSaved }: { onSaved: () => Promise<void> }) {
  const { me } = useSession();
  const isLecturer = me?.role === "lecturer";
  const [title, setTitle] = useState("");
  const [body, setBody] = useState("");
  const [audience, setAudience] = useState<Audience>(isLecturer ? "students" : "everyone");
  const [courseCode, setCourseCode] = useState("");
  const [expiresAt, setExpiresAt] = useState("");
  const [pinned, setPinned] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const code = courseCode.replace(/\s/g, "").toUpperCase();
    const { error } = await supabase.from("announcements").insert({
      university_id: me!.university_id,
      title: title.trim(), body: body.trim(), audience, course_code: code || null,
      is_pinned: !isLecturer && pinned, expires_at: expiresAt ? new Date(expiresAt).toISOString() : null,
    });
    setBusy(false);
    if (error) {
      setError(error.message.includes("course_code") ? "رمز المادة غير صحيح (مثال: CS101)" : translateError(error.message));
      return;
    }
    setTitle(""); setBody(""); setCourseCode(""); setExpiresAt(""); setPinned(false);
    await onSaved();
  };

  return (
    <form className="form-grid" onSubmit={submit}>
      <Field label="العنوان"><input required minLength={3} maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} /></Field>
      {!isLecturer && (
        <Field label="موجه إلى">
          <select value={audience} onChange={(e) => setAudience(e.target.value as Audience)}>
            {(Object.keys(AUDIENCE_LABELS) as Audience[]).map((a) => <option key={a} value={a}>{AUDIENCE_LABELS[a]}</option>)}
          </select>
        </Field>
      )}
      <Field label="رمز المادة" hint={isLecturer ? "مطلوب: الإعلان يوصل لطلاب هذه المادة" : "اختياري: اتركه فاضي للإعلان العام"}>
        <input dir="ltr" required={isLecturer} placeholder="CS101" value={courseCode} onChange={(e) => setCourseCode(e.target.value)} />
      </Field>
      <Field label="ينتهي في (اختياري)"><input type="datetime-local" value={expiresAt} onChange={(e) => setExpiresAt(e.target.value)} /></Field>
      <Field label="النص"><textarea required rows={4} maxLength={4000} value={body} onChange={(e) => setBody(e.target.value)} /></Field>
      {!isLecturer && (
        <label className="check"><input type="checkbox" checked={pinned} onChange={(e) => setPinned(e.target.checked)} /> تثبيت في الأعلى</label>
      )}
      <div className="row"><button className="btn btn-primary" disabled={busy}>{busy ? "…" : "نشر"}</button></div>
      <ErrorNote message={error} />
    </form>
  );
}
