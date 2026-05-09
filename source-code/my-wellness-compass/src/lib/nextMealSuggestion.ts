import type { CycleForecast } from "@/hooks/useCycleForecast";
import type { NutritionTargets } from "./nutritionTargets";
import type { Supplement } from "./supplements";
import type { EnergyLevel } from "./energyLevel";

export type MealType = "breakfast" | "lunch" | "snack" | "dinner";

interface Totals {
  calories: number;
  protein: number;
  carbs: number;
  fiber: number;
  sugar: number;
}

export interface NextMealSuggestion {
  meal: MealType;
  /** Primary idea (first of `ideas`). Kept for back-compat. */
  idea: string;
  /** Up to 3 scrollable alternatives so the user can pick what they have ingredients for. */
  ideas: string[];
  hint: string; // adaptation note based on remaining debt
  /** Optional energy-aware nudge (e.g. "Low energy → add iron + warm spices"). */
  energyNote?: string;
  /** Why Option 1 was picked (e.g. "Best for protein"). undefined when no gap dominates. */
  topReason?: string;
}

// Default cutoff hours — after this hour we assume that meal slot is over
const MEAL_WINDOWS: Record<MealType, { start: number; end: number }> = {
  breakfast: { start: 5, end: 11 },
  lunch: { start: 11, end: 15 },
  snack: { start: 15, end: 18 },
  dinner: { start: 18, end: 23 },
};

const ORDER: MealType[] = ["breakfast", "lunch", "snack", "dinner"];

// ===== Keyword-based macro estimator for an idea string =====
interface IdeaMacros {
  protein: number;
  fiber: number;
  calories: number;
  sugar: number;
}

const HIGH_PROTEIN = [
  { kw: "paneer", p: 14, c: 180 },
  { kw: "chicken", p: 25, c: 200 },
  { kw: "fish", p: 22, c: 180 },
  { kw: "egg", p: 7, c: 80 }, // per egg-mention
  { kw: "tofu", p: 12, c: 140 },
  { kw: "rajma", p: 14, c: 200 },
  { kw: "chickpea", p: 13, c: 190 },
  { kw: "chana", p: 13, c: 190 },
  { kw: "dal", p: 12, c: 180 },
  { kw: "lentil", p: 12, c: 180 },
  { kw: "sprouts", p: 8, c: 100, f: 5 },
  { kw: "greek yog", p: 12, c: 100 },
  { kw: "hummus", p: 6, c: 150 },
  { kw: "milk", p: 6, c: 90 },
] as const;

const HIGH_FIBER = [
  { kw: "spinach", f: 4, c: 30 },
  { kw: "palak", f: 4, c: 30 },
  { kw: "broccoli", f: 5, c: 40 },
  { kw: "salad", f: 5, c: 50 },
  { kw: "kachumber", f: 4, c: 40 },
  { kw: "beetroot", f: 4, c: 50 },
  { kw: "cucumber", f: 2, c: 20 },
  { kw: "berries", f: 4, c: 60 },
  { kw: "fruit", f: 3, c: 70 },
  { kw: "veg", f: 3, c: 50 },
  { kw: "raita", f: 1, c: 80, p: 4 },
] as const;

const CALORIE_DENSE = [
  { kw: "ghee", c: 100 },
  { kw: "peanut butter", c: 180, p: 7 },
  { kw: "almond butter", c: 180, p: 6 },
  { kw: "dark chocolate", c: 150, s: 12 },
  { kw: "dates", c: 80, s: 16 },
  { kw: "jaggery", c: 60, s: 14 },
  { kw: "makhana", c: 120 },
  { kw: "nuts", c: 170, p: 5 },
  { kw: "almond", c: 80, p: 3 },
  { kw: "cashew", c: 100 },
] as const;

const WHOLEGRAIN = [
  { kw: "oats", p: 5, f: 4, c: 180 },
  { kw: "quinoa", p: 6, f: 4, c: 200 },
  { kw: "brown rice", p: 4, f: 3, c: 200 },
  { kw: "multigrain", p: 4, f: 4, c: 180 },
  { kw: "ragi", p: 4, f: 4, c: 180 },
  { kw: "sweet potato", p: 2, f: 4, c: 150 },
  { kw: "millet", p: 4, f: 4, c: 180 },
] as const;

