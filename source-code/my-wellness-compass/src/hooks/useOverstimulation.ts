// Tracks "freeze mode" — when the user feels overstimulated and the dashboard
// should strip down to essentials. State persists in localStorage with a 2-hour
// expiry, after which we re-prompt "How are you feeling now?".
//
// Triggers:
//  • Manual SOS button on dashboard
//  • Morning check-in answer "overwhelmed"
//  • Auto-suggestion when high-load context detected (commute day + many to-dos,
//    or weekend + low energy). Auto-suggestion only *prompts*; it doesn't activate.

import { useCallback, useEffect, useState } from "react";
import { format } from "date-fns";

const STORAGE_KEY = "overstim:state";
const RECHECK_KEY = "overstim:recheck-shown";
const ACTIVE_MS = 2 * 60 * 60 * 1000; // 2 hours

export type FreezeTrigger = "checkin" | "sos" | "auto";

interface FreezeState {
  active: boolean;
  triggeredAt: number; // epoch ms
  trigger: FreezeTrigger;
  expiresAt: number;
}

function read(): FreezeState | null {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as FreezeState;
    if (Date.now() > parsed.expiresAt) return null;
    return parsed;
  } catch {
    return null;
  }
}

export function useOverstimulation() {
  const [state, setState] = useState<FreezeState | null>(() => read());
  const [needsRecheck, setNeedsRecheck] = useState(false);

  // Re-evaluate on focus + every minute (so the 2h window naturally expires)
  useEffect(() => {
    const tick = () => {
      const cur = read();
      const previousRaw = localStorage.getItem(STORAGE_KEY);
      // Detect transition: had a state before, now expired → trigger re-check.
      if (!cur && previousRaw) {
        try {
          const prev = JSON.parse(previousRaw) as FreezeState;
          const today = format(new Date(), "yyyy-MM-dd");
          const recheckShown = localStorage.getItem(RECHECK_KEY);
          if (Date.now() > prev.expiresAt && recheckShown !== `${today}:${prev.triggeredAt}`) {
            setNeedsRecheck(true);
            localStorage.setItem(RECHECK_KEY, `${today}:${prev.triggeredAt}`);
          }
        } catch {}
      }
      setState(cur);
    };
    tick();
    const id = window.setInterval(tick, 60 * 1000);
    window.addEventListener("focus", tick);
    return () => {
      window.clearInterval(id);
      window.removeEventListener("focus", tick);
    };
  }, []);

  const activate = useCallback((trigger: FreezeTrigger) => {
    const next: FreezeState = {
      active: true,
      triggeredAt: Date.now(),
      trigger,
      expiresAt: Date.now() + ACTIVE_MS,
    };
    localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
    setState(next);
    setNeedsRecheck(false);
    // Fire-and-forget: log to DB with AI-inferred reason for Insights patterns.
    void import("@/lib/logOverstimEvent").then((m) => m.logOverstimEvent(trigger));
  }, []);

  const clear = useCallback(() => {
    localStorage.removeItem(STORAGE_KEY);
    setState(null);
    setNeedsRecheck(false);
  }, []);

  const dismissRecheck = useCallback(() => {
    setNeedsRecheck(false);
  }, []);

  return {
    isActive: !!state?.active,
    trigger: state?.trigger ?? null,
    triggeredAt: state?.triggeredAt ?? null,
    expiresAt: state?.expiresAt ?? null,
    needsRecheck,
    activate,
    clear,
    dismissRecheck,
  };
}
