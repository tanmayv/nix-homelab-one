import { useEffect, useState } from "react";
import { Pill, Check, Sparkles } from "lucide-react";
import { motion } from "framer-motion";
import { Card, CardContent } from "@/components/ui/card";
import { cn } from "@/lib/utils";
import type { CycleForecast } from "@/hooks/useCycleForecast";
import { applyOverrides } from "@/lib/customizations";
import { useCustomizations } from "@/hooks/useCustomizations";
import {
  buildSupplements,
  getSupplementsStorageKey,
  loadTakenSupplements,
  type Supplement,
} from "@/lib/supplements";

interface Props {
  forecast: CycleForecast | null;
  energy?: import("@/lib/energyLevel").EnergyLevel;
  loggedDescriptions?: string[];
}

export type { Supplement };
export { getAllSupplements } from "@/lib/supplements";

// Supplements worth flagging on low-energy days.
const LOW_ENERGY_PRIORITY = new Set(["vit-b", "magnesium", "omega"]);

/**
 * Decide whether a supplement is "due now" based on its `pairsWith` window.
 * Items outside their window stay hidden so the list only shows what's relevant.
 * Once the window has fully passed, items also drop off (with a small grace period).
 */
function isDueNow(pairsWith: Supplement["pairsWith"], hour: number): boolean {
  switch (pairsWith) {
    case "breakfast":
      return hour < 11;
    case "lunch":
      return hour >= 11 && hour < 16;
    case "snack":
      return hour >= 14 && hour < 18;
    case "dinner":
      return hour >= 17 && hour < 22;
    case "evening":
      return hour >= 19;
    default:
      // Untagged items: always available
      return true;
  }
}

export function SupplementsCard({ forecast, energy = "normal", loggedDescriptions = [] }: Props) {
  const storageKey = getSupplementsStorageKey();
  const [taken, setTaken] = useState<Record<string, boolean>>(() => loadTakenSupplements());

  useEffect(() => {
    setTaken(loadTakenSupplements());
  }, [storageKey]);

  const toggle = (id: string) => {
    const next = { ...taken, [id]: !taken[id] };
    setTaken(next);
    localStorage.setItem(storageKey, JSON.stringify(next));
    // Notify other components (e.g. NutritionProgress next-meal box) that supplement state changed.
    window.dispatchEvent(new CustomEvent("supplements:changed"));
  };

  const overrides = useCustomizations("supplements");
  const hour = new Date().getHours();
  const allItems = applyOverrides(buildSupplements(forecast, hour, loggedDescriptions), overrides);
  // Total for today (used in the "X/Y" counter so the user sees progress vs. plan)
  const totalToday = allItems.length;
  const doneCount = allItems.filter((i) => taken[i.id]).length;
  // Only show items that are (a) due in the current time window AND (b) not yet ticked.
  const items = allItems.filter((i) => !taken[i.id] && isDueNow(i.pairsWith, hour));
  if (totalToday === 0) return null;

  // All ticked → show a brief "all done" state instead of vanishing the whole card.
  if (items.length === 0) {
    const allDone = doneCount === totalToday;
    return (
      <Card className="bg-sage-light">
        <CardContent className="p-4 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Pill className="h-5 w-5 text-sage" />
            <span className="font-semibold">Supplements</span>
          </div>
          {allDone ? (
            <motion.div
              initial={{ scale: 0.8, opacity: 0 }}
              animate={{ scale: 1, opacity: 1 }}
              transition={{ type: "spring", stiffness: 400, damping: 18 }}
              className="flex items-center gap-1.5 text-xs text-sage font-medium"
            >
              <Sparkles className="h-3.5 w-3.5" />
              All done for today!
            </motion.div>
          ) : (
            <span className="text-xs text-muted-foreground tabular-nums">
              Nothing due right now · {doneCount}/{totalToday}
            </span>
          )}
        </CardContent>
      </Card>
    );
  }

  return (
    <Card className="bg-sage-light">
      <CardContent className="p-4">
        <div className="flex items-center justify-between mb-3">
          <div className="flex items-center gap-2">
            <Pill className="h-5 w-5 text-sage" />
            <span className="font-semibold">Supplements</span>
          </div>
          <span className="text-xs text-muted-foreground tabular-nums">
            {doneCount}/{totalToday}
          </span>
        </div>
        <div className="space-y-2">
          {items.map((s) => {
            const done = !!taken[s.id];
            const isPriority = energy === "low" && LOW_ENERGY_PRIORITY.has(s.id);
            return (
              <button
                key={s.id}
                onClick={() => toggle(s.id)}
                className={cn(
                  "w-full flex items-start gap-2.5 rounded-lg p-2.5 text-left transition-colors",
                  done ? "bg-background/50" : "bg-background/80 hover:bg-background",
                  isPriority && !done && "ring-1 ring-lavender/60"
                )}
              >
                <div
                  className={cn(
                    "mt-0.5 h-4 w-4 rounded-full border-2 flex items-center justify-center shrink-0",
                    done ? "bg-sage border-sage" : "border-muted-foreground/40"
                  )}
                >
                  {done && <Check className="h-3 w-3 text-background" strokeWidth={3} />}
                </div>
                <div className="flex-1 min-w-0">
                  <div className="flex items-center gap-1.5 flex-wrap">
                    <p className={cn("text-sm font-medium leading-tight", done && "line-through text-muted-foreground")}>
                      {s.label}
                    </p>
                    {isPriority && !done && (
                      <span className="text-[9px] uppercase tracking-wide bg-lavender/20 text-lavender px-1.5 py-0.5 rounded font-semibold">
                        Today
                      </span>
                    )}
                  </div>
                  <p className="text-[11px] text-muted-foreground mt-0.5">{s.detail}</p>
                  {s.absorbWith && !done && (
                    <div className="mt-1.5 inline-flex items-start gap-1 rounded-md bg-sunshine-light/70 px-1.5 py-1 text-[10.5px] leading-snug text-sunshine">
                      <Sparkles className="h-3 w-3 mt-[1px] shrink-0" strokeWidth={2.25} />
                      <span className="font-medium">Best with: <span className="text-foreground/75 font-normal">{s.absorbWith}</span></span>
                    </div>
                  )}
                </div>
              </button>
            );
          })}
        </div>
      </CardContent>
    </Card>
  );
}
