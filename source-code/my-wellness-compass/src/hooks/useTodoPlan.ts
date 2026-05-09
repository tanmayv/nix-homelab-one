import { useEffect, useState } from "react";
import { format, addDays } from "date-fns";
import { summarizeDayPlan, type DayPlanSummary } from "@/lib/todoPlan";

export interface TodoPlanContext {
  today: DayPlanSummary;
  tomorrow: DayPlanSummary;
  /** Refresh manually (used after the user opens / leaves the todo page). */
  refresh: () => void;
}

/**
 * Reads the user's planned tasks for today + tomorrow from localStorage.
 * Re-reads on focus / storage events so the home dashboard reflects edits
 * made on the /todo page in another tab or after navigation.
 */
export function useTodoPlan(): TodoPlanContext {
  const compute = () => {
    const todayStr = format(new Date(), "yyyy-MM-dd");
    const tomorrowStr = format(addDays(new Date(), 1), "yyyy-MM-dd");
    return {
      today: summarizeDayPlan(todayStr),
      tomorrow: summarizeDayPlan(tomorrowStr),
    };
  };

  const [snapshot, setSnapshot] = useState(compute);

  const refresh = () => setSnapshot(compute());

  useEffect(() => {
    const onStorage = (e: StorageEvent) => {
      if (!e.key || e.key.startsWith("todos:")) refresh();
    };
    const onFocus = () => refresh();
    window.addEventListener("storage", onStorage);
    window.addEventListener("focus", onFocus);
    document.addEventListener("visibilitychange", onFocus);
    return () => {
      window.removeEventListener("storage", onStorage);
      window.removeEventListener("focus", onFocus);
      document.removeEventListener("visibilitychange", onFocus);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return { ...snapshot, refresh };
}