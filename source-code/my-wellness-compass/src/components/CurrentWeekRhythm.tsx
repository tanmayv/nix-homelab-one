import { useState } from "react";
import { ChevronDown, ChevronRight, Sun, Coffee, Moon } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { cn } from "@/lib/utils";
import { getWeekRhythm, WEEK_RHYTHMS, CycleWeek } from "@/lib/cycleWeek";
import { useCustomizations } from "@/hooks/useCustomizations";

interface Props {
  cycleDay?: number | null;
  defaultCollapsed?: boolean;
}

const TONE_BG: Record<string, string> = {
  peach: "bg-peach/15",
  sage: "bg-sage/15",
  sky: "bg-sky/15",
  lavender: "bg-lavender/15",
};

// Work-rhythm focused labels — less period-centric for non-period weeks
const WORK_LABELS: Record<CycleWeek, string> = {
  1: "Rest Week · Period",
  2: "Peak Week · Focus & Visibility",
  3: "Execution Week · Finish Strong",
  4: "Wind-Down Week · Plan & Reflect",
};

export function CurrentWeekRhythm({ cycleDay, defaultCollapsed = false }: Props) {
  const baseRhythm = getWeekRhythm(cycleDay);
  const overrides = useCustomizations("rhythm");
  const [collapsed, setCollapsed] = useState(defaultCollapsed);
  const [showAll, setShowAll] = useState(false);
  if (!baseRhythm) return null;

  const wk = baseRhythm.week;
  const morning = overrides[`w${wk}-morning`]?.label ?? baseRhythm.morning;
  const midday = overrides[`w${wk}-midday`]?.label ?? baseRhythm.midday;
  const evening = overrides[`w${wk}-evening`]?.label ?? baseRhythm.evening;
  const workNote = overrides[`w${wk}-work`]?.label ?? baseRhythm.workNote;
  const hideWork = !!overrides[`w${wk}-work`]?.hidden;
  const hideMorning = !!overrides[`w${wk}-morning`]?.hidden;
  const hideMidday = !!overrides[`w${wk}-midday`]?.hidden;
  const hideEvening = !!overrides[`w${wk}-evening`]?.hidden;

  if (collapsed) {
    return (
      <button
        type="button"
        onClick={() => setCollapsed(false)}
        className="flex items-center gap-1.5 text-xs text-muted-foreground hover:text-foreground transition px-1 py-0.5"
      >
        <ChevronRight className="h-3.5 w-3.5" />
        <span>{WORK_LABELS[wk]} — tap to see</span>
      </button>
    );
  }

  return (
    <div className="space-y-2">
      <Card className={cn("", TONE_BG[baseRhythm.bannerTone])}>
        <CardContent className="p-4 space-y-3">
          <div className="flex items-start justify-between gap-2">
            <div>
              <p className="text-sm font-semibold">{WORK_LABELS[wk]}</p>
              <p className="text-[11px] text-muted-foreground">{baseRhythm.subtitle}</p>
            </div>
            {defaultCollapsed && (
              <button
                type="button"
                onClick={() => setCollapsed(true)}
                className="text-muted-foreground hover:text-foreground shrink-0 mt-0.5"
                aria-label="Collapse"
              >
                <ChevronDown className="h-4 w-4 rotate-180" />
              </button>
            )}
          </div>

          <div className="flex flex-wrap gap-1.5">
            {baseRhythm.focus.map((f) => (
              <span key={f} className="text-[11px] px-2 py-1 rounded-full bg-background/70 text-foreground">{f}</span>
            ))}
          </div>

          <div className="space-y-2">
            {!hideMorning && <Row icon={<Sun className="h-4 w-4 text-peach" />} label="Morning" text={morning} />}
            {!hideMidday && <Row icon={<Coffee className="h-4 w-4 text-sage" />} label="Midday" text={midday} />}
            {!hideEvening && <Row icon={<Moon className="h-4 w-4 text-lavender" />} label="Evening" text={evening} />}
          </div>

          {!hideWork && (
            <div className="text-[11px] text-foreground/80 leading-relaxed pt-2 border-t border-border/40">
              <span className="font-semibold">Work · </span>{workNote}
            </div>
          )}
        </CardContent>
      </Card>

      <button
        type="button"
        onClick={() => setShowAll((v) => !v)}
        className="flex items-center gap-1 text-[11px] text-muted-foreground hover:text-foreground transition px-1"
      >
        <ChevronDown className={cn("h-3 w-3 transition-transform", showAll && "rotate-180")} />
        {showAll ? "Hide other weeks" : "See full cycle reference"}
      </button>

      {showAll && <AllWeeksReference currentWeek={baseRhythm.week} />}
    </div>
  );
}

function AllWeeksReference({ currentWeek }: { currentWeek: number }) {
  const weeks = [1, 2, 3, 4] as const;
  return (
    <div className="space-y-2">
      {weeks.filter((w) => w !== currentWeek).map((wk) => {
        const w = WEEK_RHYTHMS[wk];
        return (
          <Card key={wk} className="bg-card">
            <CardContent className="p-3 space-y-1.5">
              <p className="text-xs font-semibold">{WORK_LABELS[wk]}</p>
              <p className="text-[11px] text-muted-foreground">{w.subtitle}</p>
              <div className="flex flex-wrap gap-1 pt-1">
                {w.focus.map((f) => (
                  <span key={f} className="text-[10px] px-1.5 py-0.5 rounded-full bg-muted text-foreground">{f}</span>
                ))}
              </div>
            </CardContent>
          </Card>
        );
      })}
    </div>
  );
}

function Row({ icon, label, text }: { icon: React.ReactNode; label: string; text: string }) {
  return (
    <div className="flex items-start gap-2">
      <div className="mt-0.5">{icon}</div>
      <div className="flex-1 min-w-0">
        <p className="text-[11px] font-semibold text-muted-foreground">{label}</p>
        <p className="text-xs leading-relaxed">{text}</p>
      </div>
    </div>
  );
}
