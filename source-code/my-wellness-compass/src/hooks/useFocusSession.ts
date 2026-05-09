// Tracks an active "high-energy focus session" started from the Feeling-great sheet.
// Persists across page navigation in localStorage. Used by the Dashboard to:
//  - Render a sticky banner with countdown
//  - Suppress overstim auto-prompts and the SOS button while a session is running
//
// One session at a time. Auto-clears once the timer elapses (polled every 30s).

import { useCallback, useEffect, useState } from "react";
import type { HighEnergyIntent } from "@/lib/logHighEnergyEvent";

const STORAGE_KEY = "focus-session:state";

export interface FocusSessionState {
  intent: HighEnergyIntent;
  intentLabel: string;
  durationMinutes: number;
  startedAt: number; // epoch ms
  endsAt: number;    // epoch ms
}

function read(): FocusSessionState | null {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as FocusSessionState;
    // Keep "afterglow" suppression for 30 minutes after session ends so we
    // don't immediately bombard her with overstim prompts.
    if (Date.now() > parsed.endsAt + 30 * 60 * 1000) {
      localStorage.removeItem(STORAGE_KEY);
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

export function useFocusSession() {
  const [state, setState] = useState<FocusSessionState | null>(() => read());
  const [tick, setTick] = useState(0);

  useEffect(() => {
    const id = window.setInterval(() => {
      setState(read());
      setTick((t) => t + 1);
    }, 30 * 1000);
    const onFocus = () => setState(read());
    window.addEventListener("focus", onFocus);
    return () => {
      window.clearInterval(id);
      window.removeEventListener("focus", onFocus);
    };
  }, []);

  const start = useCallback(
    (intent: HighEnergyIntent, intentLabel: string, durationMinutes: number) => {
      const now = Date.now();
      const next: FocusSessionState = {
        intent,
        intentLabel,
        durationMinutes,
        startedAt: now,
        endsAt: now + durationMinutes * 60 * 1000,
      };
      localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
      setState(next);
    },
    [],
  );

  const cancel = useCallback(() => {
    localStorage.removeItem(STORAGE_KEY);
    setState(null);
  }, []);

  const now = Date.now();
  const isRunning = !!state && now < state.endsAt;
  // Suppression continues briefly after the timer ends (positive afterglow window).
  const isActive = !!state;
  const msRemaining = state ? Math.max(0, state.endsAt - now) : 0;

  return { state, isRunning, isActive, msRemaining, start, cancel, _tick: tick };
}
