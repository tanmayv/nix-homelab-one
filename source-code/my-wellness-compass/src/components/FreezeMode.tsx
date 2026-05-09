// Stripped-down dashboard view shown when user is in "freeze mode".
// Three options: tiny next step + breathe ritual + Coach handoff.
// Tone gets extra-gentle in luteal/menstrual cycle weeks (1 & 4).

import { useState } from "react";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Wind, Droplets, Check } from "lucide-react";
import { BreathingRitual } from "./BreathingRitual";

interface Props {
  cycleWeek?: number | null;
  triggeredAt: number | null;
  expiresAt: number | null;
  onClear: () => void;
  onWaterAdded?: () => void;
}

export function FreezeMode({ cycleWeek, expiresAt, onClear, onWaterAdded }: Props) {
  const [ritualOpen, setRitualOpen] = useState(false);
  const [waterDone, setWaterDone] = useState(false);
  const tender = cycleWeek === 1 || cycleWeek === 4;

  const minutesLeft = expiresAt
    ? Math.max(0, Math.round((expiresAt - Date.now()) / 60000))
    : null;

  const headline = tender
    ? "You're allowed to do nothing right now."
    : "Let's take the load off.";
  const sub = tender
    ? "Your body's asking for softness. We'll keep today simple."
    : "Too much going on. Let's strip it down to one breath at a time.";

  return (
    <>
      <Card className="bg-lavender-light border-lavender/30">
        <CardContent className="p-5 space-y-4 text-center">
          <div className="text-4xl">🫧</div>
          <div className="space-y-1">
            <h2 className="text-lg font-semibold">{headline}</h2>
            <p className="text-sm text-muted-foreground">{sub}</p>
          </div>

          <div className="space-y-2 pt-2">
            <button
              type="button"
              onClick={() => {
                if (waterDone) return;
                onWaterAdded?.();
                setWaterDone(true);
              }}
              className="w-full flex items-center gap-3 p-3 rounded-xl bg-background/70 border hover:bg-background transition-colors text-left"
            >
              <div className="h-9 w-9 rounded-full bg-sky/20 flex items-center justify-center shrink-0">
                {waterDone ? <Check className="h-4 w-4 text-sky" /> : <Droplets className="h-4 w-4 text-sky" />}
              </div>
              <div className="flex-1">
                <p className="text-sm font-medium">{waterDone ? "Sip logged 🌊" : "Sip some water"}</p>
                <p className="text-xs text-muted-foreground">One small thing, that's all</p>
              </div>
            </button>

            <button
              type="button"
              onClick={() => setRitualOpen(true)}
              className="w-full flex items-center gap-3 p-3 rounded-xl bg-background/70 border hover:bg-background transition-colors text-left"
            >
              <div className="h-9 w-9 rounded-full bg-sage/20 flex items-center justify-center shrink-0">
                <Wind className="h-4 w-4 text-sage" />
              </div>
              <div className="flex-1">
                <p className="text-sm font-medium">2-minute reset breath</p>
                <p className="text-xs text-muted-foreground">Box breathing · guided</p>
              </div>
            </button>

          </div>

          <div className="pt-2 space-y-2 border-t border-lavender/20">
            <p className="text-[11px] text-muted-foreground">
              Freeze mode on{minutesLeft !== null ? ` · ${minutesLeft} min left` : ""}. Your full dashboard is paused.
            </p>
            <Button variant="ghost" size="sm" onClick={onClear} className="text-xs">
              I'm okay now — bring it back
            </Button>
          </div>
        </CardContent>
      </Card>

      <BreathingRitual open={ritualOpen} onClose={() => setRitualOpen(false)} />
    </>
  );
}