const REFINED_CARB = [
  { kw: "white rice", p: 3, f: 1, c: 220 },
  { kw: "bread", p: 3, f: 1, c: 160 },
  { kw: "toast", p: 3, f: 1, c: 160 },
  { kw: "paratha", p: 4, f: 2, c: 240 },
  { kw: "dosa", p: 4, f: 1, c: 180 },
  { kw: "chapati", p: 3, f: 2, c: 110 },
  { kw: "roti", p: 3, f: 2, c: 110 },
  { kw: "naan", p: 4, f: 1, c: 250 },
] as const;

const SWEET = [
  { kw: "sugar", s: 10 },
  { kw: "honey", s: 12 },
  { kw: "halwa", s: 18, c: 200 },
  { kw: "kheer", s: 16, c: 220 },
  { kw: "ladoo", s: 14, c: 180 },
] as const;

function countMatches(text: string, kw: string): number {
  if (!kw) return 0;
  // Count non-overlapping occurrences
  const escaped = kw.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const matches = text.match(new RegExp(escaped, "g"));
  return matches ? matches.length : 0;
}

export function estimateIdeaMacros(idea: string): IdeaMacros {
  const text = idea.toLowerCase();
  let protein = 0;
  let fiber = 0;
  let calories = 0;
  let sugar = 0;

  const apply = (
    list: ReadonlyArray<{ kw: string; p?: number; f?: number; c?: number; s?: number }>,
    capPerItem = 2,
  ) => {
    for (const item of list) {
      const n = Math.min(countMatches(text, item.kw), capPerItem);
      if (n === 0) continue;
      protein += (item.p ?? 0) * n;
      fiber += (item.f ?? 0) * n;
      calories += (item.c ?? 0) * n;
      sugar += (item.s ?? 0) * n;
    }
  };

  apply(HIGH_PROTEIN);
  apply(HIGH_FIBER);
  apply(CALORIE_DENSE);
  apply(WHOLEGRAIN, 1);
  apply(REFINED_CARB, 1);
  apply(SWEET);

  // Cap at realistic single-serving values
  return {
    protein: Math.min(protein, 45),
    fiber: Math.min(fiber, 18),
    calories: Math.min(calories, 800),
    sugar: Math.min(sugar, 30),
  };
}

function scoreIdea(macros: IdeaMacros, deficit: { protein: number; fiber: number; calories: number }, sugarOver: boolean): number {
  let score =
    Math.min(macros.protein, deficit.protein) * 3 +
    Math.min(macros.fiber, deficit.fiber) * 2 +
    Math.min(macros.calories, deficit.calories) * 0.05;
  if (sugarOver && macros.sugar > 0) {
    score -= macros.sugar * 1.5;
  }
  return score;
}

function extractFoodKeywords(text: string): string[] {
  return text.toLowerCase().replace(/[^a-z\s]/g, " ").split(/\s+/).filter((w) => w.length >= 5);
}

function ideaMatchesLogged(idea: string, loggedKeywords: Set<string>): boolean {
  return extractFoodKeywords(idea).some((w) => loggedKeywords.has(w));
}

/**
 * Pick the next meal slot that:
 *  - hasn't been logged yet, AND
 *  - whose window hasn't fully passed (or is the upcoming one)
 * If all logged or all passed, returns null.
 */
