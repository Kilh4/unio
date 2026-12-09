import { useState } from "react";
import { ActionButton, Badge, Empty, ErrorNote, Loading, Page, Tabs } from "../components/ui";
import { formatDate } from "../lib/format";
import { rpc } from "../lib/supabase";
import { useAsync } from "../lib/useAsync";

type Section = "posts" | "listings" | "ratings";

interface PostRow { id: string; course_code: string | null; body: string; is_hidden: boolean; reports_count: number; created_at: string }
interface ListingRow {
  id: string; title: string; details: string; price: number; category: string; contact: string;
  is_sold: boolean; is_hidden: boolean; reports_count: number; created_at: string;
}
interface RatingRow {
  lecturer_id: string; user_key: string; lecturer_name: string; explanation: number; grading: number; manner: number;
  course_code: string | null; comment: string; is_hidden: boolean; created_at: string;
}

export function Moderation() {
  const [section, setSection] = useState<Section>("posts");
  const [onlyFlagged, setOnlyFlagged] = useState(true);
  return (
    <Page title="الإشراف على المحتوى">
      <p className="muted">أي منشور أو إعلان يوصله ٣ بلاغات ينخفي تلقائياً. من هنا تقدر تراجعه وتظهره أو تحذفه. هوية الكاتب ما تظهر.</p>
      <Tabs value={section} onChange={setSection} options={[
        { value: "posts", label: "مجتمع الطلاب" },
        { value: "listings", label: "حراج الجامعة" },
        { value: "ratings", label: "تعليقات تقييم الدكاترة" },
      ]} />
      {section !== "ratings" && (
        <label className="check">
          <input type="checkbox" checked={onlyFlagged} onChange={(e) => setOnlyFlagged(e.target.checked)} />
          المبلغ عنها والمخفية فقط
        </label>
      )}
      {section === "posts" && <Posts onlyFlagged={onlyFlagged} />}
      {section === "listings" && <Listings onlyFlagged={onlyFlagged} />}
      {section === "ratings" && <Ratings />}
    </Page>
  );
}

function ModerationButtons({ target, id, hidden, onDone }: { target: string; id: string; hidden: boolean; onDone: () => Promise<void> }) {
  const act = (action: "hide" | "show" | "delete") => async () => {
    await rpc("admin_moderate", { p_target: target, p_id: id, p_action: action });
    await onDone();
  };
  return (
    <div className="row">
      {hidden ? <ActionButton onClick={act("show")}>إظهار</ActionButton> : <ActionButton onClick={act("hide")}>إخفاء</ActionButton>}
      <ActionButton variant="danger" confirm="حذف نهائي؟" onClick={act("delete")}>حذف</ActionButton>
    </div>
  );
}

function Posts({ onlyFlagged }: { onlyFlagged: boolean }) {
  const { data, error, loading, reload } = useAsync(() => rpc<PostRow[]>("admin_posts", { p_only_flagged: onlyFlagged }), [onlyFlagged]);
  if (loading && !data) return <Loading />;
  return (
    <>
      <ErrorNote message={error} />
      {(data ?? []).length === 0 ? <Empty>ما فيه شي يحتاج إشراف.</Empty> : (
        <div className="cards">
          {data!.map((p) => (
            <div key={p.id} className={`item-card ${p.is_hidden ? "dim" : ""}`}>
              <p className="pre">{p.body}</p>
              <div className="list-meta">
                {p.course_code && <span>{p.course_code}</span>}
                <span>{formatDate(p.created_at)}</span>
                {p.reports_count > 0 && <Badge tone="warn">{p.reports_count} بلاغ</Badge>}
                {p.is_hidden && <Badge>مخفي</Badge>}
              </div>
              <ModerationButtons target="post" id={p.id} hidden={p.is_hidden} onDone={reload} />
            </div>
          ))}
        </div>
      )}
    </>
  );
}

function Listings({ onlyFlagged }: { onlyFlagged: boolean }) {
  const { data, error, loading, reload } = useAsync(() => rpc<ListingRow[]>("admin_listings", { p_only_flagged: onlyFlagged }), [onlyFlagged]);
  if (loading && !data) return <Loading />;
  return (
    <>
      <ErrorNote message={error} />
      {(data ?? []).length === 0 ? <Empty>ما فيه شي يحتاج إشراف.</Empty> : (
        <div className="cards">
          {data!.map((l) => (
            <div key={l.id} className={`item-card ${l.is_hidden ? "dim" : ""}`}>
              <strong>{l.title}</strong>
              <p className="pre">{l.details}</p>
              <div className="list-meta">
                <span>{Number(l.price) === 0 ? "مجاناً" : `${l.price} ريال`}</span>
                <span dir="ltr">{l.contact}</span>
                <span>{formatDate(l.created_at)}</span>
                {l.is_sold && <Badge tone="info">مباع</Badge>}
                {l.reports_count > 0 && <Badge tone="warn">{l.reports_count} بلاغ</Badge>}
                {l.is_hidden && <Badge>مخفي</Badge>}
              </div>
              <ModerationButtons target="listing" id={l.id} hidden={l.is_hidden} onDone={reload} />
            </div>
          ))}
        </div>
      )}
    </>
  );
}

function Ratings() {
  const { data, error, loading, reload } = useAsync(() => rpc<RatingRow[]>("admin_ratings"));
  if (loading && !data) return <Loading />;
  return (
    <>
      <ErrorNote message={error} />
      {(data ?? []).length === 0 ? <Empty>ما فيه تعليقات.</Empty> : (
        <div className="cards">
          {data!.map((r) => (
            <div key={`${r.lecturer_id}:${r.user_key}`} className={`item-card ${r.is_hidden ? "dim" : ""}`}>
              <strong>{r.lecturer_name}</strong>
              <p className="pre">{r.comment}</p>
              <div className="list-meta">
                <span>الشرح {r.explanation}/5</span><span>الدرجات {r.grading}/5</span><span>الأسلوب {r.manner}/5</span>
                {r.course_code && <span>{r.course_code}</span>}
                <span>{formatDate(r.created_at)}</span>
                {r.is_hidden && <Badge>مخفي</Badge>}
              </div>
              <ModerationButtons target="rating" id={`${r.lecturer_id}:${r.user_key}`} hidden={r.is_hidden} onDone={reload} />
            </div>
          ))}
        </div>
      )}
    </>
  );
}
