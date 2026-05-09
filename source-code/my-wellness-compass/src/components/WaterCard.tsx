import { Droplets, Plus, Minus, AlertCircle, Sparkles } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Progress } from "@/components/ui/progress";
import { Button } from "@/components/ui/button";
import { useEffect, useState } from "react";
import { motion, AnimatePresence } from "framer-motion";

interface WaterCardProps {
  glasses: number;
  goal: number;
  onAdd: () => void;
  onRemove?: () => void;
  /** When true, bumps the goal by +1 and shows a tiny "low energy" note. */
  energyBoost?: boolean;
}

/**
 * Pace water intake across the waking day so the user hits the daily goal
 * in a steady curve rather than back-loading sips at night.
 * Window: 07:00 → 21:00 (14h). Before 07:00 expected = 0; after 21:00 = goal.
 */
function expectedGlassesByNow(goal: number, now: Date): number {
  const START_HOUR = 7;
  const END_HOUR = 21;
  const minutes = now.getHours() * 60 + now.getMinutes();
  const startMin = START_HOUR * 60;
  const endMin = END_HOUR * 60;
  if (minutes <= startMin) return 0;
  if (minutes >= endMin) return goal;
  const ratio = (minutes - startMin) / (endMin - startMin);
  return ratio * goal;
}

export function WaterCard({ glasses, goal, onAdd, onRemove, energyBoost }: WaterCardProps) {
  const adjustedGoal = energyBoost ? goal + 1 : goal;
  const pct = Math.min((glasses / adjustedGoal) * 100, 100);
  const goalReached = glasses >= adjustedGoal;

  // Re-render every minute so the expected pace and depleted state stay live.
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), 60_000);
    return () => window.clearInterval(id);
  }, []);

  const expected = expectedGlassesByNow(adjustedGoal, now);
  const expectedPct = Math.min((expected / adjustedGoal) * 100, 100);
  const behindGlasses = Math.max(0, Math.ceil(expected - glasses));
  const deficit = expected - glasses;
  const hour = now.getHours();

  // Urgent (red) — reserved for true risk of missing the daily goal:
  //   ≥3 glasses behind, after 4pm, and fewer than half the goal so far.
  const urgent =
    glasses < adjustedGoal &&
    deficit >= 3 &&
    hour >= 16 &&
    glasses < adjustedGoal / 2;

  // Nudge (calm amber dot) — gentle "you're a bit behind" between 1.5–2.5 glasses
  // off pace, only after 11am. No red, palette stays sky.
  const nudge =
    !urgent &&
    glasses < adjustedGoal &&
    deficit >= 1.5 &&
    deficit < 3 &&
    hour >= 11;

  return (
    <Card className={`${urgent ? "bg-destructive/15 border-destructive/20" : "bg-sky-light border-white/10"} h-full transition-colors`}>
      <CardContent className="p-4 h-full flex flex-col">
        <div className="flex items-center justify-between mb-1">
          <div className="flex items-center gap-1.5">
            <Droplets className={`h-4 w-4 ${urgent ? "text-destructive" : "text-sky"}`} />
            <span className="text-xs font-medium uppercase tracking-wider text-muted-foreground">Water</span>
          </div>
          <div className="flex items-center gap-0.5">
            {glasses > 0 && onRemove && (
              <Button size="sm" variant="ghost" onClick={onRemove} className="h-7 w-7 p-0 hover:bg-white/10">
                <Minus className="h-3.5 w-3.5" />
              </Button>
            )}
            <Button size="sm" variant="ghost" onClick={onAdd} className="h-7 w-7 p-0 hover:bg-white/10">
              <Plus className="h-3.5 w-3.5" />
            </Button>
          </div>
        </div>
        <div className="flex items-end gap-1.5 mb-1">
          <span className={`text-5xl font-black tabular-nums leading-none tracking-tight number-glow ${urgent ? "text-destructive" : "text-sky"}`}>
            {glasses}
          </span>
          <span className="text-sm text-muted-foreground mb-0.5">/ {adjustedGoal}</span>
        </div>
        {/* Progress bar with a marker showing where the steady-pace target sits right now. */}
        <div className="relative mt-2">
          <Progress
            value={pct}
            className={`h-2 ${urgent ? "bg-destructive/20 [&>div]:bg-destructive" : "bg-sky/20 [&>div]:bg-sky"}`}
          />
          {expectedPct > 0 && expectedPct < 100 && (
            <div
              className="absolute top-1/2 -translate-y-1/2 h-3 w-px bg-foreground/40"
              style={{ left: `${expectedPct}%` }}
              aria-hidden
            />
          )}
        </div>
        <AnimatePresence mode="wait">
          {goalReached ? (
            <motion.p
              key="goal-reached"
              initial={{ opacity: 0, scale: 0.9 }}
              animate={{ opacity: 1, scale: 1 }}
              transition={{ type: "spring", stiffness: 400, damping: 20 }}
              className="text-[10px] text-sky font-medium mt-1.5 flex items-center gap-1"
            >
              <Sparkles className="h-3 w-3" />
              Goal reached — great hydration today!
            </motion.p>
          ) : urgent ? (
            <p className="text-[10px] text-destructive mt-1.5 leading-tight flex items-center gap-1">
              <AlertCircle className="h-3 w-3" />
              {behindGlasses === 1 ? "1 glass behind pace — sip now" : `${behindGlasses} glasses behind pace — sip now`}
            </p>
          ) : nudge ? (
            <p className="text-[10px] text-muted-foreground mt-1.5 leading-tight flex items-center gap-1.5">
              <span className="inline-block h-1.5 w-1.5 rounded-full bg-peach" aria-hidden />
              Sip a glass — you're a bit behind
            </p>
          ) : (
            glasses < adjustedGoal && expected > 0 ? (
              <p className="text-[10px] text-muted-foreground mt-1.5 leading-tight">
                On pace · aim for {Math.ceil(expected)} by now
              </p>
            ) : null
          )}
        </AnimatePresence>
        {energyBoost && (
          <p className="text-[10px] text-muted-foreground mt-1.5 leading-tight">
            +1 today — low energy is often mild dehydration
          </p>
        )}
      </CardContent>
    </Card>
  );
}
