import { useEffect, useState } from "react";
import { ActionButton, Badge, Card, Empty, ErrorNote, Field, Loading, Page, Tabs } from "../components/ui";
import { formatDate, formatSize, KIND_LABELS, STATUS_LABELS, VERDICT_LABELS } from "../lib/format";
import { rpc, runReviewWorker, supabase } from "../lib/supabase";
import type { QueueItem, ReviewStatus } from "../lib/types";
import { useAsync } from "../lib/useAsync";

type Filter = "waiting" | "approved" | "rejected";

export function ReviewQueue() {
  const [filter, setFilter] = useState<Filter>("waiting");
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const { data, error, loading, reload } = useAsync(
    () => rpc<QueueItem[]>("review_queue", { p_status: filter === "waiting" ? null : filter, p_limit: 200 }),
    [filter],
  );

  const items = data ?? [];
  const selected = items.find((i) => i.id === selectedId) ?? items[0] ?? null;

  const afterDecision = async () => {
    setSelectedId(null);
    await reload();
  };

  return (
    <Page title="لجنة المراجعة" actions={
      <ActionButton onClick={async () => { await runReviewWorker(); await reload(); }}>شغل الفحص الآن</ActionButton>
    }>
      <p className="muted">
        كل ملف يرفعه طالب يمر أول شي على الفحص التلقائي. إذا كان متأكد يقبله أو يرفضه مباشرة، وإذا ما كان متأكد
        يوصل هنا لقرار اللجنة. صاحب الملف يوصله إيميل بالنتيجة.
      </p>
      <Tabs value={filter} onChange={(v) => { setFilter(v); setSelectedId(null); }} options={[
        { value: "waiting", label: "بانتظار القرار", count: filter === "waiting" ? items.length : undefined },
        { value: "approved", label: "المقبولة" },
        { value: "rejected", label: "المرفوضة" },
      ]} />
      <ErrorNote message={error} />
      {loading && !data ? <Loading /> : items.length === 0 ? (
        <Empty>{filter === "waiting" ? "ما فيه ملفات تنتظر المراجعة 👌" : "ما فيه شي هنا."}</Empty>
      ) : (
        <div className="split">
          <ul className="list">
            {items.map((item) => (
              <li key={item.id}>
                <button className={item.id === selected?.id ? "list-item active" : "list-item"} onClick={() => setSelectedId(item.id)}>
                  <div className="list-title">{item.title}</div>
                  <div className="list-meta">
                    <span>{item.course_code}</span>
                    <span>{KIND_LABELS[item.kind] ?? item.kind}</span>
                    <StatusBadge status={item.review_status} />
                  </div>
                </button>
              </li>
            ))}
          </ul>
          {selected && <ReviewPanel key={selected.id} item={selected} onDone={afterDecision} />}
        </div>
      )}
    </Page>
  );
}

function StatusBadge({ status }: { status: ReviewStatus }) {
  const tone = status === "approved" ? "good" : status === "rejected" ? "bad" : status === "needs_review" ? "warn" : "info";
  return <Badge tone={tone}>{STATUS_LABELS[status]}</Badge>;
}

function ReviewPanel({ item, onDone }: { item: QueueItem; onDone: () => Promise<void> }) {
  const [note, setNote] = useState(item.review_note ?? "");
  const fileUrl = useSignedUrl(item.storage_path);
  const decide = (decision: "approve" | "reject" | "reopen") => async () => {
    await rpc("review_resource", { p_resource: item.id, p_decision: decision, p_note: note });
    await onDone();
  };
  const waiting = item.review_status === "pending" || item.review_status === "needs_review";

  return (
    <Card className="panel">
      <h2 className="card-title">{item.title}</h2>
      <dl className="details">
        <dt>المادة</dt><dd>{item.course_code} · {item.library_title}</dd>
        <dt>النوع</dt><dd>{KIND_LABELS[item.kind] ?? item.kind}</dd>
        <dt>رفعه</dt><dd dir="ltr">{item.uploader_email ?? "—"}</dd>
        <dt>التاريخ</dt><dd>{formatDate(item.created_at)}</dd>
        {item.size_bytes != null && (<><dt>الحجم</dt><dd>{formatSize(item.size_bytes)}</dd></>)}
        {item.description && (<><dt>الوصف</dt><dd>{item.description}</dd></>)}
        <dt>الحالة</dt><dd><StatusBadge status={item.review_status} /></dd>
      </dl>

      {item.check_verdict && (
        <div className="check-box">
          <strong>نتيجة الفحص التلقائي:</strong> {VERDICT_LABELS[item.check_verdict]}
          {item.check_confidence != null && <> · الثقة {Math.round(item.check_confidence * 100)}%</>}
          {item.check_reason && <div className="muted">{item.check_reason}</div>}
        </div>
      )}

      <Preview item={item} fileUrl={fileUrl} />

      <Field label={waiting ? "ملاحظة لصاحب الملف (مطلوبة عند الرفض)" : "ملاحظة"}>
        <textarea rows={2} value={note} onChange={(e) => setNote(e.target.value)} maxLength={500} />
      </Field>
      <div className="row">
        {item.review_status !== "approved" && <ActionButton variant="good" onClick={decide("approve")}>قبول ونشر</ActionButton>}
        {item.review_status !== "rejected" && <ActionButton variant="danger" onClick={decide("reject")}>رفض</ActionButton>}
        {!waiting && <ActionButton onClick={decide("reopen")}>إرجاع للمراجعة</ActionButton>}
      </div>
    </Card>
  );
}

function Preview({ item, fileUrl }: { item: QueueItem; fileUrl: string | null }) {
  if (item.url) {
    return <p><a href={item.url} target="_blank" rel="noreferrer noopener" dir="ltr">{item.url}</a></p>;
  }
  if (!item.storage_path) return null;
  if (!fileUrl) return <Loading />;
  if (item.mime_type === "application/pdf") {
    return <iframe className="preview" src={fileUrl} title={item.title} />;
  }
  if (item.mime_type?.startsWith("image/")) {
    return <img className="preview-image" src={fileUrl} alt={item.title} />;
  }
  return <p><a className="btn btn-secondary" href={fileUrl} target="_blank" rel="noreferrer noopener">تحميل الملف</a></p>;
}

/** Short-lived link to a private file in the hub bucket. */
function useSignedUrl(path: string | null): string | null {
  const [url, setUrl] = useState<string | null>(null);
  useEffect(() => {
    setUrl(null);
    if (!path) return;
    let cancelled = false;
    supabase.storage.from("hub").createSignedUrl(path, 600).then(({ data }) => {
      if (!cancelled) setUrl(data?.signedUrl ?? null);
    });
    return () => {
      cancelled = true;
    };
  }, [path]);
  return url;
}
