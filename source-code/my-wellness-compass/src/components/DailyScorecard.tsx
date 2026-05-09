import { useEffect, useMemo, useState } from "react";
import { Trophy, Check, ChevronRight } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { format } from "date-fns";
import { cn } from "@/lib/utils";
import { useNavigate } from "react-router-dom";
import type { DayPlanSummary } from "@/lib/todoPlan";
import { readDayState } from "@/lib/todoPlan";
import { buildSupplements, loadTakenSupplements } from "@/lib/supplements";
import type { CycleForecast } from "@/hooks/useCycleForecast";

// ── localStorage readers ──────────────────────────────────────────────────────

function loadPausesDone(): number {
  try {
    const raw = localStorage.getItem(`pause-reset-${format(new Date(), "yyyy-MM-dd")}`);
    if (!raw) return 0;
    return Object.values(JSON.parse(raw) as Record<string, boolean>).filter(Boolean).length;
  } catch { return 0; }
}

const MOVEMENT_IDS = ["movement", "movement-evening", "stretch", "outside-am", "outside-pm", "outside-evening"];
const WORK_IDS = ["camera-on", "work-posture", "work-close-loop"];
const LEARNING_IDS = ["learning-read", "learning-skill"];

function loadWorkScore(isWeekend: boolean, hour: number): { earned: number; max: number } {
  const applicable = isWeekend ? hour >= 8 : hour >= 9;
  if (!applicable) return { earned: 0, max: 0 };
  const ids = isWeekend ? LEARNING_IDS : WORK_IDS;
  const state = readDayState(format(new Date(), "yyyy-MM-dd"));
  const doneMap = state?.done ?? {};
  const doneCount = ids.filter((id) => doneMap[id]).length;
  return { earned: Math.round((doneCount / ids.length) * 10), max: 10 };
}

/**
 * Movement is only applicable (in the denominator) when:
 * - it has been done (suggestion ticked or custom workout done), OR
 * - the user explicitly added a custom workout task.
 * Default suggestions that the user hasn't interacted with are NOT counted
 * so they can't permanently drag the score below 100%.
 */
function loadMovementState(): { done: boolean; applicable: boolean } {
  const today = format(new Date(), "yyyy-MM-dd");
  const state = readDayState(today);
  if (!state) return { done: false, applicable: false };
  const done = state.done ?? {};
  const customs = (state.customs ?? []) as Array<{ id: string; category?: string }>;
  const deferred = (state.deferredSuggestions ?? []) as Array<{ id: string; category?: string }>;

  const isDone =
    MOVEMENT_IDS.some((id) => done[id]) ||
    [...customs, ...deferred].some((t) => t.category === "workout" && done[t.id]);

  const hasPlannedCustom =
    customs.some((t) => t.category === "workout") ||
    deferred.some((t) => t.category === "workout");

  return { done: isDone, applicable: isDone || hasPlannedCustom };
}

function suppWindowOpened(pairsWith: string | undefined, hour: number): boolean {
  switch (pairsWith) {
    case "breakfast": return hour >= 7;
    case "lunch":     return hour >= 11;
    case "snack":     return hour >= 14;
    case "dinner":    return hour >= 17;
    case "evening":   return hour >= 19;
    default:          return hour >= 7;
  }
}

/** Window has closed — supplement can no longer be taken. */
function suppWindowClosed(pairsWith: string | undefined, hour: number): boolean {
  switch (pairsWith) {
    case "breakfast": return hour >= 11;
    case "lunch":     return hour >= 16;
    case "snack":     return hour >= 18;
    default:          return false; // dinner / evening / unknown stay open
  }
}

function loadSupplementsProgress(
  forecast: CycleForecast | null,
  hour: number,
): { taken: number; applicable: number } {
  const supplements = buildSupplements(forecast, hour);
  const takenMap = loadTakenSupplements();
  const applicable = supplements.filter((s) => {
    if (takenMap[s.id]) return true;                      // taken → always count
    if (!suppWindowOpened(s.pairsWith, hour)) return false; // not yet open → skip
    if (suppWindowClosed(s.pairsWith, hour)) return false;  // window closed, not taken → drop from denominator
    return true;                                           // window open now → include
  });
  return {
    taken: applicable.filter((s) => takenMap[s.id]).length,
    applicable: applicable.length,
  };
}

