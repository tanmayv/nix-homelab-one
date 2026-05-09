// Structured weekly / monthly / quarterly intentional targets.
// Backed by localStorage with API write-through.

import * as api from "@/lib/apiClient";

export type TargetCadence = "weekly" | "monthly" | "quarterly";
export type TargetArea = "work" | "self" | "body" | "social" | "health" | "travel" | "review";

export interface TargetItem {
  id: string;
  area: TargetArea;
  label: string;
  detail: string;
}

export const AREA_META: Record<TargetArea, { label: string; emoji: string; color: string }> = {
  work:   { label: "Work",   emoji: "💼", color: "lavender" },
  self:   { label: "Self",   emoji: "🌿", color: "sage" },
  body:   { label: "Body",   emoji: "🚶‍♀️", color: "peach" },
  social: { label: "Social", emoji: "💬", color: "sky" },
  health: { label: "Health", emoji: "🩺", color: "sage" },
  travel: { label: "Travel", emoji: "✈️", color: "sky" },
  review: { label: "Review", emoji: "🪞", color: "lavender" },
};

export const WEEKLY_TARGETS: TargetItem[] = [
  { id: "w-work",   area: "work",   label: "3-line manager update",        detail: "Every Friday — what you did, what's next, one ask." },
  { id: "w-self",   area: "self",   label: "One intentional evening",      detail: "A walk, a book, time with someone you like. Not scrolling." },
  { id: "w-body",   area: "body",   label: "Move at least twice",          detail: "Even 20-min walks count. Non-negotiable, not a stretch goal." },
];

export const MONTHLY_TARGETS: TargetItem[] = [
  { id: "m-work",   area: "work",   label: "Honest self check-in",         detail: "Am I engaging or withdrawing? Did I say the hard thing this month?" },
  { id: "m-self",   area: "self",   label: "Salon visit",                  detail: "A small act of maintaining yourself, not just maintaining your output." },
  { id: "m-social", area: "social", label: "One real in-person plan",      detail: "Friend, family — anyone who fills you up rather than drains you." },
];

export const QUARTERLY_TARGETS: TargetItem[] = [
  { id: "q-work",   area: "work",   label: "Mentor / coach conversation",  detail: "One conversation outside your org to stay grounded and visible." },
  { id: "q-health", area: "health", label: "Book one health check",        detail: "Alternate general (blood panel) ↔ specialist (eyes, gynaec)." },
  { id: "q-self",   area: "self",   label: "Haircut + personal reset",     detail: "Something that marks the quarter as yours, not just work's." },
  { id: "q-travel", area: "travel", label: "One trip",                     detail: "Short or long, solo or not. A change of scene resets the nervous system." },
  { id: "q-review", area: "review", label: "Honest quarterly review",      detail: "Still learning? One real relationship at work? Making conscious choices?" },
];

export function getTargets(cadence: TargetCadence): TargetItem[] {
  if (cadence === "weekly") return WEEKLY_TARGETS;
  if (cadence === "monthly") return MONTHLY_TARGETS;
  return QUARTERLY_TARGETS;
}

// --- persistence -------------------------------------------------------

import { format, startOfWeek, startOfMonth, startOfQuarter } from "date-fns";

export function periodKey(cadence: TargetCadence, date = new Date()): string {
  if (cadence === "weekly")   return format(startOfWeek(date, { weekStartsOn: 1 }), "yyyy-MM-dd");
  if (cadence === "monthly")  return format(startOfMonth(date), "yyyy-MM");
  return format(startOfQuarter(date), "yyyy-'Q'Q");
}

const STORAGE_PREFIX = "targets:";

export function loadTargetState(cadence: TargetCadence): Record<string, boolean> {
  try {
    const raw = localStorage.getItem(`${STORAGE_PREFIX}${cadence}:${periodKey(cadence)}`);
    if (raw) return JSON.parse(raw);
  } catch {}
  return {};
}

function saveTargetStateLocal(cadence: TargetCadence, state: Record<string, boolean>) {
  try {
    localStorage.setItem(`${STORAGE_PREFIX}${cadence}:${periodKey(cadence)}`, JSON.stringify(state));
  } catch {}
}

export function saveTargetState(cadence: TargetCadence, state: Record<string, boolean>) {
  saveTargetStateLocal(cadence, state);
  void pushTargetStateToApi(cadence, state);
}

async function pushTargetStateToApi(cadence: TargetCadence, state: Record<string, boolean>) {
  try {
    await api.upsertTargetState(cadence, periodKey(cadence), state);
  } catch {
    // non-fatal
  }
}

export async function hydrateTargetStateFromSupabase(cadence: TargetCadence): Promise<Record<string, boolean> | null> {
  try {
    const data = await api.getTargetState(cadence, periodKey(cadence)).catch(() => null);
    if (!data) return null;
    const completions = data.completions as Record<string, boolean>;
    saveTargetStateLocal(cadence, completions);
    return completions;
  } catch {
    return null;
  }
}
