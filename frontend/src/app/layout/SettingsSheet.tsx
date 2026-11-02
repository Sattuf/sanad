import { useNavigate } from "react-router-dom";
import { useMe, useSignOut } from "../../api/hooks";
import { Icon, Sheet, type IconName } from "../../components/v2";
import { useAssistant } from "../../stores/assistant";
import { cx } from "../../lib/cx";
import { useDiscreet } from "../../stores/discreet";

/*
  الإعدادات (تصميم v2) — نظير _SettingsSheet في mobile_flutter/lib/features/account/settings_sheet.dart بالنصوص نفسها:
  ورقة خلف زر الحساب الدائري في الترويسة. الحساب اختياري والتطبيق كله يعمل بلا حساب؛ «مزامنة» تفتح الدخول بجوجل.
*/

export function SettingsSheet({ onClose }: { onClose: () => void }) {
  const navigate = useNavigate();
  const { data: me } = useMe();
  const signOut = useSignOut();
  const discreet = useDiscreet();
  const setAssistant = useAssistant((s) => s.setOpen);
  const signedIn = Boolean(me);
  const open = (to: string) => {
    onClose();
    navigate(to);
  };

  return (
    <Sheet label="الإعدادات" onClose={onClose}>
      <h2 className="display text-[1.75rem]">الإعدادات</h2>

      {/* الحساب: اختياري، والتطبيق كله يعمل بلا حساب */}
      <div className="mt-3.5 flex items-center gap-3 rounded-3xl bg-p-card px-4 py-3.5">
        <span className={cx("flex h-10 w-10 shrink-0 items-center justify-center rounded-full", signedIn ? "bg-p-clay-deep text-p-on-clay" : "bg-p-sand text-p-ink")}>
          <Icon name={signedIn ? "person" : "cloud-off"} size={21} />
        </span>
        <div className="min-w-0 flex-1">
          <p className="truncate text-[15px] font-semibold">{signedIn ? (me?.displayName ?? "متصل بحسابك") : "على هذا الجهاز فقط"}</p>
          <p className="text-[12.5px] text-p-muted">{signedIn ? "الورد والمفضلة يُزامَنان" : "كل شيء يعمل بلا حساب"}</p>
        </div>
        {signedIn ? (
          <button
            type="button"
            onClick={async () => {
              await signOut();
              onClose();
              navigate("/today");
            }}
            className="min-h-[38px] rounded-full border border-p-line px-3.5 text-[13px] font-semibold"
          >
            خروج
          </button>
        ) : (
          <button type="button" onClick={() => open("/login")} className="min-h-[38px] rounded-full bg-p-ink px-3.5 text-[13px] font-semibold text-p-paper">
            مزامنة
          </button>
        )}
      </div>

      <ul className="mt-3.5 rounded-3xl bg-p-card p-1">
        <Row icon="journal" title="مذكّرتي" sub="متابعة حالك، مشفّرة على جهازك" onClick={() => open("/journal")} />
        <Row icon="bell" title="التذكيرات" sub="أوقات الورد وتذكير الخطة" onClick={() => open("/reminders")} />
        <Row icon="eye-off" title="الوضع المتحفّظ" sub="اسم وأيقونة محايدان، وخروج سريع" toggle={discreet.on} onClick={() => discreet.set(!discreet.on)} />
        <Row icon="sweep" title="الخصوصية ومسح البيانات" sub="ما يُحفظ على جهازك وكيف تمسحه" onClick={() => open("/privacy-mode")} />
        {signedIn && <Row icon="manage" title="حسابي وبياناتي" sub="الاسم، الموافقات، التصدير والحذف" onClick={() => open("/account")} />}
        <Row
          icon="chat"
          title="المساعد"
          sub="اكتب ما تبحث عنه: تلاوة، دعاء، خطة"
          onClick={() => {
            onClose();
            setAssistant(true);
          }}
        />
        <Row icon="shield" title="الشروط والخصوصية" sub="ما نحفظه ولماذا" onClick={() => open("/privacy")} />
      </ul>

      <p className="mt-3.5 text-center text-xs text-p-faint">سند مجانية بالكامل، لا اشتراكات ولا خدمات مدفوعة.</p>
    </Sheet>
  );
}

function Row({ icon, title, sub, onClick, toggle }: { icon: IconName; title: string; sub: string; onClick: () => void; toggle?: boolean }) {
  return (
    <li>
      <button
        type="button"
        onClick={onClick}
        role={toggle === undefined ? undefined : "switch"}
        aria-checked={toggle}
        className="flex min-h-14 w-full items-center gap-3 rounded-[20px] px-3 py-2.5 text-start hover:bg-p-sand/60"
      >
        <Icon name={icon} className="w-7 shrink-0 text-p-muted" />
        <span className="min-w-0 flex-1">
          <span className="block text-[15px] font-semibold">{title}</span>
          <span className="block text-xs text-p-muted">{sub}</span>
        </span>
        {toggle === undefined ? (
          <Icon name="chevron-next" className="text-p-faint" />
        ) : (
          <span className={cx("flex h-7 w-[46px] shrink-0 rounded-full p-[3px] transition-colors", toggle ? "justify-end bg-p-olive" : "justify-start bg-p-track")} aria-hidden>
            <span className="h-[22px] w-[22px] rounded-full bg-p-card" />
          </span>
        )}
      </button>
    </li>
  );
}
