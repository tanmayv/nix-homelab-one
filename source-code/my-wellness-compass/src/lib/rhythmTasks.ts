// Cycle-week-aware "rhythm" tasks that get injected into the Today's to-do list.
import type { SuggestedTask } from "./todoSuggestions";
import type { CycleWeek } from "./cycleWeek";

export function buildRhythmTasks(cycleWeek: CycleWeek | null, hour: number): SuggestedTask[] {
  if (!cycleWeek) return [];

  const list: SuggestedTask[] = [];
  const dow = new Date().getDay(); // 0=Sun ... 6=Sat
  const isFriday = dow === 5;
  const isWeekday = dow >= 1 && dow <= 5;
  const isWeekend = dow === 0 || dow === 6;

  // ===== WEEKDAY (work-flavoured) rhythm =====
  if (isWeekday && hour < 12) {
    if (cycleWeek === 2) {
      list.push({
        id: "rhythm-deep-1",
        category: "office",
        label: "90-min deep work block",
        detail: "Peak week — your hardest, most important task. Phone away, one tab.",
      });
      list.push({
        id: "rhythm-deep-2",
        category: "office",
        label: "Visibility moment",
        detail: "Speak up, send the update, schedule the 1:1 — push your best work into view",
      });
    } else if (cycleWeek === 3) {
      list.push({
        id: "rhythm-deep-1",
        category: "office",
        label: "90-min focus block",
        detail: "Steady execution week — finish what you started in Week 2",
      });
    } else if (cycleWeek === 1) {
      list.push({
        id: "rhythm-light-1",
        category: "office",
        label: "1 meaningful task",
        detail: "Period week — pick the one thing that matters and let everything else be maintenance",
      });
    } else if (cycleWeek === 4) {
      list.push({
        id: "rhythm-light-1",
        category: "office",
        label: "Plan, don't decide",
        detail: "Sensitive week — journal, draft, prep next cycle. No big calls today.",
      });
    }
  }

  // Friday weekly update — Friday afternoon onwards
  if (isFriday && hour >= 13) {
    list.push({
      id: "rhythm-friday-update",
      category: "office",
      label: "3-line manager update",
      detail: "What I produced · what's blocked · plan for next week. 10 min, compounds significantly.",
    });
  }

  // ===== WEEKEND (personal / social) rhythm =====
  // Tuned to the cycle week, but framed around connection, rest, and personal joy.
  if (isWeekend && hour < 14) {
    if (cycleWeek === 2) {
      list.push({
        id: "rhythm-weekend-social",
        category: "personal",
        label: "Make a plan with someone",
        detail: "Peak week — energy's high, reach out for a coffee, walk, or call",
      });
    } else if (cycleWeek === 3) {
      list.push({
        id: "rhythm-weekend-social",
        category: "personal",
        label: "Quality time with people you love",
        detail: "Steady week — slower hangout, cook together, long chat",
      });
    } else if (cycleWeek === 1) {
      list.push({
        id: "rhythm-weekend-rest",
        category: "selfcare",
        label: "Cosy day in",
        detail: "Period week — book, blanket, tea. Cancel guilt-free if you need to.",
      });
    } else if (cycleWeek === 4) {
      list.push({
        id: "rhythm-weekend-rest",
        category: "selfcare",
        label: "Gentle solo time",
        detail: "Sensitive week — journal, slow walk, warm bath. Low-stim social only.",
      });
    }
  }

  // Week 4 evening reset (works any day)
  if (cycleWeek === 4 && hour >= 19) {
    list.push({
      id: "rhythm-w4-evening",
      category: "selfcare",
      label: "Magnesium + early sleep",
      detail: "Late luteal — screens off early, magnesium, gentle wind-down",
    });
  }

  return list;
}
