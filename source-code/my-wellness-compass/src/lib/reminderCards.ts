// User-configurable visibility of optional cards/reminders.
// Backed by localStorage with API write-through (profiles.hidden_reminder_cards).

import * as api from "@/lib/apiClient";

export type ReminderCardId =
  | "glasses"
  | "skincare"
  | "supplements"
  | "mindfulness"
  | "water"
  | "energy-dip-snack"
  | "plan-tomorrow"
  | "salon"
  | "cycle-forecast";

export interface ReminderCardMeta {
  id: ReminderCardId;
  label: string;
  description: string;
  defaultOn?: boolean;
}

export const REMINDER_CARDS: ReminderCardMeta[] = [
  { id: "cycle-forecast", label: "Today's Forecast", description: "Phase, energy, daily quote, and your plan", defaultOn: true },
  { id: "water", label: "Water tracker", description: "Glass-by-glass hydration with a goal ring", defaultOn: true },
  { id: "mindfulness", label: "Pause & reset", description: "Daily mindful minutes counter", defaultOn: true },
  { id: "glasses", label: "Glasses reminder", description: "Quick check that you've got your glasses on", defaultOn: true },
  { id: "supplements", label: "Supplements", description: "Phase-aware supplement checklist", defaultOn: true },
  { id: "skincare", label: "Skincare routine", description: "AM/PM steps you can tick off", defaultOn: true },
  { id: "energy-dip-snack", label: "Energy dip snack", description: "Smart snack idea when energy reads low", defaultOn: true },
  { id: "plan-tomorrow", label: "Plan tomorrow nudge", description: "Evening prompt to draft tomorrow's tasks", defaultOn: true },
  { id: "salon", label: "Salon visit reminder", description: "Surfaces in your todo list near the salon interval", defaultOn: false },
];

const STORAGE_KEY = "reminder-cards:hidden";

export function loadHiddenReminderCards(): Set<ReminderCardId> {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) {
      const offByDefault = REMINDER_CARDS.filter((c) => c.defaultOn === false).map((c) => c.id);
      return new Set(offByDefault);
    }
    const arr = JSON.parse(raw) as ReminderCardId[];
    return new Set(arr);
  } catch {
    return new Set();
  }
}

function saveHiddenLocal(hidden: Set<ReminderCardId>) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify([...hidden]));
    window.dispatchEvent(new Event("reminder-cards:changed"));
  } catch {}
}

export function saveHiddenReminderCards(hidden: Set<ReminderCardId>) {
  saveHiddenLocal(hidden);
  void pushHiddenToApi(hidden);
}

async function pushHiddenToApi(hidden: Set<ReminderCardId>) {
  try {
    await api.updateProfile({ hidden_reminder_cards: [...hidden] });
  } catch {
    // non-fatal
  }
}

export async function hydrateHiddenCardsFromSupabase(): Promise<Set<ReminderCardId> | null> {
  try {
    const data = await api.getProfile().catch(() => null);
    if (!data) return null;
    const arr = data.hidden_reminder_cards as ReminderCardId[] | null;
    if (!Array.isArray(arr)) return null;
    const set = new Set(arr) as Set<ReminderCardId>;
    saveHiddenLocal(set);
    return set;
  } catch {
    return null;
  }
}

export function toggleReminderCard(id: ReminderCardId, visible: boolean) {
  const hidden = loadHiddenReminderCards();
  if (visible) hidden.delete(id);
  else hidden.add(id);
  saveHiddenReminderCards(hidden);
}
