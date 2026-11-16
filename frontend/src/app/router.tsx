import { Navigate, createBrowserRouter } from "react-router-dom";
import { AccountPage, ConsentOnboardingPage } from "../features/account/AccountPages";
import { LoginScreen, StaffLoginScreen } from "../features/auth/LoginScreen";
import { GoogleCallbackPage } from "../features/auth/GoogleCallbackPage";
import { LibraryAdminPage, StaffIndex, StaffLayout, UsersAdminPage } from "../features/coordinator-portal/StaffPortal";
import { RuqyahDuasAdminPage } from "../features/coordinator-portal/RuqyahDuasAdmin";
import { CompanionPlansAdminPage, CompanionStatsPage } from "../features/coordinator-portal/CompanionAdmin";
import { FavoritesPage, LibraryPage, PublicSharePage } from "../features/library/LibraryPages";
import { RuqyahGuidePage } from "../features/ruqyah/RuqyahPages";
import { RuqyahHome } from "../features/ruqyah/RuqyahHome";
import { LegacyCollectionRedirect, WirdPage } from "../features/ruqyah/WirdPage";
import { HomePage } from "../features/public/HomePage";
import { SakinaPage } from "../features/companion/SakinaPage";
import { PrivacyPage, TermsPage } from "../features/public/StaticPages";
import { RequireAuth, RequireRole } from "./guards";
import { AppLayout, PublicShareLayout } from "./layout/AppLayout";
import { NotFoundPage } from "./NotFoundPage";

const auth = (el: React.ReactNode) => <RequireAuth>{el}</RequireAuth>;

