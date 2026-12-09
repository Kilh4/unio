import { ActionButton, Card, ErrorNote, Loading, Page } from "../components/ui";
import { rpc, supabase } from "../lib/supabase";
import { useAsync } from "../lib/useAsync";
import { useState } from "react";

interface SettingDef {
  key: string;
  label: string;
  hint: string;
  type: "boolean" | "percent";
}

const SETTINGS: SettingDef[] = [
  { key: "auto_check_enabled", label: "تفعيل القرار التلقائي", type: "boolean",
    hint: "إذا انطفى، الفحص التلقائي يكتب رأيه فقط وكل الملفات تروح للجنة." },
  { key: "auto_approve_min_confidence", label: "أقل ثقة للقبول التلقائي", type: "percent",
    hint: "إذا كان الفحص واثق بهذه النسبة أو أكثر إن الملف مناسب، ينشر مباشرة." },
  { key: "auto_reject_min_confidence", label: "أقل ثقة للرفض التلقائي", type: "percent",
    hint: "إذا كان الفحص واثق بهذه النسبة أو أكثر إن الملف غير مناسب، يرفض مباشرة. خلها عالية." },
  { key: "notify_uploader", label: "إيميل لصاحب الملف بالنتيجة", type: "boolean", hint: "" },
  { key: "notify_reviewers", label: "إيميل للجنة لما يوصل ملف يحتاج مراجعة", type: "boolean", hint: "" },
];

export function Settings() {
  const { data, error, loading, reload } = useAsync(async () => {
    const { data, error } = await supabase.from("app_settings").select("key, value");
    if (error) throw error;
    return Object.fromEntries((data ?? []).map((r) => [r.key, r.value])) as Record<string, unknown>;
  });

  if (loading && !data) return <Page title="الإعدادات"><Loading /></Page>;
  return (
    <Page title="الإعدادات">
      <ErrorNote message={error} />
      <Card title="الفحص التلقائي والمراجعة">
        {SETTINGS.map((s) => <SettingRow key={s.key} def={s} value={data?.[s.key]} onSaved={reload} />)}
      </Card>
    </Page>
  );
}

function SettingRow({ def, value, onSaved }: { def: SettingDef; value: unknown; onSaved: () => Promise<void> }) {
  const [percent, setPercent] = useState(Math.round(Number(value ?? 0) * 100));
  const save = (next: unknown) => async () => {
    await rpc("admin_set_setting", { p_key: def.key, p_value: next });
    await onSaved();
  };
  return (
    <div className="setting">
      <div>
        <strong>{def.label}</strong>
        {def.hint && <div className="muted small">{def.hint}</div>}
      </div>
      {def.type === "boolean" ? (
        <ActionButton variant={value ? "good" : "secondary"} onClick={save(!value)}>{value ? "مفعل" : "متوقف"}</ActionButton>
      ) : (
        <div className="row">
          <input type="number" min={50} max={100} value={percent} onChange={(e) => setPercent(Number(e.target.value))} className="narrow" />%
          <ActionButton onClick={save(Math.min(100, Math.max(50, percent)) / 100)}>حفظ</ActionButton>
        </div>
      )}
    </div>
  );
}
