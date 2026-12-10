import { useState, type FormEvent } from "react";
import { TestimonialsSection } from "../components/sections/TestimonialsSection";
import { ErrorNote, Field } from "../components/ui";
import { useSession } from "../lib/session";
import { supabase } from "../lib/supabase";

/** Email one-time code sign-in. Staff are added by an admin; anyone else sees NoAccess after signing in. */
export function Login() {
  const [email, setEmail] = useState("");
  const [code, setCode] = useState("");
  const [step, setStep] = useState<"email" | "code">("email");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const sendCode = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    // The email carries both a 6-digit code and a link; the link brings the user back to this page signed in.
    const { error } = await supabase.auth.signInWithOtp({
      email: email.trim().toLowerCase(),
      options: { emailRedirectTo: window.location.origin + window.location.pathname },
    });
    setBusy(false);
    if (error) setError("ما قدرنا نرسل الرمز. تأكد من البريد وحاول بعد دقيقة.");
    else setStep("code");
  };

  const verify = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const { error } = await supabase.auth.verifyOtp({ email: email.trim().toLowerCase(), token: code.trim(), type: "email" });
    setBusy(false);
    if (error) setError("الرمز غير صحيح أو انتهت صلاحيته.");
  };

  return (
    <>
      <div className="login">
        <div className="login-card">
          <h1>لوحة Unio</h1>
          <p className="muted">للإدارة، لجنة المراجعة، وأعضاء هيئة التدريس.</p>
          {step === "email" ? (
            <form onSubmit={sendCode}>
              <Field label="البريد الإلكتروني">
                <input type="email" required autoFocus value={email} onChange={(e) => setEmail(e.target.value)} dir="ltr" />
              </Field>
              <button className="btn btn-primary wide" disabled={busy}>{busy ? "…" : "أرسل رمز الدخول"}</button>
            </form>
          ) : (
            <form onSubmit={verify}>
              <p>أرسلنا إلى <strong dir="ltr">{email}</strong> رمز من ٦ أرقام. اكتبه هنا، أو اضغط رابط الدخول في الإيميل.</p>
              <Field label="رمز الدخول">
                <input inputMode="numeric" autoComplete="one-time-code" required autoFocus value={code}
                  onChange={(e) => setCode(e.target.value)} dir="ltr" maxLength={10} />
              </Field>
              <button className="btn btn-primary wide" disabled={busy}>{busy ? "…" : "دخول"}</button>
              <button type="button" className="btn btn-link" onClick={() => setStep("email")}>تغيير البريد</button>
            </form>
          )}
          <ErrorNote message={error} />
        </div>
      </div>
      <TestimonialsSection />
    </>
  );
}

export function NoAccess() {
  const { session, signOut } = useSession();
  return (
    <div className="login">
      <div className="login-card">
        <h1>ما عندك صلاحية</h1>
        <p>
          الحساب <strong dir="ltr">{session?.user.email}</strong> غير مضاف في اللوحة. اطلب من مدير النظام يضيفك، وبعدها
          ادخل بنفس البريد.
        </p>
        <button className="btn btn-secondary" onClick={signOut}>تسجيل الخروج</button>
      </div>
    </div>
  );
}
