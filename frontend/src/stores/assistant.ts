import { create } from "zustand";

/** فتح المساعد من أي مكان (زره العائم، وصف «المساعد» في الإعدادات) — showAssistant في التطبيق. */
export const useAssistant = create<{ open: boolean; setOpen: (open: boolean) => void }>((set) => ({
  open: false,
  setOpen: (open) => set({ open }),
}));
