import { Card, Empty, ErrorNote, Loading, Page, Stat } from "../../components/ui";
import { formatDate } from "../../lib/format";
import { useSession } from "../../lib/session";
import { rpc } from "../../lib/supabase";
import { useAsync } from "../../lib/useAsync";

interface Summary { lecturer_id: string; ratings: number; explanation: number; grading: number; manner: number }
interface Review { explanation: number; grading: number; manner: number; course_code: string | null; comment: string; created_at: string }

export function MyRatings() {
  const { me } = useSession();
  const lecturerId = me?.lecturer_id;
  const { data, error, loading } = useAsync(async () => {
    if (!lecturerId) return null;
    const [summaries, reviews] = await Promise.all([
      rpc<Summary[]>("university_lecturer_summaries", { p_university: me!.university_id }),
      rpc<Review[]>("lecturer_reviews", { p_lecturer: lecturerId }),
    ]);
    return { summary: summaries.find((s) => s.lecturer_id === lecturerId) ?? null, reviews };
  }, [lecturerId]);

  if (!lecturerId) return <Page title="تقييماتي"><Empty>حسابك غير مربوط بملف دكتور بعد.</Empty></Page>;
  if (loading && !data) return <Page title="تقييماتي"><Loading /></Page>;
  const comments = (data?.reviews ?? []).filter((r) => r.comment);

  return (
    <Page title="تقييماتي">
      <p className="muted">التقييمات من الطلاب بدون أسماء، من ١ إلى ٥.</p>
      <ErrorNote message={error} />
      {!data?.summary ? <Empty>ما وصلك تقييمات بعد.</Empty> : (
        <>
          <div className="stats">
            <Stat label="الشرح" value={data.summary.explanation} />
            <Stat label="الدرجات" value={data.summary.grading} />
            <Stat label="الأسلوب" value={data.summary.manner} />
            <Stat label="عدد التقييمات" value={data.summary.ratings} />
          </div>
          <Card title="التعليقات">
            {comments.length === 0 ? <Empty>ما فيه تعليقات مكتوبة.</Empty> : (
              <ul className="plain">
                {comments.map((r, i) => (
                  <li key={i} className="comment">
                    <p className="pre">{r.comment}</p>
                    <div className="list-meta">
                      {r.course_code && <span>{r.course_code}</span>}
                      <span>{formatDate(r.created_at)}</span>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </Card>
        </>
      )}
    </Page>
  );
}
