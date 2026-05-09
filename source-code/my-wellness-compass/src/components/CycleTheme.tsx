import { useEffect } from "react";
import * as api from "@/lib/apiClient";
import { useCycleDay } from "@/hooks/useCycleDay";
import { cycleDayToWeek, type CycleWeek } from "@/lib/cycleWeek";

const WEEK_HUE: Record<CycleWeek, number> = {
  1: 20,
  2: 150,
  3: 200,
  4: 265,
};

const DEFAULT_HUE = 265;

export function CycleTheme() {
  const { cycleDay } = useCycleDay();

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const data = await api.getLatestEnergyLog().catch(() => null);
      if (cancelled) return;

      const ratings = [data?.morning_energy, data?.evening_energy].filter(
        (v): v is number => typeof v === "number" && v > 0,
      );
      const energy = ratings.length
        ? ratings.reduce((a, b) => a + b, 0) / ratings.length
        : 3;

      applyTheme(cycleDay ?? null, energy);
    })();
    return () => {
      cancelled = true;
    };
  }, [cycleDay]);

  return null;
}

function applyTheme(cycleDay: number | null, energy: number) {
  const hue = cycleDay ? WEEK_HUE[cycleDayToWeek(cycleDay)] : DEFAULT_HUE;

  const e = Math.max(1, Math.min(5, energy));
  const t = (e - 1) / 4;

  // Dark-mode values: bright primaries that glow, dark tinted surfaces
  const primarySat = Math.round(50 + t * 22);    // 50–72%
  const primaryLight = Math.round(65 + t * 8);   // 65–73%
  const accentSat = Math.round(22 + t * 10);     // 22–32%
  const accentLight = Math.round(12 + t * 3);    // 12–15% (dark surface)
  const bgSat = Math.round(20 + t * 6);          // 20–26% — keeps it dark but adds hue
  const bgLight = Math.round(6 + t * 1);         // 6–7% — always dark

  const root = document.documentElement.style;
  root.setProperty("--primary", `${hue} ${primarySat}% ${primaryLight}%`);
  root.setProperty("--ring", `${hue} ${primarySat}% ${primaryLight}%`);
  root.setProperty("--accent", `${hue} ${accentSat}% ${accentLight}%`);
  root.setProperty("--accent-foreground", `${hue} 60% 78%`);
  root.setProperty("--background", `${hue} ${bgSat}% ${bgLight}%`);
  root.setProperty("--secondary", `${hue} ${accentSat}% ${accentLight}%`);
  root.setProperty("--secondary-foreground", `${hue} 30% 80%`);
}
