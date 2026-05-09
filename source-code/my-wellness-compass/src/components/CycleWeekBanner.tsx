import { Card, CardContent } from "@/components/ui/card";
import { Sparkles, AlertCircle } from "lucide-react";
import { cn } from "@/lib/utils";
import { getWeekRhythm } from "@/lib/cycleWeek";

interface Props {
  cycleDay: number | null;
  compact?: boolean;
}

const TONE_BG: Record<string, string> = {
  sage: "bg-sage-light",
  sky: "bg-sky-light",
  peach: "bg-peach-light",
  lavender: "bg-lavender-light",
};

const TONE_TEXT: Record<string, string> = {
  sage: "text-sage",
  sky: "text-sky",
  peach: "text-peach",
  lavender: "text-lavender",
};

export function CycleWeekBanner({ cycleDay, compact }: Props) {
  const rhythm = getWeekRhythm(cycleDay);
  if (!rhythm) return null;

  const isWeek4 = rhythm.week === 4;
  const isPeriod = rhythm.week === 1;
  const dayLabel = cycleDay
    ? isPeriod
      ? `Period · day ${cycleDay}`
      : `Cycle day ${cycleDay}`
    : null;

  return (
    <Card className={cn(TONE_BG[rhythm.bannerTone])}>
      <CardContent className={cn("p-4", compact && "p-3")}>
        <div className="flex items-start gap-2">
          {isWeek4 ? (
            <AlertCircle className={cn("h-4 w-4 mt-0.5 shrink-0", TONE_TEXT[rhythm.bannerTone])} />
          ) : (
            <Sparkles className={cn("h-4 w-4 mt-0.5 shrink-0", TONE_TEXT[rhythm.bannerTone])} />
          )}
          <div className="flex-1 min-w-0">
            <div className="flex items-center justify-between gap-2 flex-wrap">
              <p className="text-sm font-semibold">{rhythm.label}</p>
              {dayLabel && (
                <span className={cn("text-[10px] font-semibold px-2 py-0.5 rounded-full bg-background/70", TONE_TEXT[rhythm.bannerTone])}>
                  {dayLabel}
                </span>
              )}
            </div>
            <p className="text-xs text-muted-foreground mt-0.5">{rhythm.subtitle}</p>
            {isWeek4 && !compact && (
              <p className="text-[11px] text-foreground/80 mt-2 leading-relaxed">
                Your nervous system is most reactive this week. Note any "I'm done with this job" feelings — don't act on them.
              </p>
            )}
          </div>
        </div>
      </CardContent>
    </Card>
  );
}
