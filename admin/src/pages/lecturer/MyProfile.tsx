import { LecturerForm } from "../../components/LecturerForm";
import { Card, Empty, ErrorNote, Loading, Page } from "../../components/ui";
import { useSession } from "../../lib/session";
import { supabase } from "../../lib/supabase";
import type { Lecturer } from "../../lib/types";
import { useAsync } from "../../lib/useAsync";

export function MyProfile() {
  const { me } = useSession();
  const lecturerId = me?.lecturer_id;
  const { data, error, loading, reload } = useAsync(async () => {
    if (!lecturerId) return null;
    const { data, error } = await supabase.from("lecturers")
      .select("id, name, department, email, phone, office, office_hours").eq("id", lecturerId).single();
    if (error) throw error;
    return data as Lecturer;
  }, [lecturerId]);

  return (
    <Page title={`أهلاً ${me?.full_name || ""}`}>
      {!lecturerId ? (
        <Empty>حسابك غير مربوط بملف دكتور بعد. اطلب من مدير النظام يربطه من صفحة الصلاحيات.</Empty>
      ) : loading && !data ? <Loading /> : (
        <Card title="ملفي في دليل الدكاترة">
          <p className="muted">هذي المعلومات تظهر للطلاب في التطبيق. حدّث الساعات المكتبية كل فصل.</p>
          <ErrorNote message={error} />
          {data && <LecturerForm lecturer={data} onSaved={reload} />}
        </Card>
      )}
    </Page>
  );
}
