import { Heart, Zap, Smile, CalendarClock, Apple, Activity, Briefcase, Home as HomeIcon, MapPin } from "lucide-react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Progress } from "@/components/ui/progress";
import { CycleForecast } from "@/hooks/useCycleForecast";
import { format } from "date-fns";
import { getWeekRhythm } from "@/lib/cycleWeek";
import { getDailyQuote } from "@/lib/dailyQuote";

interface Props {
  forecast: CycleForecast | null;
  workMode?: "office" | "home" | "out" | null;
  checkInEnergy?: "low" | "okay" | "great" | "overwhelmed" | null;
  hour?: number;
  wasOverwhelmedToday?: boolean;
}

export function CycleForecastCard({ forecast, workMode, checkInEnergy, hour = new Date().getHours(), wasOverwhelmedToday }: Props) {
  if (!forecast) {
    return (
      <Card className="bg-lavender-light">
        <CardContent className="p-4">
          <div className="flex items-center gap-2">
            <Heart className="h-5 w-5 text-lavender" />
            <p className="text-sm text-muted-foreground">Log your period to see predictions</p>
          </div>
        </CardContent>
      </Card>
    );
  }

  const rhythm = getWeekRhythm(forecast.cycleDay);
  const isPeriod = rhythm?.week === 1;
  const cycleDay = forecast.cycleDay;

  // Lighter period days — past the first couple of days
  const isLightPeriodDay = isPeriod && cycleDay > 2 && cycleDay <= 5;

  // Period day label only shown during the actual period days (1–5)
  const dayLabel = isPeriod && cycleDay <= 5
    ? `Period · day ${cycleDay}`
    : `Cycle day ${cycleDay}`;

  // Time-aware rhythm note so it's always relevant to right now
  const rhythmNote = rhythm
    ? (hour < 12 ? rhythm.morning : hour < 17 ? rhythm.midday : rhythm.evening)
    : null;

  const shapeBits: string[] = [];
  if (workMode === "office") shapeBits.push("office day");
  else if (workMode === "home") shapeBits.push("WFH day");
  else if (workMode === "out") shapeBits.push("out & about");
  if (checkInEnergy === "great") shapeBits.push("you're feeling great");
  else if (checkInEnergy === "low") shapeBits.push("running on low energy");
  else if (checkInEnergy === "overwhelmed") shapeBits.push("nervous system is full");
  else if (checkInEnergy === "okay") shapeBits.push("steady energy");
  const shapeLine = shapeBits.length > 0 ? shapeBits.join(" · ") : null;

  const quote = getDailyQuote();

  return (
    <Card className="bg-lavender-light">
      <CardHeader className="pb-2 p-4">
        <div className="flex items-start justify-between gap-2">
          <CardTitle className="flex items-center gap-2 text-base">
            <Heart className="h-5 w-5 text-lavender" />
            Today's Forecast
          </CardTitle>
          <span className="text-[10px] font-semibold px-2 py-0.5 rounded-full bg-background/70 shrink-0 text-lavender">
            {dayLabel}
          </span>
        </div>
        <p className="text-sm font-medium text-lavender">{forecast.phase}</p>
        {rhythm && <p className="text-xs text-muted-foreground">{rhythm.subtitle}</p>}
      </CardHeader>
      <CardContent className="p-4 pt-0 space-y-3">

        {/* Overwhelm note when triggered */}
        {wasOverwhelmedToday && (
          <div className="rounded-lg bg-background/60 px-3 py-2 text-xs text-foreground/70 leading-relaxed">
            💛 Your nervous system signalled enough — softness is the right response.
          </div>
        )}
        {isLightPeriodDay && (
          <div className="rounded-lg bg-background/60 px-3 py-2 text-xs text-foreground/70 leading-relaxed">
            ✨ Getting lighter from here — you're past the hardest part.
          </div>
        )}

        {/* Today's shape — work mode + how you're feeling + time-appropriate rhythm */}
        {(shapeLine || rhythmNote) && (
          <div className="flex items-start gap-2 rounded-lg bg-background/60 p-2.5">
            {workMode === "office" ? (
              <Briefcase className="h-4 w-4 text-lavender mt-0.5 shrink-0" />
            ) : workMode === "out" ? (
              <MapPin className="h-4 w-4 text-lavender mt-0.5 shrink-0" />
            ) : (
              <HomeIcon className="h-4 w-4 text-lavender mt-0.5 shrink-0" />
            )}
            <div className="text-xs leading-relaxed">
              {shapeLine && (
                <><span className="font-semibold">Shape: </span>
                <span className="text-foreground/80 capitalize">{shapeLine}</span></>
              )}
              {rhythmNote && (
                <span className="text-muted-foreground">{shapeLine ? " · " : ""}{rhythmNote}</span>
              )}
            </div>
          </div>
        )}

        <div className="flex items-center gap-2">
          <Zap className="h-4 w-4 text-muted-foreground" />
          <span className="text-sm">Energy: {forecast.energy}</span>
          <Progress value={forecast.energyLevel} className="h-2 flex-1 bg-lavender/20 [&>div]:bg-lavender" />
        </div>
        <div className="flex items-center gap-2">
          <Smile className="h-4 w-4 text-muted-foreground" />
          <span className="text-sm">Mood: {forecast.mood}</span>
        </div>
        <div className="flex items-start gap-2 pt-1">
          <Apple className="h-4 w-4 text-lavender mt-0.5 shrink-0" />
          <div className="text-xs">
            <span className="font-semibold">Eat: </span>
            <span className="text-foreground/80">{forecast.eat}</span>
          </div>
        </div>
        <div className="flex items-start gap-2">
          <Activity className="h-4 w-4 text-lavender mt-0.5 shrink-0" />
          <div className="text-xs">
            <span className="font-semibold">Do: </span>
            <span className="text-foreground/80">{forecast.doActivity}</span>
          </div>
        </div>
        <div className="rounded-lg bg-background/60 p-2.5">
          <p className="text-xs text-foreground/80 italic leading-relaxed">
            💡 "{quote.text}"
          </p>
          <p className="text-[10px] text-muted-foreground mt-1 text-right">
            — {quote.author}
          </p>
        </div>
        <div className="flex items-center gap-2 pt-2 border-t border-lavender/20">
          <CalendarClock className="h-4 w-4 text-lavender" />
          <span className="text-xs">
            Next period: <span className="font-semibold">{format(forecast.nextPeriodDate, "MMM d")}</span>
            <span className="text-muted-foreground"> ({forecast.daysUntilNext > 0 ? `in ${forecast.daysUntilNext} days` : forecast.daysUntilNext === 0 ? "today" : `${Math.abs(forecast.daysUntilNext)} days late`})</span>
          </span>
        </div>
      </CardContent>
    </Card>
  );
}
