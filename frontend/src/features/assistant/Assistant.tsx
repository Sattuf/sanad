import { useQuery } from "@tanstack/react-query";
import { useEffect, useRef, useState } from "react";
import { Link } from "react-router-dom";
import { api } from "../../api/client";
import { useMe } from "../../api/hooks";
import type { AudioTrack } from "@sanad/shared/api/types";
import { ASSISTANT, assistantAnswer, type AssistantIcon, type AssistantLink } from "@sanad/shared/content/companion/assistant";
import { cx } from "../../lib/cx";
import { useAssistant } from "../../stores/assistant";

/*
  المساعد — وصول سريع للتلاوات والأدعية وبرامج الرقية. نظير لوحة المساعد في Flutter، والمنطق كله في
  packages/shared (content/companion/assistant.ts): لا نموذج ذكاء ولا إرسال لما يُكتب، فلا فتوى ولا تشخيص ولا نص مؤلَّف.
*/

interface Message {
  fromUser: boolean;
  text: string;
  links: AssistantLink[];
  urgent?: boolean;
}

const ICON: Record<AssistantIcon, string> = {
  library: "🎧",
  self: "🤲",
  programs: "🗓",
  ruqyah: "📖",
  sakina: "〰",
  journal: "✎",
  quiz: "؟",
  awareness: "⚖",
  guide: "📄",
};

export function AssistantButton() {
  const { open, setOpen } = useAssistant();
  return (
    <>
      <button
        type="button"
        onClick={() => setOpen(!open)}
        aria-expanded={open}
        aria-controls="assistant-panel"
        data-testid="assistant-fab"
        className="fixed bottom-5 end-5 z-40 hidden items-center gap-2 rounded-full border border-border bg-surface/95 md:flex py-2 pe-4 ps-2 text-sm font-semibold shadow-lg backdrop-blur transition-transform hover:-translate-y-0.5"
        aria-label="المساعد: وصول سريع للتلاوات والأدعية وبرامج الرقية"
      >
        <span className="flex h-9 w-9 items-center justify-center rounded-full bg-sky">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="var(--sky-strong)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
            <path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z" />
          </svg>
        </span>
        مساعد
      </button>
      {open && <AssistantPanel onClose={() => setOpen(false)} />}
    </>
  );
}

function AssistantPanel({ onClose }: { onClose: () => void }) {
  const { data: me } = useMe();
  // مقاطع المكتبة للداخلين فقط (تتطلب الحساب)؛ بدونها يدلّ المساعد على الاستماع عموماً
  const tracks = useQuery({ queryKey: ["library", "", ""], queryFn: () => api.get<AudioTrack[]>("/api/v1/library?"), enabled: Boolean(me) });
  const [messages, setMessages] = useState<Message[]>([{ fromUser: false, text: ASSISTANT.greeting, links: [] }]);
  const [input, setInput] = useState("");
  const inputRef = useRef<HTMLInputElement>(null);
  const endRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    inputRef.current?.focus();
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  useEffect(() => {
    endRef.current?.scrollIntoView?.({ block: "end", behavior: "smooth" });
  }, [messages.length]);

  const send = (text: string) => {
    const q = text.trim();
    if (!q) return;
    const reply = assistantAnswer(q, me ? (tracks.data ?? []) : []);
    setMessages((m) => [...m, { fromUser: true, text: q, links: [] }, { fromUser: false, ...reply }]);
    setInput("");
  };

  return (
    <section
      id="assistant-panel"
      role="dialog"
      aria-labelledby="assistant-title"
      className="fixed inset-x-3 bottom-20 z-40 flex max-h-[min(36rem,calc(100dvh-7rem))] flex-col overflow-hidden rounded-3xl border border-border bg-bg shadow-2xl sm:inset-x-auto sm:end-5 sm:w-[24rem]"
    >
      <header className="flex items-center gap-2.5 border-b border-border px-4 py-3">
        <span className="flex h-8 w-8 items-center justify-center rounded-full bg-sky text-sm" aria-hidden>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="var(--sky-strong)" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
            <path d="M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z" />
          </svg>
        </span>
        <h2 id="assistant-title" className="text-lg font-bold">المساعد</h2>
        <button type="button" onClick={onClose} className="ms-auto rounded-lg px-2.5 py-1.5 text-muted hover:text-text" aria-label="إغلاق المساعد">
          ✕
        </button>
      </header>

      <div className="flex-1 overflow-y-auto px-4 py-3" aria-live="polite">
        {messages.map((m, i) => (
          <Bubble key={i} message={m} onOpen={onClose} />
        ))}
        {messages.length === 1 && (
          <ul className="flex flex-wrap gap-2" aria-label="اقتراحات">
            {ASSISTANT.suggestions.map((s) => (
              <li key={s}>
                <button type="button" onClick={() => send(s)} className="rounded-full border border-border bg-surface px-3 py-1.5 text-sm hover:border-primary">
                  {s}
                </button>
              </li>
            ))}
          </ul>
        )}
        <div ref={endRef} />
      </div>

      <form
        className="flex gap-2 border-t border-border p-3"
        onSubmit={(e) => {
          e.preventDefault();
          send(input);
        }}
      >
        <label htmlFor="assistant-input" className="sr-only">ما الذي تبحث عنه؟</label>
        <input
          ref={inputRef}
          id="assistant-input"
          value={input}
          onChange={(e) => setInput(e.target.value)}
          placeholder="اكتب ما تبحث عنه…"
          autoComplete="off"
          className="min-w-0 flex-1 rounded-xl border border-border bg-surface px-3 py-2 text-sm outline-none focus:border-primary"
        />
        <button type="submit" className="rounded-xl bg-primary px-4 py-2 text-sm font-semibold text-primary-contrast">
          إرسال
        </button>
      </form>
    </section>
  );
}

function Bubble({ message: m, onOpen }: { message: Message; onOpen: () => void }) {
  return (
    <div className={cx("mb-3 flex", m.fromUser ? "justify-end" : "justify-start")}>
      <div
        className={cx(
          "max-w-[85%] rounded-2xl p-3 text-sm leading-7",
          m.fromUser ? "bg-primary text-primary-contrast" : cx("border border-border", m.urgent ? "bg-sky font-semibold" : "bg-surface"),
        )}
        role={m.urgent ? "alert" : undefined}
      >
        <p>{m.text}</p>
        {m.links.length > 0 && (
          <ul className="mt-2 grid gap-1.5">
            {m.links.map((l) => (
              <li key={l.to}>
                <Link to={l.to} onClick={onOpen} className="flex items-center gap-2.5 rounded-xl bg-surface-2 px-3 py-2 hover:ring-1 hover:ring-primary">
                  <span aria-hidden className="w-5 text-center">{ICON[l.icon]}</span>
                  <span className="min-w-0">
                    <span className="block font-semibold">{l.title}</span>
                    <span className="block truncate text-xs text-muted">{l.sub}</span>
                  </span>
                  <span aria-hidden className="ms-auto text-primary">←</span>
                </Link>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
