// Logs an overstimulation event to the database.
// Called from useOverstimulation when the user enters freeze mode.

import { format } from "date-fns";
import * as api from "@/lib/apiClient";
import { getCycleForecast } from "@/hooks/useCycleForecast";
import type { FreezeTrigger } from "@/hooks/useOverstimulation";

export async function logOverstimEvent(trigger: FreezeTrigger) {
  try {
    const today = format(new Date(), "yyyy-MM-dd");
    const dow = new Date().getDay();
    const isWeekend = dow === 0 || dow === 6;

    const [profile, energyLog, meals, dailyLog, cycleEntries, recentEvents] = await Promise.all([
      api.getProfile().catch(() => null),
      api.getEnergyLog(today).catch(() => null),
      api.getMeals(today).catch(() => [] as any[]),
      api.getDailyLog(today).catch(() => null),
      api.getCycleEntries(1).catch(() => [] as any[]),
      api.getRecentOverstimEvents(5).catch(() => [] as any[]),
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
      trigger,
      isWeekend,
      isOfficeDay,
      cyclePhase,
      cycleWeek,
      cycleDay,
      morningEnergy,
      eveningEnergy: energyLog?.evening_energy ?? null,
      energyNote: energyLog?.note ?? null,
      waterGlasses: dailyLog?.water_glasses ?? 0,
      waterGoal: profile?.daily_water_goal ?? 8,
      mindfulnessMinutes: dailyLog?.mindfulness_minutes ?? 0,
      mealsToday: (meals ?? []).map((m: any) => ({
        meal_type: m.meal_type,
        description: m.description,
        calories: m.calories,
      })),
      recentEventsLastFew: recentEvents ?? [],
    };

    const reason = "";
    const tags: string[] = [];

    await api.logOverstimEvent({
      event_date: today,
      source: trigger,
      cycle_week: cycleWeek,
      cycle_day: cycleDay,
      cycle_phase: cyclePhase,
      is_office_day: isOfficeDay,
      is_weekend: isWeekend,
      morning_energy: morningEnergy,
      inferred_reason: reason || null,
      inferred_tags: tags,
      context_snapshot: context,
    });
  } catch (e) {
    console.error("logOverstimEvent failed", e);
  }
}
