// Logs a high-energy event to the database with cycle/work context.

import { format } from "date-fns";
import * as api from "@/lib/apiClient";
import { getCycleForecast } from "@/hooks/useCycleForecast";

export type HighEnergyIntent = "learn" | "exercise" | "create" | "social" | "deepwork" | "other";
export type HighEnergySource = "sos" | "checkin" | "auto";

export async function logHighEnergyEvent(source: HighEnergySource, intent?: HighEnergyIntent) {
  try {
    const today = format(new Date(), "yyyy-MM-dd");
    const dow = new Date().getDay();
    const isWeekend = dow === 0 || dow === 6;

    const [profile, energyLog, cycleEntries] = await Promise.all([
      api.getProfile().catch(() => null),
      api.getEnergyLog(today).catch(() => null),
      api.getCycleEntries(1).catch(() => [] as any[]),
    ]);

    const officeDays = (profile?.office_days as number[] | null) ?? [];
    const isOfficeDay = Array.isArray(officeDays) && officeDays.includes(dow);

    let cyclePhase: string | null = null;
    let cycleWeek: number | null = null;
    let cycleDay: number | null = null;
    if (cycleEntries && cycleEntries.length > 0) {
      const f = getCycleForecast(cycleEntries[0].start_date, cycleEntries[0].cycle_length ?? 28);
      cyclePhase = f.phase;
      cycleDay = f.cycleDay;
      cycleWeek = Math.min(4, Math.max(1, Math.ceil(f.cycleDay / 7)));
    }

    const morningEnergy = energyLog?.morning_energy ?? null;

    const context = {
      today,
      dayOfWeek: new Date().toLocaleDateString("en-US", { weekday: "long" }),
      source,
      intent: intent ?? null,
      isWeekend,
      isOfficeDay,
      cyclePhase,
      cycleWeek,
      cycleDay,
      morningEnergy,
      eveningEnergy: energyLog?.evening_energy ?? null,
    };

    await api.logHighEnergyEvent({
      event_date: today,
      source,
      intent: intent ?? null,
      cycle_week: cycleWeek,
      cycle_day: cycleDay,
      cycle_phase: cyclePhase,
      is_office_day: isOfficeDay,
      is_weekend: isWeekend,
      morning_energy: morningEnergy,
      context_snapshot: context,
    });
  } catch (e) {
    console.error("logHighEnergyEvent failed", e);
  }
}
