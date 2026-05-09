// Derives a single normalized energy level from the morning check-in answer
// (low/okay/great) and any logged 1–5 energy ratings from energy_logs.
// Used across meal suggestions, water nudges, snack cards, and supplement
// highlighting so the whole dashboard reacts coherently to how the user feels.

export type EnergyLevel = "low" | "normal" | "high";

interface Args {
  /** Morning check-in answer (low/okay/great/overwhelmed). */
  checkInEnergy?: "low" | "okay" | "great" | "overwhelmed";
  /** Average of morning_energy + evening_energy from energy_logs (1–5). */
  loggedAverage?: number | null;
}

export function deriveEnergyLevel({ checkInEnergy, loggedAverage }: Args): EnergyLevel {
  // Logged 1–5 rating is the most precise signal — prefer it when present.
  if (typeof loggedAverage === "number" && loggedAverage > 0) {
    if (loggedAverage <= 2.4) return "low";
    if (loggedAverage >= 4) return "high";
    return "normal";
  }
  // "overwhelmed" reads as low energy for downstream nudges (water, snacks, supps).
  if (checkInEnergy === "low" || checkInEnergy === "overwhelmed") return "low";
  if (checkInEnergy === "great") return "high";
  return "normal";
}