function isGlassesDismissed(): boolean {
  try {
    return localStorage.getItem("glasses-reminder:dismissedOn") === format(new Date(), "yyyy-MM-dd");
  } catch { return false; }
}

function toggleGlasses(): void {
  const today = format(new Date(), "yyyy-MM-dd");
  try {
    if (localStorage.getItem("glasses-reminder:dismissedOn") === today) {
      localStorage.removeItem("glasses-reminder:dismissedOn");
    } else {
      localStorage.setItem("glasses-reminder:dismissedOn", today);
    }
  } catch {}
  window.dispatchEvent(new CustomEvent("skincare:changed"));
}

function isCheckInComplete(): boolean {
  try {
    const raw = localStorage.getItem(`checkin:${format(new Date(), "yyyy-MM-dd")}`);
    if (!raw) return false;
    const p = JSON.parse(raw);
    return !!(p.sleep && p.energy && p.intent);
  } catch { return false; }
}

const AM_IDS = ["am-cleanse", "am-vitc", "am-eye", "am-moist", "am-spf", "am-lip"];
const PM_IDS = ["pm-cleanse", "pm-active", "pm-eye", "pm-moist", "pm-lip"];

function loadSkincareProgress(): { amDone: number; pmDone: number } {
  try {
    const raw = localStorage.getItem(`skincare-${format(new Date(), "yyyy-MM-dd")}`);
    const done = raw ? (JSON.parse(raw) as Record<string, boolean>) : {};
    return {
      amDone: AM_IDS.filter((id) => done[id]).length,
      pmDone: PM_IDS.filter((id) => done[id]).length,
    };
  } catch { return { amDone: 0, pmDone: 0 }; }
}

/**
 * Score how well calorie intake tracks expected pace through the eating window.
 * Window: 7am–9pm. Before 7am (or expected < 50 kcal) → not yet applicable.
 */
function mealPaceScore(
  calories: number,
  targetCalories: number,
  hour: number,
  minute: number,
): { earned: number; max: number } {
  if (targetCalories <= 0) return { earned: 0, max: 0 };
  const nowMin = hour * 60 + minute;
  const startMin = 7 * 60;
  const endMin = 21 * 60;
  if (nowMin < startMin) return { earned: 0, max: 0 };
  const progress = Math.min(1, (nowMin - startMin) / (endMin - startMin));
  const expectedCals = targetCalories * progress;
  if (expectedCals < 50) return { earned: 0, max: 0 };
  const ratio = Math.min(1, calories / expectedCals);
  return { earned: Math.round(ratio * 10), max: 10 };
}

// ── Types ─────────────────────────────────────────────────────────────────────

interface Category {
  id: string;
  emoji: string;
  label: string;
  earned: number;
  max: number;
  /** True = tap toggles state (glasses only). False/undefined = tap navigates. */
  isToggle?: boolean;
  onTap?: () => void;
}

interface Props {
  todayPlan: DayPlanSummary;
  waterGlasses: number;
  waterGoal: number;
  totalCalories: number;
  targetCalories: number;
  forecast: CycleForecast | null;
}

