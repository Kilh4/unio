import { useState, type FormEvent } from "react";
import { ActionButton, Badge, Card, Empty, ErrorNote, Field, Loading, Page } from "../../components/ui";
import { formatDate, KIND_LABELS, STATUS_LABELS } from "../../lib/format";
import { useSession } from "../../lib/session";
import { rpc, supabase, translateError } from "../../lib/supabase";
import { useAsync } from "../../lib/useAsync";

interface Space { id: string; course_code: string; title: string }
interface Resource {
  id: string; kind: string; title: string; url: string | null; review_status: keyof typeof STATUS_LABELS;
  is_official: boolean; is_pinned: boolean; created_at: string;
}

const MAX_UPLOAD_BYTES = 50 * 1024 * 1024;
const UPLOAD_KINDS = ["file", "past_work", "book", "reference"] as const;
const LINK_KINDS = ["recording", "link", "group", "reference"] as const;

/** Lecturer view of their course libraries: add official files and links, pin what matters. */
export function MyCourses() {
  const { session } = useSession();
  const [openId, setOpenId] = useState<string | null>(null);
  const { data, error, loading, reload } = useAsync(async () => {
    const { data, error } = await supabase.from("space_members")
      .select("role, spaces!inner(id, course_code, title, is_library)")
      .eq("user_id", session!.user.id).in("role", ["lecturer", "owner", "moderator"]);
    if (error) throw error;
    return (data ?? []).map((m) => m.spaces as unknown as Space & { is_library: boolean }).filter((s) => s.is_library);
  });

  const spaces = data ?? [];
  const open = spaces.find((s) => s.id === openId) ?? null;

  return (
    <Page title="موادي">
      <Card title="إضافة مادة"><AddCourse onAdded={async (id) => { await reload(); setOpenId(id); }} /></Card>
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : spaces.length === 0 ? <Empty>أضف رمز مادة تدرسها عشان تقدر ترفع لها مواد رسمية.</Empty> : (
        <div className="chips">
          {spaces.map((s) => (
            <button key={s.id} className={s.id === open?.id ? "chip active" : "chip"} onClick={() => setOpenId(s.id)}>
              {s.course_code}
            </button>
          ))}
        </div>
      )}
      {open && <CourseLibrary key={open.id} space={open} />}
    </Page>
  );
}

function AddCourse({ onAdded }: { onAdded: (id: string) => Promise<void> }) {
  const [code, setCode] = useState("");
  const [title, setTitle] = useState("");
  const [error, setError] = useState<string | null>(null);
  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setError(null);
    try {
      const space = await rpc<Space>("staff_open_course", { p_code: code, p_title: title });
      setCode(""); setTitle("");
      await onAdded(space.id);
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    }
  };
  return (
    <form className="form-grid" onSubmit={submit}>
      <Field label="رمز المادة"><input required dir="ltr" placeholder="CS101" value={code} onChange={(e) => setCode(e.target.value)} /></Field>
      <Field label="اسم المادة (اختياري)"><input maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} /></Field>
      <div className="row"><button className="btn btn-primary">إضافة</button></div>
      <ErrorNote message={error} />
    </form>
  );
}

