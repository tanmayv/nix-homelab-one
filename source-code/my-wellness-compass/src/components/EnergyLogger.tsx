import { useEffect, useState } from "react";
import { format } from "date-fns";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Battery, Sunrise, Moon } from "lucide-react";
import { cn } from "@/lib/utils";
import * as api from "@/lib/apiClient";
import { cycleDayToWeek } from "@/lib/cycleWeek";

interface Props {
  cycleDay: number | null;
  variant: "morning" | "evening";
}

const LEVELS = [1, 2, 3, 4, 5];

export function EnergyLogger({ cycleDay, variant }: Props) {
  const today = format(new Date(), "yyyy-MM-dd");
  const [value, setValue] = useState<number | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    api.getEnergyLog(today).then((data) => {
      if (data) setValue(variant === "morning" ? data.morning_energy : data.evening_energy);
    }).catch(() => {}).finally(() => setLoading(false));
  }, [today, variant]);

  const save = async (level: number) => {
    setValue(level);
    const energyField = variant === "morning" ? { morning_energy: level } : { evening_energy: level };
    await api.upsertEnergyLog({
      log_date: today,
      cycle_day: cycleDay ?? null,
      cycle_week: cycleDay ? cycleDayToWeek(cycleDay) : null,
      ...energyField,
    }).catch(() => {});
  };

  if (loading) return null;

  const Icon = variant === "morning" ? Sunrise : Moon;
  const tone = variant === "morning" ? "text-peach" : "text-lavender";

  return (
    <Card className="bg-background/60">
      <CardContent className="p-3">
        <div className="flex items-center justify-between mb-2">
          <div className="flex items-center gap-2">
            <Icon className={cn("h-4 w-4", tone)} />
            <span className="text-xs font-semibold">
              {variant === "morning" ? "Morning energy" : "Evening energy"}
            </span>
          </div>
          <Battery className="h-3.5 w-3.5 text-muted-foreground" />
        </div>
        <div className="flex gap-1.5">
          {LEVELS.map((l) => (
            <Button
              key={l}
              size="sm"
              variant={value === l ? "default" : "outline"}
              onClick={() => save(l)}
              className="flex-1 h-9 text-xs"
            >
              {l}
            </Button>
          ))}
        </div>
        <p className="text-[10px] text-muted-foreground mt-1.5 text-center">
          1 depleted · 5 fully charged
        </p>
      </CardContent>
    </Card>
  );
}