export const router = createBrowserRouter([
  // شاشة الدخول بتخطيط مستقل (المصباح)
  { path: "/login", element: <LoginScreen /> },
  // فريق العمل: بريد + تحقق ثنائي (ADR-0010) — غير مربوطة بأي واجهة عامة
  { path: "/staff/login", element: <StaffLoginScreen /> },

  // وضع السكينة: شاشة مستقلة خافتة بلا أي عنصر واجهة آخر — تعمل دون إنترنت (docs/adr/0022)
  { path: "/sakina", element: <SakinaPage /> },
  // الورد بالعدّاد: شاشة كاملة فوق الأبواب كالتطبيق — ذكر واحد في الشاشة، قراءة واستماع وعدّ
  { path: "/wird/:collectionId", element: <WirdPage /> },

  // صفحة المشاركة العامة: خارج أي حارس، بلا عناصر الواجهة المصادَقة (10 §10.7)
  { element: <PublicShareLayout />, children: [{ path: "/public/shared/:shortCode", element: <PublicSharePage /> }] },

  {
    element: <AppLayout />,
    children: [
      // كالتطبيق: يُفتح على «اليوم»؛ صفحة التعريف القديمة باقية على /welcome
      { path: "/", element: <Navigate to="/today" replace /> },
      { path: "/welcome", element: <HomePage /> },
      // الويب يدخل بجوجل فقط؛ روابط التسجيل القديمة تذهب لشاشة الدخول
      { path: "/register", element: <Navigate to="/login" replace /> },
      { path: "/auth/callback", element: <GoogleCallbackPage /> },
      // الرقية والتحصين المكتوبة: عامة بلا تسجيل (محتوى ثابت، لا بيانات مستخدم)
      // باب «الرقية» v2 كالتطبيق
      { path: "/ruqyah", element: <RuqyahHome /> },
      { path: "/ruqyah/guide/:guideId", element: <RuqyahGuidePage /> },
      // أدلة «توعية وتحذير» برابطها في باب الوعي (كتطبيق Flutter والمساعد)، ورابطها تحت /ruqyah يعمل أيضاً
      { path: "/awareness/guide/:guideId", element: <RuqyahGuidePage /> },
      // الروابط القديمة (والتذكيرات) لمجموعة بعينها تفتح الورد بالعدّاد، كالتطبيق
      { path: "/ruqyah/:collectionId", element: <LegacyCollectionRedirect /> },
      // رفيق السكينة اليومي — بلا تسجيل دخول، محلي على الجهاز (docs/adr/0022)
      // تُحمَّل عند الطلب؛ السكينة وحدها محمّلة مسبقاً لتعمل فوراً ودون إنترنت
      // «اليوم» v2 كالتطبيق، ومهام الخطة اليومية في /plan
      { path: "/today", lazy: () => import("../features/companion/TodayHome").then((m) => ({ Component: m.TodayHome })) },
      { path: "/plan", lazy: () => import("../features/companion/ProgramPages").then((m) => ({ Component: m.TodayPage })) },
      { path: "/programs", lazy: () => import("../features/companion/ProgramPages").then((m) => ({ Component: m.ProgramsPage })) },
      { path: "/programs/:id", lazy: () => import("../features/companion/ProgramPages").then((m) => ({ Component: m.ProgramDetailPage })) },
      { path: "/self-ruqyah", lazy: () => import("../features/companion/SelfRuqyahPage").then((m) => ({ Component: m.SelfRuqyahPage })) },
      { path: "/journal", lazy: () => import("../features/companion/JournalPage").then((m) => ({ Component: m.JournalPage })) },
      { path: "/awareness", lazy: () => import("../features/companion/AwarenessPages").then((m) => ({ Component: m.AwarenessPage })) },
      { path: "/awareness/quiz", lazy: () => import("../features/companion/AwarenessPages").then((m) => ({ Component: m.QuizPage })) },
      { path: "/reminders", lazy: () => import("../features/ruqyah/ReminderWidgets").then((m) => ({ Component: m.RemindersPage })) },
      { path: "/privacy-mode", lazy: () => import("../features/companion/PrivacyModePage").then((m) => ({ Component: m.PrivacyModePage })) },
      { path: "/terms", element: <TermsPage /> },
      { path: "/privacy", element: <PrivacyPage /> },

      { path: "/onboarding/consent", element: auth(<ConsentOnboardingPage />) },
      { path: "/account", element: auth(<AccountPage />) },
      // «استمع» عام كالتطبيق (الخادم يخدم المكتبة المنشورة بلا دخول)؛ الدخول يُطلب عند المفضلة فقط
      { path: "/library", element: <LibraryPage /> },
      { path: "/favorites", element: auth(<FavoritesPage />) },

      {
        path: "/staff",
        element: auth(
          <RequireRole roles={["Coordinator", "ContentManager", "SystemAdmin", "PrivacySecurityOfficer"]}>
            <StaffLayout />
          </RequireRole>,
        ),
        children: [
          { index: true, element: <StaffIndex /> },
          { path: "library", element: <RequireRole roles={["ContentManager", "SystemAdmin"]}><LibraryAdminPage /></RequireRole> },
          { path: "duas", element: <RequireRole roles={["ContentManager"]}><RuqyahDuasAdminPage /></RequireRole> },
          { path: "companion-plans", element: <RequireRole roles={["ContentManager"]}><CompanionPlansAdminPage /></RequireRole> },
          { path: "companion-stats", element: <RequireRole roles={["ContentManager", "Coordinator"]}><CompanionStatsPage /></RequireRole> },
          { path: "users", element: <RequireRole roles={["SystemAdmin"]}><UsersAdminPage /></RequireRole> },
        ],
      },
      // روابط «شيخ موثوق» القديمة (ADR-0027) وروابط الإشعارات القديمة تعود إلى «اليوم»
      { path: "/directory/*", element: <Navigate to="/today" replace /> },
      { path: "/providers/*", element: <Navigate to="/today" replace /> },
      { path: "/organizations/*", element: <Navigate to="/today" replace /> },
      { path: "/book/*", element: <Navigate to="/today" replace /> },
      { path: "/bookings/*", element: <Navigate to="/today" replace /> },
      { path: "/bookings", element: <Navigate to="/today" replace /> },
      { path: "/conversations/*", element: <Navigate to="/today" replace /> },
      { path: "/recommendations", element: <Navigate to="/today" replace /> },
      { path: "/notifications", element: <Navigate to="/today" replace /> },
      { path: "/dashboard", element: <Navigate to="/today" replace /> },
      { path: "/provider/*", element: <Navigate to="/today" replace /> },
      { path: "/provider-upgrade", element: <Navigate to="/today" replace /> },
      { path: "/provider-invite", element: <Navigate to="/today" replace /> },
      { path: "/coordinator/*", element: <Navigate to="/staff" replace /> },
      { path: "*", element: <NotFoundPage /> },
    ],
  },
]);
