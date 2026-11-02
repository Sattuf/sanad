import { useQuery } from "@tanstack/react-query";
import { useEffect, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { Link, NavLink, Outlet, ScrollRestoration, useLocation, useNavigate } from "react-router-dom";
import { api } from "../../api/client";
import { STAFF_ROLES, useMe, useSignOut } from "../../api/hooks";
import type { AppNotification } from "@sanad/shared/api/types";
import { AdministrativeDisclaimerFooter } from "../../components/safety";
import { cx } from "../../lib/cx";
import { useRealtime } from "../../features/realtime/useRealtime";
import { useTheme } from "../theme";
import { applyDiscreet, quickExit, useDiscreet } from "../../stores/discreet";
import { AssistantButton } from "../../features/assistant/Assistant";
import { DOOR_ORDER, DoorTabs, doorHome, doorOf, useDoorLabel, type DoorId } from "./doors";

export function AppLayout() {
  useRealtime();
  useDiscreetMode();
  return (
    <div className="flex min-h-dvh flex-col">
      <a href="#main" className="sr-only focus:not-sr-only focus:absolute focus:start-2 focus:top-2 focus:z-50 focus:rounded-lg focus:bg-surface focus:px-3 focus:py-2">
        تخطَّ إلى المحتوى
      </a>
      <SiteHeader />
      <main id="main" className="mx-auto w-full max-w-6xl flex-1 px-4 py-8 pb-28 md:pb-8">
        <DoorTabs />
        <Outlet />
      </main>
      <div className="hidden md:block">
        <AdministrativeDisclaimerFooter />
      </div>
      <AssistantButton />
      <BottomDoors />
      <ScrollRestoration />
    </div>
  );
}

/** العنوان والأيقونة المحايدان + الخروج السريع بـ Esc مرتين. */
function useDiscreetMode() {
  const on = useDiscreet((s) => s.on);
  const last = useRef(0);
  useEffect(() => {
    applyDiscreet(on, "سند");
    if (!on) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      const now = Date.now();
      if (now - last.current < 600) quickExit();
      last.current = now;
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [on]);
}

/** أيقونات الأبواب — نظائر أيقونات شريط التطبيق (الشروق، الكتاب، السمّاعة). */
function DoorIcon({ door, active }: { door: DoorId; active: boolean }) {
  const common = { width: 24, height: 24, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", strokeWidth: active ? 2.2 : 1.8, strokeLinecap: "round" as const, strokeLinejoin: "round" as const, "aria-hidden": true };
  switch (door) {
    case "today":
      return (
        <svg {...common}>
          <path d="M3 18h18M6 18a6 6 0 0 1 12 0M12 4v3M4.9 8.9l2 2M19.1 8.9l-2 2" />
        </svg>
      );
    case "ruqyah":
      return (
        <svg {...common}>
          <path d="M12 6c-2-1.5-5-2-8-1.5v13c3-.5 6 0 8 1.5 2-1.5 5-2 8-1.5v-13c-3-.5-6 0-8 1.5Z" />
          <path d="M12 6v13" />
        </svg>
      );
    case "listen":
      return (
        <svg {...common}>
          <path d="M4 15v-3a8 8 0 0 1 16 0v3" />
          <rect x="3" y="14" width="4" height="6" rx="1.5" />
          <rect x="17" y="14" width="4" height="6" rx="1.5" />
        </svg>
      );
    default:
      return (
        <svg {...common}>
          <circle cx="12" cy="8" r="4" />
          <path d="M4 20a8 8 0 0 1 16 0" />
        </svg>
      );
  }
}

/** شريط الأبواب السفلي على الجوال — نظير NavigationBar في التطبيق: حبّة خوخية خلف الباب الحالي. */
function BottomDoors() {
  const doorLabel = useDoorLabel();
  const current = doorOf(useLocation().pathname);
  return (
    <nav aria-label="الأبواب" className="fixed inset-x-0 bottom-0 z-30 border-t border-border bg-p-card/95 pb-[env(safe-area-inset-bottom)] backdrop-blur md:hidden">
      <ul className="mx-auto flex max-w-md">
        {DOOR_ORDER.map((d) => {
          const active = d === current;
          return (
            <li key={d} className="flex-1">
              <Link to={doorHome(d)} aria-current={active ? "page" : undefined} className="flex flex-col items-center gap-1 py-2.5">
                <span className={cx("flex h-8 w-16 items-center justify-center rounded-full transition-colors", active ? "bg-p-peach text-p-peach-ink" : "text-p-muted")}>
                  <DoorIcon door={d} active={active} />
                </span>
                <span className={cx("text-xs", active ? "font-bold text-p-peach-ink" : "text-p-muted")}>{doorLabel(d)}</span>
              </Link>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}

function SiteHeader() {
  const { t } = useTranslation();
  const { data: me } = useMe();
  const signOut = useSignOut();
  const navigate = useNavigate();
  const { pref, cycle } = useTheme();
  const [open, setOpen] = useState(false);
  const discreet = useDiscreet((s) => s.on);
  const doorLabel = useDoorLabel();
  const current = doorOf(useLocation().pathname);
  const isPractitioner = me?.roles.includes("Practitioner");
  const isStaff = me?.roles.some((r) => STAFF_ROLES.includes(r));

  const extras: Array<{ to: string; label: string; show: boolean }> = [
    { to: "/provider", label: t("nav.providerPortal"), show: Boolean(isPractitioner) },
    { to: "/staff", label: t("nav.staff"), show: Boolean(isStaff) },
  ];

  const navClass = ({ isActive }: { isActive: boolean }) =>
    cx("rounded-full px-4 py-2 text-sm font-semibold transition-colors", isActive ? "bg-p-peach text-p-peach-ink" : "text-muted hover:text-text");

  return (
    <header className="sticky top-0 z-30 border-b border-border bg-bg/90 backdrop-blur">
      <div className="mx-auto flex max-w-6xl items-center gap-3 px-4 py-3">
        <Link to="/today" className="flex items-center gap-2 font-bold" aria-label="سند — اليوم">
          <img src="/favicon.svg" alt="" width={34} height={34} />
          <span className="display text-xl">{t("app.name")}</span>
        </Link>

        <nav className="mx-auto hidden items-center gap-1 md:flex" aria-label="الأبواب">
          {DOOR_ORDER.map((d) => (
            <Link key={d} to={doorHome(d)} className={navClass({ isActive: d === current })} aria-current={d === current ? "page" : undefined}>
              {doorLabel(d)}
            </Link>
          ))}
        </nav>

        <div className="ms-auto flex items-center gap-1 md:ms-0">
          {discreet && (
            <button type="button" onClick={quickExit} className="rounded-full px-2.5 py-2 text-muted hover:text-text" aria-label="خروج سريع" title="خروج سريع (Esc مرتين)">
              ✕
            </button>
          )}
          <button type="button" onClick={cycle} className="rounded-full px-2.5 py-2 text-muted hover:text-text" aria-label={`المظهر: ${pref === "system" ? "حسب النظام" : pref === "dark" ? "ليلي" : "نهاري"}`}>
            {pref === "dark" ? "☾" : pref === "light" ? "☀" : "◐"}
          </button>
          {me && <NotificationsBell />}
          {/* زر الحساب الدائري كالتطبيق: طيني بعد الدخول، رملي قبله */}
          <Link
            to={me ? "/account" : "/login"}
            aria-label={me ? `حسابي — ${me.displayName}` : t("nav.login")}
            title={me ? me.displayName : t("nav.login")}
            className={cx("flex h-10 w-10 items-center justify-center rounded-full", me ? "bg-p-clay-deep text-p-on-clay" : "bg-p-sand text-p-ink")}
          >
            <DoorIcon door="directory" active={false} />
          </Link>
          <button type="button" className="rounded-full px-2.5 py-2" aria-expanded={open} aria-label="القائمة" onClick={() => setOpen((v) => !v)}>
            ☰
          </button>
        </div>
      </div>
      {open && (
        <nav className="mx-auto grid max-w-6xl gap-x-4 border-t border-border px-4 py-2 sm:grid-cols-3" aria-label="القائمة الكاملة">
          {extras.filter((l) => l.show).map((l) => (
            <NavLink key={l.to} to={l.to} className={({ isActive }) => cx(navClass({ isActive }), "block")} onClick={() => setOpen(false)}>
              {l.label}
            </NavLink>
          ))}
          <NavLink to="/journal" className={({ isActive }) => cx(navClass({ isActive }), "block")} onClick={() => setOpen(false)}>
            مذكّرتي
          </NavLink>
          <NavLink to="/sakina" className={({ isActive }) => cx(navClass({ isActive }), "block")} onClick={() => setOpen(false)}>
            سكينة
          </NavLink>
          <NavLink to="/privacy-mode" className={({ isActive }) => cx(navClass({ isActive }), "block")} onClick={() => setOpen(false)}>
            الخصوصية والتمويه
          </NavLink>
          {me && (
            <button
              type="button"
              className="block w-full rounded-full px-4 py-2 text-start text-sm text-muted"
              onClick={async () => {
                await signOut();
                navigate("/today");
              }}
            >
              {t("nav.logout")}
            </button>
          )}
        </nav>
      )}
    </header>
  );
}

function NotificationsBell() {
  const { data } = useQuery({
    queryKey: ["notifications"],
    queryFn: () => api.get<AppNotification[]>("/api/v1/me/notifications"),
    refetchInterval: 60_000,
  });
  const unread = data?.filter((n) => !n.isRead).length ?? 0;
  return (
    <Link to="/notifications" className="relative rounded-lg px-2.5 py-2 text-muted hover:text-text" aria-label={`الإشعارات${unread ? ` (${unread} غير مقروءة)` : ""}`}>
      <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden>
        <path d="M18 8a6 6 0 1 0-12 0c0 7-3 9-3 9h18s-3-2-3-9" />
        <path d="M13.7 21a2 2 0 0 1-3.4 0" />
      </svg>
      {unread > 0 && <span className="num absolute -top-0.5 end-0.5 rounded-full bg-lamp px-1.5 text-[10px] font-bold text-bg">{unread}</span>}
    </Link>
  );
}

/** تخطيط صفحة المشاركة العامة: مستقل تماماً، أخف، بلا أي عنصر من الواجهة المصادَقة (10 §10.7). */
export function PublicShareLayout() {
  return (
    <div className="flex min-h-dvh flex-col bg-bg">
      <main className="mx-auto flex w-full max-w-xl flex-1 flex-col justify-center px-4 py-10">
        <Outlet />
      </main>
    </div>
  );
}
