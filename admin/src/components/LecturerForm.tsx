import { useState, type FormEvent } from "react";
import { useSession } from "../lib/session";
import { supabase, translateError } from "../lib/supabase";
import type { Lecturer } from "../lib/types";
import { ErrorNote, Field } from "./ui";

export const EMPTY_LECTURER: Omit<Lecturer, "id"> = {
  name: "", department: "", email: null, phone: null, office: "", office_hours: "",
};

/** Creates a lecturer (no id) or updates one. Used by the admin directory and the lecturer's own profile. */
export function LecturerForm({ lecturer, onSaved, submitLabel = "حفظ" }: {
  lecturer: Partial<Lecturer>;
  onSaved: () => void | Promise<void>;
  submitLabel?: string;
}) {
  const { session, me } = useSession();
  const [form, setForm] = useState({ ...EMPTY_LECTURER, ...lecturer });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [saved, setSaved] = useState(false);

  const set = (key: keyof typeof form) => (e: { target: { value: string } }) => {
    setSaved(false);
    setForm({ ...form, [key]: e.target.value });
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const fields = {
      name: form.name.trim(),
      department: form.department.trim(),
      email: form.email?.trim() || null,
      phone: form.phone?.trim() || null,
      office: form.office.trim(),
      office_hours: form.office_hours.trim(),
      updated_by: session!.user.id,
      updated_at: new Date().toISOString(),
    };
    const { error } = lecturer.id
      ? await supabase.from("lecturers").update(fields).eq("id", lecturer.id)
      : await supabase.from("lecturers").insert({ ...fields, created_by: session!.user.id, university_id: me!.university_id });
    setBusy(false);
    if (error) {
      setError(error.code === "23505" ? "فيه دكتور بنفس الاسم" : translateError(error.message));
      return;
    }
    setSaved(true);
    await onSaved();
  };

  return (
    <form className="form-grid" onSubmit={submit}>
      <Field label="الاسم"><input required minLength={3} maxLength={120} value={form.name} onChange={set("name")} /></Field>
      <Field label="القسم"><input maxLength={120} value={form.department} onChange={set("department")} /></Field>
      <Field label="البريد"><input type="email" dir="ltr" value={form.email ?? ""} onChange={set("email")} /></Field>
      <Field label="الهاتف / التحويلة"><input dir="ltr" maxLength={25} value={form.phone ?? ""} onChange={set("phone")} /></Field>
      <Field label="المكتب"><input maxLength={120} value={form.office} onChange={set("office")} /></Field>
      <Field label="الساعات المكتبية" hint="مثال: الأحد والثلاثاء ١٠-١٢">
        <input maxLength={300} value={form.office_hours} onChange={set("office_hours")} />
      </Field>
      <div className="row">
        <button className="btn btn-primary" disabled={busy}>{busy ? "…" : submitLabel}</button>
        {saved && <span className="muted">تم الحفظ ✓</span>}
      </div>
      <ErrorNote message={error} />
    </form>
  );
}
