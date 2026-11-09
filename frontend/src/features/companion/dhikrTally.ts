import { create } from "zustand";
import { api } from "../../api/client";
import { readJson, writeJson } from "../../lib/safeStorage";
import { useSession } from "../../stores/session";

/*
  عدّاد الذكر عبر حياة التطبيق — نظير mobile_flutter/lib/features/companion/dhikr_total.dart.
  مجموع لكل ذكر (مفاتيح PACED_DHIKR في sakina.ts)، ودلو «wird» لضغطات قارئ الورد وعدّادات الأذكار.
  يُحفظ على الجهاز، ومع الدخول يُزامَن مع الحساب (`/api/v1/me/dhikr`) ويُصفَّر أي ذكر متى شاء.
  الجهاز يرسل الزيادات المتراكمة لا المجموع، فلا يطغى جهاز على آخر ولا يضيع عدّ بلا اتصال.
*/
export const DHIKR_TALLIES_KEY = "sanad.dhikr.tallies.v1";
export const WIRD_DHIKR_KEY = "wird";

type Counts = Record<string, number>;
interface Saved { totals: Counts; pending: Counts; resets: string[] }
interface ServerTallies { totals: Counts; resetAt: Record<string, string> }

interface TallyState extends Saved {
  add: (key: string, n?: number) => void;
  reset: (key: string) => Promise<void>;
  sync: () => Promise<void>;
}

const signedIn = () => {
  const s = useSession.getState();
  return Boolean(s.accessToken || s.refreshToken);
};

let timer: number | undefined;
let syncing = false;

function schedule(ms: number) {
  window.clearTimeout(timer);
  timer = window.setTimeout(() => void useDhikrTallies.getState().sync(), ms);
}

function load(): Saved {
  const s = readJson<Partial<Saved>>(DHIKR_TALLIES_KEY, {});
  return { totals: s.totals ?? {}, pending: s.pending ?? {}, resets: s.resets ?? [] };
}

export const useDhikrTallies = create<TallyState>((set, get) => {
  const save = (next: Saved) => {
    set(next);
    writeJson(DHIKR_TALLIES_KEY, next);
  };
  const saved = () => {
    const { totals, pending, resets } = get();
    return { totals, pending, resets };
  };

  return {
    ...load(),

    add: (key, n = 1) => {
      const s = saved();
      save({ ...s, totals: { ...s.totals, [key]: (s.totals[key] ?? 0) + n }, pending: { ...s.pending, [key]: (s.pending[key] ?? 0) + n } });
      if (signedIn()) schedule(2000);
    },

    reset: async (key) => {
      const s = saved();
      const pending = { ...s.pending };
      delete pending[key];
      save({ totals: { ...s.totals, [key]: 0 }, pending, resets: [...new Set([...s.resets, key])] });
      if (signedIn()) await get().sync();
    },

    sync: async () => {
      if (syncing || !signedIn()) return;
      syncing = true;
      let ok = false;
      try {
        let server: ServerTallies | undefined;
        for (const key of [...get().resets]) {
          server = await api.del<ServerTallies>(`/api/v1/me/dhikr/${encodeURIComponent(key)}`);
          save({ ...saved(), resets: get().resets.filter((k) => k !== key) });
        }
        const sent = Object.fromEntries(Object.entries(get().pending).filter(([, v]) => v > 0));
        if (Object.keys(sent).length) {
          server = await api.post<ServerTallies>("/api/v1/me/dhikr", { increments: sent });
          const left = { ...get().pending };
          for (const [k, v] of Object.entries(sent)) {
            const rest = (left[k] ?? 0) - v;
            if (rest > 0) left[k] = rest;
            else delete left[k];
          }
          save({ ...saved(), pending: left });
        }
        server ??= await api.get<ServerTallies>("/api/v1/me/dhikr");
        // مجموع الحساب + ما تراكم على الجهاز أثناء الطلب
        const { pending, resets } = get();
        const totals: Counts = { ...server.totals };
        for (const [k, v] of Object.entries(pending)) totals[k] = (totals[k] ?? 0) + v;
        for (const k of resets) totals[k] = pending[k] ?? 0;
        save({ totals, pending, resets });
        ok = true;
      } catch {
        /* بلا اتصال أو انتهت الجلسة: يبقى المعلّق على الجهاز ويُرسل في المرة القادمة */
      } finally {
        syncing = false;
      }
      if (ok && Object.keys(get().pending).length) schedule(2000);
    },
  };
});

/** يُستدعى من الضغطات خارج React (أو داخلها) — اختصار. */
export const countDhikr = (key: string, n = 1) => useDhikrTallies.getState().add(key, n);

/** عند الدخول (أو وجود جلسة عند الفتح): تُرسل ضغطات الجهاز ثم يُعرض مجموع الحساب. */
let wasSignedIn = false;
useSession.subscribe((s) => {
  const now = Boolean(s.accessToken || s.refreshToken);
  if (now && !wasSignedIn) schedule(0);
  wasSignedIn = now;
});
if (signedIn()) {
  wasSignedIn = true;
  schedule(0);
}

/** مسح العدّاد من هذا الجهاز (ما في الحساب يبقى حتى يُصفَّر أو يُحذف الحساب). */
export function wipeDhikrTallies() {
  window.clearTimeout(timer);
  const empty = { totals: {}, pending: {}, resets: [] };
  useDhikrTallies.setState(empty);
  writeJson(DHIKR_TALLIES_KEY, empty);
}
