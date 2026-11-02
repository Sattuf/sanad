import { useEffect, useRef, type ButtonHTMLAttributes, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { cx } from "../lib/cx";

/*
  لبنات تصميم v2 المشتركة — نظير mobile_flutter/lib/ui/v2.dart: العنوان بخط أميري، عنوان القسم، الشرائح،
  الزر الدائري، والبطاقة الورقية التي تحمل قائمة صفوف. الألوان كلها من رموز --p-* (فئات p-* في Tailwind).
*/

/** عنوان الصفحة الكبير (أميري) وسطره الشارح — DisplayTitle. */
export function DisplayTitle({ title, sub }: { title: string; sub?: string }) {
  return (
    <header>
      <h1 className="display text-[2.4rem] text-p-ink">{title}</h1>
      {sub && <p className="text-sm leading-7 text-p-muted">{sub}</p>}
    </header>
  );
}

/** عنوان قسم صغير («كل الأوراد»، «تعلّم وخطّط»…) — SectionLabel. */
export function SectionLabel({ children, id }: { children: ReactNode; id?: string }) {
  return (
    <h2 id={id} className="mb-2.5 text-[15px] font-bold text-p-ink2">
      {children}
    </h2>
  );
}

/** شريحة اختيار: محبّرة حين تُختار، محدّدة بخط رفيع حين لا. onDark فوق خلفية مشهد داكنة — PillChip. */
export function PillChip({ selected, onDark, className, ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { selected: boolean; onDark?: boolean }) {
  return (
    <button
      type="button"
      aria-pressed={selected}
      className={cx(
        "min-h-12 shrink-0 whitespace-nowrap rounded-full border px-4 text-sm font-semibold transition-colors",
        onDark
          ? selected
            ? "border-p-gold bg-p-gold text-p-on-gold"
            : "border-white/30 bg-white/10 text-white"
          : selected
            ? "border-p-ink bg-p-ink text-p-paper"
            : "border-p-line text-p-ink2 hover:border-p-ink2",
        className,
      )}
      {...rest}
    />
  );
}

/** زر دائري (رجوع، إعدادات، إغلاق) — RoundButton. bordered: إطار رفيع بلا تعبئة (السابق والتالي). */
export function RoundButton({ label, bordered, className, children, ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { label: string; bordered?: boolean }) {
  return (
    <button
      type="button"
      aria-label={label}
      title={label}
      className={cx(
        "flex shrink-0 items-center justify-center rounded-full text-p-ink2 transition-colors disabled:text-p-track",
        bordered ? "h-[52px] w-[52px] border border-p-line" : "h-12 w-12 bg-p-sand hover:bg-p-track",
        className,
      )}
      {...rest}
    >
      {children}
    </button>
  );
}

/** بطاقة ورقية فاتحة تحمل قائمة صفوف — PaperList. */
export function PaperList({ children, className, label }: { children: ReactNode; className?: string; label?: string }) {
  return (
    <ul aria-label={label} className={cx("flex flex-col rounded-[28px] bg-p-card p-1.5", className)}>
      {children}
    </ul>
  );
}

/**
 * ورقة سفلية كـ showModalBottomSheet في التطبيق: تصعد من الأسفل على الجوال، وتتوسّط على الشاشات العريضة.
 * Esc أو النقر خارجها يغلقها، والتركيز يدخلها ثم يعود إلى ما فتحها.
 */
export function Sheet({ label, onClose, children }: { label: string; onClose: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const close = useRef(onClose);
  useEffect(() => {
    close.current = onClose;
  });
  useEffect(() => {
    const opener = document.activeElement as HTMLElement | null;
    ref.current?.focus();
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && close.current();
    window.addEventListener("keydown", onKey);
    const overflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      window.removeEventListener("keydown", onKey);
      document.body.style.overflow = overflow;
      opener?.focus?.();
    };
  }, []);
  // في body: الترويسة ضبابية الخلفية (backdrop-filter) فتحبس العناصر الثابتة داخلها
  return createPortal(
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-p-ink/45 sm:items-center" onClick={onClose}>
      <div
        ref={ref}
        role="dialog"
        aria-modal="true"
        aria-label={label}
        tabIndex={-1}
        onClick={(e) => e.stopPropagation()}
        className="max-h-[92dvh] w-full max-w-xl overflow-y-auto rounded-t-[28px] bg-p-paper px-5.5 pb-[max(34px,env(safe-area-inset-bottom))] pt-3 text-p-ink shadow-2xl outline-none sm:rounded-[28px]"
      >
        <div className="mx-auto mb-5 h-1 w-8 rounded-full bg-p-track sm:hidden" aria-hidden />
        {children}
      </div>
    </div>,
    document.body,
  );
}

/** أيقونات v2 الصغيرة (مرسومة بخط، بلا مكتبة). */
export function Icon({ name, size = 22, className }: { name: IconName; size?: number; className?: string }) {
  const common = { width: size, height: size, viewBox: "0 0 24 24", className, "aria-hidden": true as const };
  const stroke = { fill: "none", stroke: "currentColor", strokeWidth: 2, strokeLinecap: "round" as const, strokeLinejoin: "round" as const };
  switch (name) {
    case "back": // سهم إلى اليمين (رجوع في الواجهة العربية)
      return <svg {...common} {...stroke}><path d="M5 12h14M13 6l6 6-6 6" /></svg>;
    case "chevron-prev":
      return <svg {...common} {...stroke}><path d="M9 6l6 6-6 6" /></svg>;
    case "chevron-next":
      return <svg {...common} {...stroke}><path d="M15 6l-6 6 6 6" /></svg>;
    case "play":
      // كأيقونة التطبيق: المثلث نحو اليمين في الواجهة العربية أيضاً
      return <svg {...common} fill="currentColor"><path d="M7 5v14l11-7z" /></svg>;
    case "pause":
      return <svg {...common} fill="currentColor"><rect x="6" y="5" width="4" height="14" rx="1" /><rect x="14" y="5" width="4" height="14" rx="1" /></svg>;
    case "check":
      return <svg {...common} {...stroke} strokeWidth={2.6}><path d="M5 12.5l4.5 4.5L19 7.5" /></svg>;
    case "check-circle":
      return <svg {...common} fill="currentColor"><path d="M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Zm-1.2 14.2-4-4 1.4-1.4 2.6 2.6 5.6-5.6 1.4 1.4-7 7Z" /></svg>;
    case "flag":
      return <svg {...common} fill="currentColor"><path d="M5 3h2v18H5zM8 4h10l-2 4 2 4H8z" /></svg>;
    case "search":
      return <svg {...common} {...stroke}><circle cx="11" cy="11" r="6.5" /><path d="M20 20l-4.2-4.2" /></svg>;
    case "heart":
      return <svg {...common} {...stroke}><path d="M12 20s-7-4.4-9-8.6C1.6 8.3 3.5 5 6.8 5c2 0 3.4 1.1 5.2 3 1.8-1.9 3.2-3 5.2-3 3.3 0 5.2 3.3 3.8 6.4-2 4.2-9 8.6-9 8.6Z" /></svg>;
    case "heart-filled":
      return <svg {...common} fill="currentColor"><path d="M12 20s-7-4.4-9-8.6C1.6 8.3 3.5 5 6.8 5c2 0 3.4 1.1 5.2 3 1.8-1.9 3.2-3 5.2-3 3.3 0 5.2 3.3 3.8 6.4-2 4.2-9 8.6-9 8.6Z" /></svg>;
    case "youtube":
      return <svg {...common} fill="currentColor"><path d="M4 6h16a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1Zm6 3v6l5-3-5-3Z" /></svg>;
    case "close":
      return <svg {...common} {...stroke}><path d="M6 6l12 12M18 6L6 18" /></svg>;
    case "expand":
      return <svg {...common} {...stroke}><path d="M6 9l6 6 6-6" /></svg>;
    case "balance":
      return <svg {...common} {...stroke}><path d="M12 4v16M7 20h10M5 8h14M5 8l-3 6a3 3 0 0 0 6 0L5 8Zm14 0-3 6a3 3 0 0 0 6 0l-3-6Z" /></svg>;
    case "calendar":
      return <svg {...common} {...stroke}><rect x="3.5" y="5" width="17" height="15" rx="2.5" /><path d="M3.5 10h17M8 3v4M16 3v4" /></svg>;
    case "person":
      return <svg {...common} fill="currentColor"><circle cx="12" cy="8" r="4" /><path d="M4 20a8 8 0 0 1 16 0z" /></svg>;
    case "cloud-off":
      return <svg {...common} {...stroke}><path d="M3 3l18 18M8.5 8.6A5 5 0 0 0 7 18h10.5M20.6 16.4A4 4 0 0 0 17 11h-.5A6 6 0 0 0 10.4 6" /></svg>;
    case "journal":
      return <svg {...common} {...stroke}><path d="M4 7h11M4 12h8M4 17h5M14 19l1-3 5.5-5.5a1.4 1.4 0 0 1 2 2L17 18l-3 1Z" /></svg>;
    case "bell":
      return <svg {...common} fill="currentColor"><path d="M12 22a2.5 2.5 0 0 0 2.4-2h-4.8a2.5 2.5 0 0 0 2.4 2Zm7-6V11a7 7 0 0 0-5.5-6.8V3.5a1.5 1.5 0 0 0-3 0v.7A7 7 0 0 0 5 11v5l-2 2v1h18v-1l-2-2Z" /></svg>;
    case "eye-off":
      return <svg {...common} {...stroke}><path d="M3 3l18 18M10.6 6.1A9.7 9.7 0 0 1 12 6c5 0 9 6 9 6a16 16 0 0 1-2.6 3.2M6.6 6.6C4.3 8.1 3 12 3 12s4 6 9 6a8.8 8.8 0 0 0 4.4-1.2M9.9 9.9a3 3 0 0 0 4.2 4.2" /></svg>;
    case "sweep":
      return <svg {...common} {...stroke}><path d="M4 8h10M5 8l1 12h6l1-12M7.5 5h5M16 11h5M16 15h4M16 19h3" /></svg>;
    case "manage":
      return <svg {...common} {...stroke}><circle cx="10" cy="8" r="4" /><path d="M3 20a7 7 0 0 1 11-5.7M18 14v2M18 20v2M15 18h-2M23 18h-2M18 18h.01" /></svg>;
    case "chat":
      return <svg {...common} {...stroke}><path d="M4 5h16v11H8l-4 4V5Z" /></svg>;
    case "shield":
      return <svg {...common} fill="currentColor"><path d="M12 2 4 5v6c0 5 3.4 9.4 8 11 4.6-1.6 8-6 8-11V5l-8-3Z" /></svg>;
  }
}

export type IconName =
  | "back" | "chevron-prev" | "chevron-next" | "play" | "pause" | "check" | "check-circle" | "flag" | "search" | "heart" | "heart-filled"
  | "youtube" | "close" | "expand" | "balance" | "calendar" | "person" | "cloud-off" | "journal" | "bell" | "eye-off" | "sweep" | "manage"
  | "chat" | "shield";