export function DailyScorecard({
  todayPlan,
  waterGlasses,
  waterGoal,
  totalCalories,
  targetCalories,
  forecast,
}: Props) {
  const navigate = useNavigate();
  const scrollTo = (id: string) =>
    document.getElementById(id)?.scrollIntoView({ behavior: "smooth", block: "start" });

  const [lsTick, setLsTick] = useState(0);
  useEffect(() => {
    const interval = setInterval(() => setLsTick((t) => t + 1), 20_000);
    const refresh = () => setLsTick((t) => t + 1);
    window.addEventListener("supplements:changed", refresh);
    window.addEventListener("skincare:changed", refresh);
    window.addEventListener("todos:changed", refresh);
    return () => {
      clearInterval(interval);
      window.removeEventListener("supplements:changed", refresh);
      window.removeEventListener("skincare:changed", refresh);
      window.removeEventListener("todos:changed", refresh);
    };
  }, []);

  // Scoring data — no navigation in here so deps stay clean
  const rawCategories = useMemo(() => {
    const now = new Date();
    const hour = now.getHours();
    const minute = now.getMinutes();
    const dayOfWeek = now.getDay();
    const isWeekend = dayOfWeek === 0 || dayOfWeek === 6;

    const pausesDone = loadPausesDone();
    const { done: movedToday, applicable: movementApplicable } = loadMovementState();
    const supps = loadSupplementsProgress(forecast, hour);
    const glassesOn = isGlassesDismissed();
    const checkedIn = isCheckInComplete();
    const { amDone, pmDone } = loadSkincareProgress();

    // Skincare: AM (5am–16:59) → 8 pts; PM (17:00+) adds 7 pts
    const skincareAmMax = hour >= 5 ? 8 : 0;
    const skincarePmMax = hour >= 17 ? 7 : 0;
    const skincareMax = skincareAmMax + skincarePmMax;
    const amPts = skincareAmMax > 0 ? Math.round((amDone / AM_IDS.length) * skincareAmMax) : 0;
    const pmPts = skincarePmMax > 0 ? Math.round((pmDone / PM_IDS.length) * skincarePmMax) : 0;

    // Supplements: proportional to how many applicable ones are taken
    const suppMax = supps.applicable > 0 ? 15 : 0;
    const suppPts = suppMax > 0 ? Math.round((supps.taken / supps.applicable) * 15) : 0;

    // Water: always applicable
    const waterPts = waterGoal > 0 ? Math.min(15, Math.round((waterGlasses / waterGoal) * 15)) : 0;

    // Tasks: only applicable when the user has planned something
    const taskMax = todayPlan.plannedCount > 0 ? 20 : 0;
    const taskPts =
      taskMax > 0 ? Math.round((todayPlan.doneCount / todayPlan.plannedCount) * 20) : 0;

    // Pauses: only applicable after 9am
    const pauseMax = hour >= 9 ? 5 : 0;
    const pausePts =
      pauseMax > 0 ? Math.min(5, Math.round((pausesDone / 3) * 5)) : 0;

    // Glasses: applicable 7am–20:00; tappable toggle in the scorecard
    const glassesMax = hour >= 7 && hour < 20 ? 5 : 0;

    // Meals: nutrition pace within eating window
    const { earned: mealPts, max: mealMax } = mealPaceScore(
      totalCalories, targetCalories, hour, minute,
    );

    // Work habits (weekdays) / Learning (weekends)
    const { earned: workPts, max: workMax } = loadWorkScore(isWeekend, hour);

    return [
      { id: "checkin",  emoji: "☀️", label: "Morning check-in", earned: checkedIn ? 5 : 0, max: 5 },
      { id: "glasses",  emoji: "👓", label: glassesOn ? "Glasses on" : "Put glasses on", earned: glassesOn ? glassesMax : 0, max: glassesMax },
      { id: "work",     emoji: isWeekend ? "📚" : "💼", label: isWeekend ? "Learning" : "Work habits", earned: workPts, max: workMax },
      { id: "tasks",    emoji: "✅", label: "To-dos",           earned: taskPts,  max: taskMax },
      { id: "water",    emoji: "💧", label: "Water",            earned: waterPts, max: 15 },
      { id: "meals",    emoji: "🍽️", label: "Nutrition pace",  earned: mealPts,  max: mealMax },
      { id: "supps",    emoji: "💊", label: "Supplements",     earned: suppPts,  max: suppMax },
      { id: "skincare", emoji: "🧴", label: "Skincare",        earned: amPts + pmPts, max: skincareMax },
      { id: "pauses",   emoji: "🌿", label: "Pauses & rest",   earned: pausePts, max: pauseMax },
      { id: "movement", emoji: "🏃", label: "Movement",        earned: movedToday ? 10 : 0, max: movementApplicable ? 10 : 0 },
    ];
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [lsTick, waterGlasses, waterGoal, totalCalories, targetCalories, forecast,
      todayPlan.doneCount, todayPlan.plannedCount]);

  // Attach navigation / toggle actions
  const TAP: Record<string, () => void> = {
    glasses:  toggleGlasses,
    tasks:    () => navigate("/todo"),
    water:    () => scrollTo("section-water"),
    meals:    () => scrollTo("section-meals"),
    supps:    () => scrollTo("section-supps"),
    skincare: () => scrollTo("section-skincare"),
    pauses:   () => scrollTo("section-pauses"),
    work:     () => navigate("/todo"),
    movement: () => navigate("/todo"),
  };

  const categories: Category[] = rawCategories.map((c) => ({
    ...c,
    isToggle: c.id === "glasses",
    onTap: c.max > 0 ? TAP[c.id] : undefined,
  }));

  // Normalised score: earned / applicable_max → 0–100
  const totalEarned = categories.reduce((s, c) => s + c.earned, 0);
  const totalApplicableMax = categories.reduce((s, c) => s + c.max, 0);
  const displayScore = totalApplicableMax > 0
    ? Math.round((totalEarned / totalApplicableMax) * 100)
    : 0;

  const verdict =
    displayScore >= 85
      ? { text: "Brilliant day — you showed up everywhere", tone: "text-sage font-medium" }
      : displayScore >= 65
      ? { text: "Solid effort — a few more wins to go", tone: "text-lavender font-medium" }
      : displayScore >= 40
      ? { text: "Good start — every point counts", tone: "text-peach font-medium" }
      : { text: "Start with one thing — the score will follow", tone: "text-muted-foreground" };

  // Only render categories that are currently applicable
  const visible = categories.filter((c) => c.max > 0);
  const half = Math.ceil(visible.length / 2);
  const left = visible.slice(0, half);
  const right = visible.slice(half);

  const renderRow = (c: Category) => {
    const pct = c.max > 0 ? (c.earned / c.max) * 100 : 0;
    const done = c.earned >= c.max && c.max > 0;
    const pctLabel = `${Math.round(pct)}%`;

    return (
      <div
        key={c.id}
        className={cn(
          "flex items-center gap-1.5 rounded-lg transition-colors",
          c.onTap
            ? "cursor-pointer -mx-1 px-1 hover:bg-background/50 active:bg-background/70"
            : "",
        )}
        onClick={c.onTap}
        role={c.onTap ? "button" : undefined}
        tabIndex={c.onTap ? 0 : undefined}
        onKeyDown={c.onTap ? (e) => { if (e.key === "Enter" || e.key === " ") c.onTap!(); } : undefined}
      >
        <span className="text-sm w-4 text-center leading-none shrink-0">{c.emoji}</span>
        <div className="flex-1 min-w-0">
          <div className="flex items-center justify-between gap-1 mb-0.5">
            <span
              className={cn(
                "text-[11px] font-medium leading-tight truncate",
                done ? "text-sage" : "text-foreground/80",
              )}
            >
              {c.label}
            </span>
            <div className="flex items-center gap-0.5 shrink-0">
              {done ? (
                <Check className="h-3 w-3 text-sage" strokeWidth={2.5} />
              ) : (
                <span className="text-[10px] text-muted-foreground tabular-nums">{pctLabel}</span>
              )}
              {/* Show a chevron for navigation rows (not toggle, not passive) */}
              {c.onTap && !c.isToggle && !done && (
                <ChevronRight className="h-3 w-3 text-muted-foreground/50" />
              )}
            </div>
          </div>
          <div className="h-1 rounded-full bg-background/60 overflow-hidden">
            <div
              className={cn(
                "h-full rounded-full transition-all",
                done ? "bg-sage" : pct > 0 ? "bg-lavender/70" : "",
              )}
              style={{ width: `${pct}%` }}
            />
          </div>
        </div>
      </div>
    );
  };

  return (
    <Card className="bg-lavender-light border border-white/10">
      <CardContent className="p-4">
        <div className="flex items-center justify-between mb-2">
          <div className="flex items-center gap-2">
            <Trophy className="h-4 w-4 text-lavender shrink-0" />
            <span className="font-semibold text-sm">Today's Score</span>
          </div>
          <div className="flex items-baseline gap-1">
            <span className="text-5xl font-black text-lavender tabular-nums leading-none tracking-tight number-glow">
              {displayScore}
            </span>
            <span className="text-sm text-muted-foreground">/100</span>
          </div>
        </div>

        <div className="h-2 rounded-full bg-background/70 overflow-hidden mb-1">
          <div
            className="h-full rounded-full bg-lavender transition-all"
            style={{ width: `${displayScore}%` }}
          />
        </div>
        <p className={cn("text-xs mb-4", verdict.tone)}>{verdict.text}</p>

        <div className="grid grid-cols-2 gap-x-4 gap-y-2">
          <div className="space-y-2">{left.map(renderRow)}</div>
          <div className="space-y-2">{right.map(renderRow)}</div>
        </div>
      </CardContent>
    </Card>
  );
}
