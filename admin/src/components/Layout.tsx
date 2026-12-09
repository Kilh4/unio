import { NavLink, Outlet } from "react-router-dom";
import { ROLE_LABELS } from "../lib/format";
import { useSession } from "../lib/session";
import type { StaffRole } from "../lib/types";

interface NavItem {
  to: string;
  label: string;
  roles: StaffRole[];
}

const NAV: NavItem[] = [
  { to: "/", label: "نظرة عامة", roles: ["admin", "reviewer"] },
  { to: "/review", label: "لجنة المراجعة", roles: ["admin", "reviewer"] },
  { to: "/libraries", label: "مكتبات المواد", roles: ["admin", "reviewer"] },
  { to: "/moderation", label: "الإشراف على المحتوى", roles: ["admin"] },
  { to: "/lecturers", label: "دليل الدكاترة", roles: ["admin"] },
  { to: "/announcements", label: "الإعلانات", roles: ["admin", "lecturer"] },
  { to: "/staff", label: "الصلاحيات والموظفين", roles: ["admin"] },
  { to: "/emails", label: "سجل الإيميلات", roles: ["admin"] },
  { to: "/settings", label: "الإعدادات", roles: ["admin"] },
  { to: "/audit", label: "سجل العمليات", roles: ["admin"] },
  { to: "/me", label: "ملفي", roles: ["lecturer"] },
  { to: "/my-ratings", label: "تقييماتي", roles: ["lecturer"] },
  { to: "/my-courses", label: "موادي", roles: ["lecturer", "admin"] },
];

export function navFor(role: StaffRole): NavItem[] {
  return NAV.filter((item) => item.roles.includes(role));
}

export function Layout() {
  const { me, signOut } = useSession();
  if (!me) return null;
  return (
    <div className="shell">
      <aside className="sidebar">
        <div className="brand">Unio<span>لوحة التحكم</span></div>
        <nav>
          {navFor(me.role).map((item) => (
            <NavLink key={item.to} to={item.to} end className={({ isActive }) => (isActive ? "nav-link active" : "nav-link")}>
              {item.label}
            </NavLink>
          ))}
        </nav>
        <div className="sidebar-footer">
          <div className="who">
            <strong>{me.full_name || me.email}</strong>
            <span>{ROLE_LABELS[me.role]}</span>
          </div>
          <button className="btn btn-link" onClick={signOut}>تسجيل الخروج</button>
        </div>
      </aside>
      <main className="content">
        <Outlet />
      </main>
    </div>
  );
}
