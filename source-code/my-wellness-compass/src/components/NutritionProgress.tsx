import { useState, useMemo, useRef } from "react";
import { Utensils, Sparkles, Trash2, ChevronDown, Check } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { AddMealDialog } from "@/components/AddMealDialog";
import { NutritionTargets } from "@/lib/nutritionTargets";
import { cn } from "@/lib/utils";
import { getNextMealSuggestion } from "@/lib/nextMealSuggestion";
import * as api from "@/lib/apiClient";
import type { CycleForecast } from "@/hooks/useCycleForecast";
import { motion, AnimatePresence } from "framer-motion";

interface Totals {
  calories: number;
  protein: number;
  carbs: number;
  fiber: number;
  sugar: number;
}

interface Meal {
  id: string;
  meal_type: string;
  description?: string | null;
  calories?: number | null;
  protein_g?: number | null;
  carbs_g?: number | null;
  fat_g?: number | null;
}

interface Props {
  totals: Totals;
  targets: NutritionTargets;
  hasMeals: boolean;
  loggedMealTypes: string[];
  meals?: Meal[];
  forecast: CycleForecast | null;
  onAdded: () => void;
  energy?: import("@/lib/energyLevel").EnergyLevel;
}

const ROWS: { key: keyof Totals; label: string; unit: string }[] = [
  { key: "calories", label: "Calories", unit: "" },
  { key: "protein",  label: "Protein",  unit: "g" },
  { key: "carbs",    label: "Carbs",    unit: "g" },
  { key: "fiber",    label: "Fiber",    unit: "g" },
  { key: "sugar",    label: "Sugar",    unit: "g" },
];

function isConcerning(key: keyof Totals, pct: number): boolean {
  if (key === "sugar")    return pct > 100;
  if (key === "calories") return pct > 120;
  if (key === "carbs")    return pct > 120;
  return false;
}

function isGoalNutrient(key: keyof Totals): boolean {
  return key !== "sugar";
}

