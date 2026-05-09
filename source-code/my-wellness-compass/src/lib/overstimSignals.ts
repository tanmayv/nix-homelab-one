// Heuristics for *suggesting* freeze-mode based on context (without auto-activating).
// Returns a reason string when conditions look risky for overstimulation.

import type { CheckInAnswers } from "@/components/MorningCheckIn";

interface Args {
  isOfficeDay: boolean;
  dayOfWeek: number; // 0=Sun..6=Sat
  checkIn: CheckInAnswers;
  cycleWeek?: number | null;
}

export function detectOverstimRisk({ isOfficeDay, dayOfWeek, checkIn, cycleWeek }: Args): string | null {
  const isWeekend = dayOfWeek === 0 || dayOfWeek === 6;
  const lowEnergy = checkIn.energy === "low";
  const tenderWeek = cycleWeek === 1 || cycleWeek === 4;

  // Already says overwhelmed → not a risk, it's a fact
  if (checkIn.energy === ("overwhelmed" as any)) return null;

  if (isOfficeDay && (lowEnergy || tenderWeek)) {
    return "Office commute days can pile up fast. Want to slow it down?";
  }
  if (isWeekend && lowEnergy) {
    return "Weekends can get noisy too. Want to keep today small?";
  }
  if (lowEnergy && tenderWeek) {
    return "You're in a tender phase and running low. Permission to pause?";
  }
  return null;
}