export function getNextMealSuggestion(
  loggedMealTypes: string[],
  forecast: CycleForecast | null,
  targets: NutritionTargets,
  totals: Totals,
  _untakenSupplementsUnused: Supplement[] = [],
  energy: EnergyLevel = "normal",
  now: Date = new Date(),
  loggedDescriptions: string[] = [],
): NextMealSuggestion | null {
  if (!forecast) return null;
  const hour = now.getHours();
  const logged = new Set(loggedMealTypes.map((m) => m.toLowerCase()));

  // Find the earliest meal slot that is still relevant
  let pick: MealType | null = null;
  for (const meal of ORDER) {
    if (logged.has(meal)) continue;
    const { end } = MEAL_WINDOWS[meal];
    // If the window hasn't ended, it's the next one
    if (hour < end) {
      pick = meal;
      break;
    }
  }
  // If everything in past windows is logged but nothing upcoming, fall back to next not-logged
  if (!pick) {
    pick = ORDER.find((m) => !logged.has(m)) ?? null;
  }
  if (!pick) return null;

  const primary = forecast.meals[pick];
  const altList = forecast.mealAlternatives?.[pick] ?? [primary];

  // Macro debt → adaptation hint
  const remainingCal = targets.calories - totals.calories;
  const remainingProtein = targets.protein - totals.protein;
  const remainingFiber = targets.fiber - totals.fiber;
  const sugarOver = totals.sugar - targets.sugar;

  // Dedupe candidates first
  const seen = new Set<string>();
  const candidates: string[] = [];
  for (const item of [primary, ...altList]) {
    if (item && !seen.has(item)) {
      seen.add(item);
      candidates.push(item);
    }
  }

  // Filter candidates that repeat food already eaten today
  const loggedKeywords = new Set(loggedDescriptions.flatMap(extractFoodKeywords));
  const withoutRepeats = loggedKeywords.size > 0
    ? candidates.filter((c) => !ideaMatchesLogged(c, loggedKeywords))
    : candidates;
  const finalCandidates = withoutRepeats.length > 0 ? withoutRepeats : candidates;

  // Score each candidate against today's deficits, then sort desc
  const deficit = {
    protein: Math.max(0, remainingProtein),
    fiber: Math.max(0, remainingFiber),
    calories: Math.max(0, remainingCal),
  };
  const scored = finalCandidates.map((c) => {
    const macros = estimateIdeaMacros(c);
    return { idea: c, macros, score: scoreIdea(macros, deficit, sugarOver > 0) };
  });
  scored.sort((a, b) => b.score - a.score);
  const ideas = scored.slice(0, 3).map((s) => s.idea);
  const idea = ideas[0];

  // Determine topReason for the winning option
  let topReason: string | undefined;
  const top = scored[0];
  if (top) {
    const proteinClosed = deficit.protein > 0 ? Math.min(top.macros.protein, deficit.protein) / deficit.protein : 0;
    const fiberClosed = deficit.fiber > 0 ? Math.min(top.macros.fiber, deficit.fiber) / deficit.fiber : 0;
    // Dominant gap = the one that is largest as a fraction of its target
    const proteinGapFrac = deficit.protein / targets.protein;
    const fiberGapFrac = deficit.fiber / targets.fiber;
    const calGapFrac = deficit.calories / targets.calories;
    const dominantIsCalories = calGapFrac > 0.4 && calGapFrac >= proteinGapFrac && calGapFrac >= fiberGapFrac;

    if (proteinClosed > 0.4 && proteinGapFrac >= fiberGapFrac) {
      topReason = "Best for protein";
    } else if (fiberClosed > 0.4) {
      topReason = "Best for fiber";
    } else if (dominantIsCalories && top.macros.calories >= 250) {
      topReason = "Most filling";
    }
  }

  const hints: string[] = [];
  if (remainingProtein > targets.protein * 0.5) {
    hints.push("add an extra egg or paneer for more protein");
  }
  if (remainingFiber > targets.fiber * 0.5) {
    hints.push("load up on veggies/salad for fiber");
  }
  if (remainingCal < targets.calories * 0.2 && pick !== "breakfast") {
    hints.push("keep portions light — calorie budget is tight");
  } else if (remainingCal > targets.calories * 0.5 && pick === "dinner") {
    hints.push("don't undereat — you're below today's calories");
  }
  if (sugarOver > 0) {
    hints.push("skip sweet add-ons — sugar already over for today");
  }

  const hint = hints.length > 0 ? hints[0] : "balanced for your phase";

  // ===== Energy-aware nudge =====
  // Low → grounding, warm, iron/protein-rich; High → lighter, fresher, raw OK.
  let energyNote: string | undefined;
  if (energy === "low") {
    if (pick === "breakfast") {
      energyNote = "Low energy — go warm: oats with ghee + dates, or eggs on toast (skip cold smoothie today)";
    } else if (pick === "lunch") {
      energyNote = "Low energy — add iron-rich greens (spinach/beetroot) + grounding carbs (rice or sweet potato)";
    } else if (pick === "snack") {
      energyNote = "Low energy — pick something cooked & cosy: warm milk + dates, or peanut chikki";
    } else {
      energyNote = "Low energy — keep it warm & easy to digest (khichdi, soup) and eat a bit earlier";
    }
  } else if (energy === "high") {
    if (pick === "breakfast" || pick === "lunch") {
      energyNote = "High energy — fresh & light works: salads, fruit, lean protein";
    } else if (pick === "snack") {
      energyNote = "High energy — fresh fruit or sprouts will keep you light";
    }
  }

  return { meal: pick, idea, ideas, hint, energyNote, topReason };
}
