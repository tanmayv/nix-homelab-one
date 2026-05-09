// Maps a cycle day to one of 4 functional weeks per the user's rhythm framework.
// Week 1: 1-7  Period       — light tasks & tying loose ends, rest
// Week 2: 8-14 Follicular   — peak focus & visibility
// Week 3: 15-21 Early luteal — execution, finishing
// Week 4: 22-28+ Late luteal — reflection, planning, tender

export type CycleWeek = 1 | 2 | 3 | 4;

export interface WeekRhythm {
  week: CycleWeek;
  label: string;
  subtitle: string;
  focus: string[];
  morning: string;
  midday: string;
  evening: string;
  workNote: string;
  bannerTone: "sage" | "sky" | "peach" | "lavender";
}

export const WEEK_RHYTHMS: Record<CycleWeek, WeekRhythm> = {
  1: {
    week: 1,
    label: "Week 1 · Period",
    subtitle: "Tie up loose ends. Rest without guilt.",
    focus: ["Clear inbox & messages", "Tie up loose ends", "Rest", "Light review"],
    morning: "Slow start, no hard deadlines before 10am",
    midday: "1 meaningful task only",
    evening: "Protect completely — no work",
    workNote: "Avoid important presentations or confrontational conversations. Keep meeting load light.",
    bannerTone: "peach",
  },
  2: {
    week: 2,
    label: "Week 2 · Follicular / Ovulation",
    subtitle: "Peak energy. Deep work & visibility.",
    focus: ["Deep focused work", "Hard conversations", "Visibility", "New ideas"],
    morning: "Your deepest, hardest work — 90-min focus block",
    midday: "Meetings, collaboration, visibility",
    evening: "1 enriching thing — reading, walking, social",
    workNote: "Speak up in meetings. Schedule 1:1s. Ask for what you need. Push your best work into visibility.",
    bannerTone: "sage",
  },
  3: {
    week: 3,
    label: "Week 3 · Early Luteal",
    subtitle: "Steady. Execution & finishing.",
    focus: ["Execution", "Finishing things", "Detail work", "Consolidating"],
    morning: "Steady work, detail-oriented tasks",
    midday: "Wrap up loose ends, document your work",
    evening: "Begin winding down earlier",
    workNote: "Good week for your weekly manager update. Finish anything started in Week 2. Not the best week to start big new projects.",
    bannerTone: "sky",
  },
  4: {
    week: 4,
    label: "Week 4 · Late Luteal",
    subtitle: "Raw & sensitive. Reflect, don't decide.",
    focus: ["Reflection", "Planning next cycle", "Reduce inputs", "Self-care"],
    morning: "Gentle — journal, plan, light tasks",
    midday: "Handle only what's necessary",
    evening: "Magnesium, early sleep, no screens late",
    workNote: "If something feels off, note it and revisit next week. Your nervous system is extra perceptive now — honour it with softness, not big decisions.",
    bannerTone: "lavender",
  },
};

export function cycleDayToWeek(cycleDay: number): CycleWeek {
  if (cycleDay <= 7) return 1;
  if (cycleDay <= 14) return 2;
  if (cycleDay <= 21) return 3;
  return 4;
}

export function getWeekRhythm(cycleDay: number | undefined | null): WeekRhythm | null {
  if (!cycleDay) return null;
  return WEEK_RHYTHMS[cycleDayToWeek(cycleDay)];
}
