import { Link } from "react-router-dom";
import { ActionButton, Card, ErrorNote, Loading, Page, Stat } from "../components/ui";
import { rpc, runReviewWorker } from "../lib/supabase";
import type { Overview as OverviewData } from "../lib/types";
import { useAsync } from "../lib/useAsync";

export function Overview() {
  const { data, error, loading, reload } = useAsync(() => rpc<OverviewData>("admin_overview"));

  const actions = (
    <ActionButton onClick={async () => { await runReviewWorker(); await reload(); }}>
      شغل الفحص الآن
    </ActionButton>
  );

  if (loading && !data) return <Page title="نظرة عامة"><Loading /></Page>;
  return (
    <Page title="نظرة عامة" actions={actions}>
      <ErrorNote message={error} />
      {data && (
        <>
          <div className="stats">
            <Stat label="بانتظار اللجنة" value={data.review_needs_human} tone={data.review_needs_human > 0 ? "warn" : undefined}
              hint={`${data.review_pending} بانتظار الفحص التلقائي`} />
            <Stat label="ملفات مقبولة" value={data.approved} tone="good" hint={`${data.rejected} مرفوض`} />
            <Stat label="قرارات الفحص التلقائي" value={data.auto_decided} />
            <Stat label="المستخدمين" value={data.users} hint={`+${data.users_7d} هذا الأسبوع`} />
            <Stat label="مكتبات المواد" value={data.libraries} hint={`${data.resources} ملف ورابط`} />
            <Stat label="الدكاترة" value={data.lecturers} hint={`${data.ratings} تقييم`} />
            <Stat label="منشورات المجتمع" value={data.posts} hint={`${data.posts_hidden} مخفي`} />
            <Stat label="إعلانات الحراج" value={data.listings} hint={`${data.listings_hidden} مخفي`} />
            <Stat label="إيميلات بالانتظار" value={data.emails_queued}
              tone={data.emails_failed > 0 ? "warn" : undefined} hint={`${data.emails_failed} فشل`} />
          </div>

          <Card title="الرفع خلال آخر أسبوعين">
            <UploadsChart days={data.uploads_by_day} />
          </Card>

          {data.review_needs_human > 0 && (
            <Card>
              <p>فيه {data.review_needs_human} ملف ينتظر قرار اللجنة. <Link to="/review">افتح قائمة المراجعة</Link></p>
            </Card>
          )}
        </>
      )}
    </Page>
  );
}

function UploadsChart({ days }: { days: { day: string; count: number }[] }) {
  const max = Math.max(1, ...days.map((d) => d.count));
  return (
    <div className="bars" role="img" aria-label="عدد الملفات المرفوعة لكل يوم">
      {days.map((d) => (
        <div key={d.day} className="bar-col" title={`${d.day}: ${d.count}`}>
          <span className="bar-value">{d.count || ""}</span>
          <div className="bar" style={{ height: `${(d.count / max) * 100}%` }} />
          <span className="bar-label">{d.day.slice(8, 10)}</span>
        </div>
      ))}
    </div>
  );
}