export function NutritionProgress({ totals, targets, hasMeals, loggedMealTypes, meals = [], forecast, onAdded, energy = "normal" }: Props) {
  const loggedDescriptions = meals.map((m) => m.description).filter((d): d is string => Boolean(d));
  const next = getNextMealSuggestion(loggedMealTypes, forecast, targets, totals, [], energy, new Date(), loggedDescriptions);
  const [showMeals, setShowMeals] = useState(false);
  const [deletingId, setDeletingId] = useState<string | null>(null);

  const celebrated = useRef<Set<string>>(new Set());

  const expectedPct = useMemo(() => {
    const now = new Date();
    const minutes = now.getHours() * 60 + now.getMinutes();
    const startMin = 7 * 60;
    const endMin = 21 * 60;
    if (minutes <= startMin) return 0;
    if (minutes >= endMin) return 100;
    return ((minutes - startMin) / (endMin - startMin)) * 100;
  }, []);

  const deleteMeal = async (id: string) => {
    setDeletingId(id);
    await api.deleteMeal(id).catch(() => {});
    setDeletingId(null);
    onAdded();
  };

  return (
    <Card className="bg-muted/50">
      <CardContent className="p-4">
        <div className="flex items-center justify-between mb-3">
          <div className="flex items-center gap-2">
            <Utensils className="h-5 w-5 text-peach" />
            <span className="font-semibold">Today's Nutrition</span>
          </div>
          <AddMealDialog onAdded={onAdded} loggedMealTypes={loggedMealTypes} />
        </div>

        {!hasMeals ? (
          <p className="text-sm text-muted-foreground">Tap + to log a meal</p>
        ) : (
          <div className="space-y-2.5">
            {ROWS.map(({ key, label, unit }) => {
              const consumed = Math.round(totals[key]);
              const target = targets[key];
              const pct = target > 0 ? Math.round((consumed / target) * 100) : 0;
              const barWidth = Math.min(pct, 100);
              const concerning = isConcerning(key, pct);
              const achieved = pct >= 100 && isGoalNutrient(key);

              const justAchieved = achieved && !celebrated.current.has(key);
              if (justAchieved) celebrated.current.add(key);

              return (
                <div key={key} className="space-y-1">
                  <div className="flex items-baseline justify-between text-sm">
                    <div className="flex items-center gap-1.5">
                      <span className={cn("font-medium", achieved && "text-sage", concerning && "text-destructive")}>
                        {label}
                      </span>
                      <AnimatePresence>
                        {achieved && (
                          <motion.span
                            key={`${key}-check`}
                            initial={{ scale: 0, opacity: 0 }}
                            animate={{ scale: 1, opacity: 1 }}
                            transition={{ type: "spring", stiffness: 500, damping: 18 }}
                          >
                            <Check className="h-3.5 w-3.5 text-sage" strokeWidth={2.5} />
                          </motion.span>
                        )}
                      </AnimatePresence>
                    </div>
                    <span className={cn(
                      "tabular-nums text-xs",
                      concerning ? "text-destructive font-semibold" :
                      achieved   ? "text-sage font-medium" :
                                   "text-muted-foreground",
                    )}>
                      {consumed}{unit} / {target}{unit}
                      <span className="ml-1.5">{pct}%</span>
                    </span>
                  </div>

                  <div className="relative h-1.5 w-full">
                    <div className="h-1.5 w-full rounded-full bg-secondary overflow-hidden">
                      <motion.div
                        className={cn(
                          "h-full rounded-full",
                          concerning ? "bg-destructive" : achieved ? "bg-sage" : "bg-sage/70",
                        )}
                        style={{ width: `${barWidth}%` }}
                        animate={justAchieved ? { scaleY: [1, 1.6, 1] } : {}}
                        transition={{ duration: 0.4, ease: "easeOut" }}
                      />
                    </div>
                    {expectedPct > 0 && expectedPct < 100 && !concerning && (
                      <div
                        className="absolute top-1/2 -translate-y-1/2 h-3 w-px bg-foreground/25"
                        style={{ left: `${expectedPct}%` }}
                        aria-hidden
                      />
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}

        {meals.length > 0 && (
          <div className="mt-3">
            <button
              type="button"
              onClick={() => setShowMeals((v) => !v)}
              className="flex items-center gap-1.5 text-xs text-muted-foreground hover:text-foreground py-1 w-full text-left"
            >
              <ChevronDown className={cn("h-3.5 w-3.5 transition-transform shrink-0", showMeals && "rotate-180")} />
              {showMeals ? "Hide" : "Show"} logged meals ({meals.length})
            </button>
            {showMeals && (
              <div className="mt-1.5 space-y-1.5">
                {meals.map((m) => (
                  <div key={m.id} className="flex items-center gap-2 rounded-lg bg-background/70 px-3 py-2">
                    <div className="flex-1 min-w-0">
                      <p className="text-xs font-medium capitalize leading-tight">{m.meal_type}</p>
                      {m.description && (
                        <p className="text-[11px] text-muted-foreground truncate mt-0.5">{m.description}</p>
                      )}
                      {m.calories != null && (
                        <p className="text-[11px] text-muted-foreground">
                          {m.calories} cal
                          {m.protein_g != null && ` · ${m.protein_g}g protein`}
                        </p>
                      )}
                    </div>
                    <button
                      type="button"
                      onClick={() => deleteMeal(m.id)}
                      disabled={deletingId === m.id}
                      aria-label="Delete meal"
                      className="text-muted-foreground hover:text-destructive transition-colors p-1 shrink-0 disabled:opacity-40"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>
        )}

        {next && (
          <div className="mt-3 rounded-lg bg-background/70 p-2.5 space-y-1">
            <div className="flex items-center gap-1.5">
              <Sparkles className="h-3.5 w-3.5 text-peach" />
              <span className="text-xs font-semibold capitalize">Next: {next.meal}</span>
            </div>
            {next.ideas.length > 1 ? (
              <div className="-mx-2.5 px-2.5 overflow-x-auto scrollbar-none">
                <div className="flex gap-2 snap-x snap-mandatory pb-1">
                  {next.ideas.map((idea, i) => (
                    <div
                      key={i}
                      className="snap-start shrink-0 w-[78%] rounded-md bg-card border border-border/50 px-2.5 py-2 text-xs text-foreground/80 leading-snug"
                    >
                      <div className="flex items-center gap-1.5 flex-wrap">
                        <span className="text-[10px] uppercase tracking-wide text-muted-foreground font-semibold">
                          Option {i + 1}
                        </span>
                        {i === 0 && next.topReason && (
                          <span className="text-[9px] uppercase tracking-wide font-semibold rounded-full bg-peach/20 text-peach px-1.5 py-0.5">
                            {next.topReason}
                          </span>
                        )}
                      </div>
                      <span className="block mt-0.5">{idea}</span>
                    </div>
                  ))}
                </div>
              </div>
            ) : (
              <p className="text-xs text-foreground/80">{next.idea}</p>
            )}
            <p className="text-[11px] text-muted-foreground italic">— {next.hint}</p>
            {next.energyNote && (
              <p className="text-[11px] text-lavender font-medium leading-snug pt-0.5">
                ⚡ {next.energyNote}
              </p>
            )}
          </div>
        )}
      </CardContent>
    </Card>
  );
}
