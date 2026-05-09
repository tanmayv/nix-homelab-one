import { Moon } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { useSleepCountdown } from "@/hooks/useSleepCountdown";
import { cn } from "@/lib/utils";

const urgencyColors = {
  green: "text-sage",
  yellow: "text-peach",
  red: "text-destructive",
};

const sleepDotColors = {
  green: "bg-sage",
  yellow: "bg-peach",
  red: "bg-destructive",
};

export function SleepCountdown({ bedtime, waketime }: { bedtime?: string; waketime?: string }) {
  const { countdown, urgency, isLate, sleepHours, sleepUrgency } = useSleepCountdown(bedtime, waketime);

  return (
    <Card className="bg-lavender-light border border-white/10 h-full">
      <CardContent className="flex items-center gap-3 p-4 h-full">
        <Moon className={cn("h-5 w-5 shrink-0", urgencyColors[urgency])} />
        <div className="min-w-0">
          <p className="text-[10px] uppercase tracking-wider text-muted-foreground/70">
            {isLate ? "Past bedtime" : "Until bedtime"}
          </p>
          <p className={cn("text-4xl font-black leading-none tracking-tight number-glow mt-0.5", urgencyColors[urgency])}>
            {countdown}
          </p>
          {sleepHours !== null && sleepUrgency && (
            <p className="text-[11px] text-muted-foreground mt-1 flex items-center gap-1">
              <span className={cn("inline-block h-1.5 w-1.5 rounded-full shrink-0", sleepDotColors[sleepUrgency])} />
              {isLate ? `~${sleepHours}h sleep left` : `~${sleepHours}h tonight`}
            </p>
          )}
        </div>
      </CardContent>
    </Card>
  );
}
