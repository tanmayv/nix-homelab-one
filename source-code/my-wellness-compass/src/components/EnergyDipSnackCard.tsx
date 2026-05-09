import { Coffee } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import type { EnergyLevel } from "@/lib/energyLevel";

interface Props {
  energy: EnergyLevel;
  /** Current hour (0–23). */
  hour?: number;
}

/**
 * Surfaces a small grounding snack idea when the user reported low energy
 * AND it's the typical afternoon dip window (2pm–6pm). Hidden otherwise.
 */
export function EnergyDipSnackCard({ energy, hour = new Date().getHours() }: Props) {
  if (energy !== "low") return null;
  if (hour < 14 || hour >= 18) return null;

  // Rotate suggestion deterministically by day so it doesn't feel repetitive.
  const ideas = [
    {
      title: "Banana + 1 tbsp nut butter",
      why: "Slow carbs + healthy fat — steady lift, no sugar crash",
    },
    {
      title: "2 dates + a handful of almonds",
      why: "Iron, magnesium & natural sugar — gentle energy nudge",
    },
    {
      title: "Greek yogurt + honey + walnuts",
      why: "Protein + omega-3s — calms the afternoon slump",
    },
    {
      title: "Coconut water + a square of dark chocolate",
      why: "Electrolytes + magnesium — quick reset for low days",
    },
    {
      title: "Boiled egg + apple slices",
      why: "Protein + fiber — keeps blood sugar even till dinner",
    },
  ];
  const idx = new Date().getDay() % ideas.length;
  const pick = ideas[idx];

  return (
    <Card className="bg-peach-light">
      <CardContent className="p-4">
        <div className="flex items-start gap-3">
          <div className="rounded-full bg-background/70 p-2 shrink-0">
            <Coffee className="h-5 w-5 text-peach" />
          </div>
          <div className="flex-1 min-w-0">
            <p className="text-xs font-medium text-muted-foreground uppercase tracking-wide">
              Energy dip? Try this
            </p>
            <p className="text-sm font-semibold mt-0.5">{pick.title}</p>
            <p className="text-[11px] text-muted-foreground mt-1 leading-snug">{pick.why}</p>
          </div>
        </div>
      </CardContent>
    </Card>
  );
}
