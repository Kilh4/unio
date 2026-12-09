import { HashRouter, Navigate, Route, Routes } from "react-router-dom";
import { Layout } from "./components/Layout";
import { Loading } from "./components/ui";
import { useSession } from "./lib/session";
import type { StaffRole } from "./lib/types";
import { Announcements } from "./pages/Announcements";
import { AuditLog } from "./pages/AuditLog";
import { Emails } from "./pages/Emails";
import { Lecturers } from "./pages/Lecturers";
import { Libraries } from "./pages/Libraries";
import { Login, NoAccess } from "./pages/Login";
import { Moderation } from "./pages/Moderation";
import { MyCourses } from "./pages/lecturer/MyCourses";
import { MyProfile } from "./pages/lecturer/MyProfile";
import { MyRatings } from "./pages/lecturer/MyRatings";
import { Overview } from "./pages/Overview";
import { ReviewQueue } from "./pages/ReviewQueue";
import { Settings } from "./pages/Settings";
import { Staff } from "./pages/Staff";

// Hash routing keeps deep links working on static hosting (GitHub Pages) without server rewrites.
export function App() {
  const { session, me, ready } = useSession();
  if (!ready) return <Loading />;
  if (!session) return <Login />;
  if (!me) return <NoAccess />;

  const allow = (roles: StaffRole[], element: JSX.Element) => (roles.includes(me.role) ? element : <Navigate to="/" />);
  const home = me.role === "lecturer" ? <Navigate to="/me" /> : <Overview />;

  return (
    <HashRouter>
      <Routes>
        <Route element={<Layout />}>
          <Route index element={home} />
          <Route path="review" element={allow(["admin", "reviewer"], <ReviewQueue />)} />
          <Route path="libraries" element={allow(["admin", "reviewer"], <Libraries />)} />
          <Route path="moderation" element={allow(["admin"], <Moderation />)} />
          <Route path="lecturers" element={allow(["admin"], <Lecturers />)} />
          <Route path="announcements" element={allow(["admin", "lecturer"], <Announcements />)} />
          <Route path="staff" element={allow(["admin"], <Staff />)} />
          <Route path="emails" element={allow(["admin"], <Emails />)} />
          <Route path="settings" element={allow(["admin"], <Settings />)} />
          <Route path="audit" element={allow(["admin"], <AuditLog />)} />
          <Route path="me" element={allow(["lecturer"], <MyProfile />)} />
          <Route path="my-ratings" element={allow(["lecturer"], <MyRatings />)} />
          <Route path="my-courses" element={allow(["lecturer", "admin"], <MyCourses />)} />
          <Route path="*" element={<Navigate to="/" />} />
        </Route>
      </Routes>
    </HashRouter>
  );
}
