import { create } from "zustand";
import type { AudioTrack } from "@sanad/shared/api/types";
import { mediaUrl } from "../../api/client";
import { useRecitation } from "../ruqyah/recitation";

/*
  مشغّل «استمع» — نظير LibraryPlayer في mobile_flutter/lib/features/library/library_screens.dart:
  مقطع واحد في كل مرة، يبقى يعمل بين الأبواب (والمشغّل المصغّر فوق الشريط)، ولا يتداخل مع تلاوة الورد:
  من يبدأ منهما يوقف الآخر.
*/

export type TrackStatus = "idle" | "loading" | "playing" | "paused" | "error";

interface PlayerState {
  track: AudioTrack | null;
  status: TrackStatus;
  position: number;
  /** المدة الحقيقية من الملف حين يعرفها العنصر، وإلا مدة الكتالوج */
  duration: number;
  toggle: (track: AudioTrack) => void;
  stop: () => void;
}

let audio: HTMLAudioElement | null = null;

function element(): HTMLAudioElement {
  if (!audio) {
    audio = new Audio();
    audio.preload = "none";
    const set = useLibraryPlayer.setState;
    audio.addEventListener("playing", () => set({ status: "playing" }));
    audio.addEventListener("waiting", () => set({ status: "loading" }));
    audio.addEventListener("timeupdate", () => set({ position: audio!.currentTime }));
    audio.addEventListener("durationchange", () => {
      if (Number.isFinite(audio!.duration) && audio!.duration > 0) set({ duration: audio!.duration });
    });
    audio.addEventListener("error", () => set({ status: "error" }));
    audio.addEventListener("ended", () => useLibraryPlayer.getState().stop());
  }
  return audio;
}

export const useLibraryPlayer = create<PlayerState>((set, get) => ({
  track: null,
  status: "idle",
  position: 0,
  duration: 0,
  toggle: (track) => {
    const el = element();
    const { track: current, status } = get();
    if (current?.id === track.id && status !== "idle" && status !== "error") {
      if (status === "paused") {
        void el.play().catch(() => set({ status: "error" }));
        set({ status: "playing" });
      } else {
        el.pause();
        set({ status: "paused" });
      }
      return;
    }
    if (!track.audioUrl) return;
    useRecitation.getState().stop();
    el.src = mediaUrl(track.audioUrl);
    set({ track, status: "loading", position: 0, duration: track.durationSeconds });
    void el.play().catch(() => set({ status: "error" }));
  },
  stop: () => {
    audio?.pause();
    set({ track: null, status: "idle", position: 0, duration: 0 });
  },
}));

// تلاوة الورد تبدأ ⇐ يتوقف مقطع المكتبة
useRecitation.subscribe((s, prev) => {
  if (s.status === "loading" && prev.status !== "loading" && useLibraryPlayer.getState().track) useLibraryPlayer.getState().stop();
});
