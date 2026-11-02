import { Navigate, createBrowserRouter } from "react-router-dom";
import { AccountPage, ConsentOnboardingPage, DashboardPage, NotificationsPage, ReportPage } from "../features/account/AccountPages";
import { LoginScreen, StaffLoginScreen } from "../features/auth/LoginScreen";
import { GoogleCallbackPage } from "../features/auth/GoogleCallbackPage";
import { BookPage } from "../features/booking/BookPage";
import { BookingDetailPage, MyBookingsPage } from "../features/booking/BookingPages";
import { ConversationPage } from "../features/chat/ConversationPage";
import {
  LibraryAdminPage, OrganizationsAdminPage, ProvidersAdminPage, ReportsAdminPage, StaffIndex, StaffLayout, UsersAdminPage,
  VerificationQueuePage,
} from "../features/coordinator-portal/StaffPortal";
import { RuqyahDuasAdminPage } from "../features/coordinator-portal/RuqyahDuasAdmin";
import { CompanionPlansAdminPage, CompanionStatsPage } from "../features/coordinator-portal/CompanionAdmin";
import { DirectoryPage, OrganizationPage, ProviderPage } from "../features/directory/DirectoryPages";
import { FavoritesPage, LibraryPage, PublicSharePage } from "../features/library/LibraryPages";
import { RuqyahGuidePage } from "../features/ruqyah/RuqyahPages";
import { RuqyahHome } from "../features/ruqyah/RuqyahHome";
import { LegacyCollectionRedirect, WirdPage } from "../features/ruqyah/WirdPage";
import { MyRecommendationsPage } from "../features/patient-care/MyRecommendations";
import { CaseNoteEditor, RecommendationComposer } from "../features/patient-care/ProviderEditors";
import {
  OfferingsPage, ProviderBookingWorkspace, ProviderBookingsPage, ProviderPortalLayout, ProviderProfilePage, SlotsPage,
} from "../features/provider-portal/ProviderPortal";
import { ProviderUpgradePage } from "../features/provider-upgrade/ProviderUpgradePage";
import { ProviderInvitePage } from "../features/provider-upgrade/ProviderInvitePage";
import { ProviderInvitationsPage } from "../features/coordinator-portal/ProviderInvitations";
import { CitiesAdminPage } from "../features/coordinator-portal/CitiesAdmin";
import { HomePage } from "../features/public/HomePage";
import { SakinaPage } from "../features/companion/SakinaPage";
import { AboutVerificationPage, PrivacyPage, TermsPage } from "../features/public/StaticPages";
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
      { path: "/directory", element: <DirectoryPage /> },
      { path: "/providers/:id", element: <ProviderPage /> },
      { path: "/organizations/:id", element: <OrganizationPage /> },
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
      { path: "/about-verification", element: <AboutVerificationPage /> },
      { path: "/terms", element: <TermsPage /> },
      { path: "/privacy", element: <PrivacyPage /> },

      { path: "/onboarding/consent", element: auth(<ConsentOnboardingPage />) },
      { path: "/dashboard", element: auth(<DashboardPage />) },
      { path: "/account", element: auth(<AccountPage />) },
      { path: "/notifications", element: auth(<NotificationsPage />) },
      { path: "/report", element: auth(<ReportPage />) },
      { path: "/book/:providerId", element: auth(<BookPage />) },
      { path: "/bookings", element: auth(<MyBookingsPage />) },
      { path: "/bookings/:id", element: auth(<BookingDetailPage />) },
      { path: "/conversations/:id", element: auth(<ConversationPage />) },
      { path: "/recommendations", element: auth(<MyRecommendationsPage />) },
      // «استمع» عام كالتطبيق (الخادم يخدم المكتبة المنشورة بلا دخول)؛ الدخول يُطلب عند المفضلة فقط
      { path: "/library", element: <LibraryPage /> },
      { path: "/favorites", element: auth(<FavoritesPage />) },
      { path: "/provider-upgrade", element: auth(<ProviderUpgradePage />) },
      { path: "/provider-invite", element: auth(<ProviderInvitePage />) },

      // بوابة المختص — المستفيد لا يصل لـ CaseNoteEditor حتى بالرابط المباشر
      {
        path: "/provider",
        element: auth(<RequireRole roles={["Practitioner"]}><ProviderPortalLayout /></RequireRole>),
        children: [
          { index: true, element: <ProviderProfilePage /> },
          { path: "offerings", element: <OfferingsPage /> },
          { path: "slots", element: <SlotsPage /> },
          { path: "bookings", element: <ProviderBookingsPage /> },
          { path: "bookings/:id", element: <ProviderBookingWorkspace /> },
          { path: "bookings/:id/private-note", element: <CaseNoteEditor /> },
          { path: "bookings/:id/recommend", element: <RecommendationComposer /> },
        ],
      },

      {
        path: "/staff",
        element: auth(
          <RequireRole roles={["Coordinator", "ContentManager", "SystemAdmin", "PrivacySecurityOfficer"]}>
            <StaffLayout />
          </RequireRole>,
        ),
        children: [
          { index: true, element: <StaffIndex /> },
          { path: "verifications", element: <RequireRole roles={["Coordinator"]}><VerificationQueuePage /></RequireRole> },
          { path: "organizations", element: <RequireRole roles={["Coordinator"]}><OrganizationsAdminPage /></RequireRole> },
          { path: "providers", element: <RequireRole roles={["Coordinator"]}><ProvidersAdminPage /></RequireRole> },
          { path: "provider-invitations", element: <RequireRole roles={["Coordinator"]}><ProviderInvitationsPage /></RequireRole> },
          { path: "cities", element: <RequireRole roles={["Coordinator"]}><CitiesAdminPage /></RequireRole> },
          { path: "reports", element: <RequireRole roles={["Coordinator"]}><ReportsAdminPage /></RequireRole> },
          { path: "library", element: <RequireRole roles={["ContentManager", "SystemAdmin"]}><LibraryAdminPage /></RequireRole> },
          { path: "duas", element: <RequireRole roles={["ContentManager"]}><RuqyahDuasAdminPage /></RequireRole> },
          { path: "companion-plans", element: <RequireRole roles={["ContentManager"]}><CompanionPlansAdminPage /></RequireRole> },
          { path: "companion-stats", element: <RequireRole roles={["ContentManager", "Coordinator"]}><CompanionStatsPage /></RequireRole> },
          { path: "users", element: <RequireRole roles={["SystemAdmin"]}><UsersAdminPage /></RequireRole> },
        ],
      },
      // روابط الإشعارات القديمة
      { path: "/coordinator/*", element: <Navigate to="/staff" replace /> },
      { path: "*", element: <NotFoundPage /> },
    ],
  },
]);
