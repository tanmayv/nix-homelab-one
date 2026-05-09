// Reads the TodoList-managed localStorage so other surfaces (the home forecast
// card, the "Plan tomorrow" nudge) can react to what the user has actually
// planned for today / tomorrow.
//
// IMPORTANT: keep the storage key + shape in sync with src/components/TodoList.tsx.

import * as api from "@/lib/apiClient";

const STORAGE_PREFIX = "todos:";

export interface StoredDayState {
  order?: string[];
  done?: Record<string, boolean>;
  customs?: { id: string; label: string; category?: string; createdAt?: number }[];
  removedSuggestions?: string[];
  deferredSuggestions?: { id: string; label: string; category?: string }[];
}

export function readDayState(date: string): StoredDayState | null {
  try {
    const raw = localStorage.getItem(`${STORAGE_PREFIX}${date}`);
    if (!raw) return null;
    return JSON.parse(raw) as StoredDayState;
  } catch {
    return null;
  }
}

export interface DayPlanSummary {
  plannedCount: number;
  doneCount: number;
  previewLabels: string[];
  hasUserPlan: boolean;
}

export function summarizeDayPlan(date: string): DayPlanSummary {
  const state = readDayState(date);
  if (!state) {
    return { plannedCount: 0, doneCount: 0, previewLabels: [], hasUserPlan: false };
  }
  const customs = state.customs ?? [];
  const deferred = state.deferredSuggestions ?? [];
  const done = state.done ?? {};

  const planned = [
    ...customs.map((c) => ({ id: c.id, label: c.label })),
    ...deferred.map((d) => ({ id: d.id, label: d.label })),
  ];

  const doneCount = planned.filter((p) => done[p.id]).length;
  const previewLabels = planned
    .filter((p) => !done[p.id])
    .slice(0, 3)
    .map((p) => p.label);

  return {
    plannedCount: planned.length,
    doneCount,
    previewLabels,
    hasUserPlan: planned.length > 0,
  };
}

export async function fetchAndSummarizeDayPlan(date: string): Promise<DayPlanSummary> {
  try {
    const row = await api.getTodoState(date);
    if (row?.day_state) {
      try { localStorage.setItem(`${STORAGE_PREFIX}${date}`, JSON.stringify(row.day_state)); } catch {}
    }
  } catch {}
  return summarizeDayPlan(date);
}