function CourseLibrary({ space }: { space: Space }) {
  const { data, error, loading, reload } = useAsync(async () => {
    const { data, error } = await supabase.from("resources")
      .select("id, kind, title, url, review_status, is_official, is_pinned, created_at")
      .eq("space_id", space.id).order("is_pinned", { ascending: false }).order("created_at", { ascending: false });
    if (error) throw error;
    return data as Resource[];
  }, [space.id]);

  const togglePin = (r: Resource) => async () => {
    const { error } = await supabase.from("resources").update({ is_pinned: !r.is_pinned }).eq("id", r.id);
    if (error) throw new Error(translateError(error.message));
    await reload();
  };

  return (
    <>
      <Card title={`رفع مادة رسمية لـ ${space.course_code}`}>
        <p className="muted">اللي ترفعه هنا ينشر مباشرة بعلامة «رسمي» بدون مراجعة.</p>
        <UploadForm space={space} onDone={reload} />
      </Card>
      <Card title="محتوى المكتبة">
        <ErrorNote message={error} />
        {loading && !data ? <Loading /> : (data ?? []).length === 0 ? <Empty>المكتبة فاضية.</Empty> : (
          <table className="table">
            <thead><tr><th>العنوان</th><th>النوع</th><th>الحالة</th><th>التاريخ</th><th /></tr></thead>
            <tbody>
              {data!.map((r) => (
                <tr key={r.id}>
                  <td>{r.title} {r.is_official && <Badge tone="info">رسمي</Badge>} {r.is_pinned && <Badge>مثبت</Badge>}</td>
                  <td>{KIND_LABELS[r.kind] ?? r.kind}</td>
                  <td>{STATUS_LABELS[r.review_status]}</td>
                  <td>{formatDate(r.created_at)}</td>
                  <td><ActionButton onClick={togglePin(r)}>{r.is_pinned ? "إلغاء التثبيت" : "تثبيت"}</ActionButton></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
    </>
  );
}

function safeFileName(name: string): string {
  const cleaned = name.replace(/[^A-Za-z0-9._-]/g, "_").replace(/^\./, "_");
  return (cleaned || "file").slice(-100);
}

function UploadForm({ space, onDone }: { space: Space; onDone: () => Promise<void> }) {
  const [mode, setMode] = useState<"file" | "link">("file");
  const [kind, setKind] = useState<string>("file");
  const [title, setTitle] = useState("");
  const [description, setDescription] = useState("");
  const [url, setUrl] = useState("");
  const [file, setFile] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      if (mode === "link") {
        if (!url.startsWith("https://")) throw new Error("الرابط لازم يبدأ بـ https://");
        const { error } = await supabase.from("resources").insert({ space_id: space.id, kind, title, description, url });
        if (error) throw new Error(translateError(error.message));
      } else {
        if (!file) throw new Error("اختر ملف");
        if (file.size > MAX_UPLOAD_BYTES) throw new Error("أكبر حجم ٥٠ ميجا");
        const path = `${space.id}/${crypto.randomUUID()}/${safeFileName(file.name)}`;
        const upload = await supabase.storage.from("hub").upload(path, file, { contentType: file.type || "application/octet-stream" });
        if (upload.error) throw new Error(upload.error.message);
        const { error } = await supabase.from("resources").insert({
          space_id: space.id, kind, title, description, storage_path: path, mime_type: file.type || null, size_bytes: file.size,
        });
        if (error) {
          await supabase.storage.from("hub").remove([path]);
          throw new Error(translateError(error.message));
        }
      }
      setTitle(""); setDescription(""); setUrl(""); setFile(null);
      await onDone();
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setBusy(false);
    }
  };

  const kinds = mode === "file" ? UPLOAD_KINDS : LINK_KINDS;
  return (
    <form className="form-grid" onSubmit={submit}>
      <Field label="نوع الإضافة">
        <select value={mode} onChange={(e) => { const m = e.target.value as "file" | "link"; setMode(m); setKind(m === "file" ? "file" : "recording"); }}>
          <option value="file">ملف</option>
          <option value="link">رابط</option>
        </select>
      </Field>
      <Field label="التصنيف">
        <select value={kind} onChange={(e) => setKind(e.target.value)}>
          {kinds.map((k) => <option key={k} value={k}>{KIND_LABELS[k]}</option>)}
        </select>
      </Field>
      <Field label="العنوان"><input required maxLength={160} value={title} onChange={(e) => setTitle(e.target.value)} /></Field>
      {mode === "file"
        ? <Field label="الملف" hint="حتى ٥٠ ميجا"><input type="file" required onChange={(e) => setFile(e.target.files?.[0] ?? null)} /></Field>
        : <Field label="الرابط"><input type="url" required dir="ltr" placeholder="https://" value={url} onChange={(e) => setUrl(e.target.value)} /></Field>}
      <Field label="وصف (اختياري)"><textarea rows={2} maxLength={2000} value={description} onChange={(e) => setDescription(e.target.value)} /></Field>
      <div className="row"><button className="btn btn-primary" disabled={busy}>{busy ? "جاري الرفع…" : "نشر"}</button></div>
      <ErrorNote message={error} />
    </form>
  );
}
