import { Wind, StretchHorizontal, Eye, AlertCircle, Check } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Progress } from "@/components/ui/progress";
import { useEffect, useMemo, useState } from "react";
import { format } from "date-fns";
import { cn } from "@/lib/utils";

type PauseId = "breath" | "stretch" | "eyes";

interface PauseItem {
  id: PauseId;
  label: string;
  icon: typeof Wind;
  /** Hour-of-day this pause is most useful (used to schedule the steady pace). */
  scheduledHour: number;
}

// Three pauses spread across the working day so they don't all bunch up.
const PAUSES: PauseItem[] = [
  { id: "breath", label: "5 deep breaths", icon: Wind, scheduledHour: 10 },
  { id: "stretch", label: "Stretch for 2 min", icon: StretchHorizontal, scheduledHour: 14 },
  { id: "eyes", label: "Eye break — look 20ft away", icon: Eye, scheduledHour: 17 },
];

const START_HOUR = 9;
const END_HOUR = 19;

function storageKey(d: Date = new Date()) {
  return `pause-reset-${format(d, "yyyy-MM-dd")}`;
}

function loadDone(): Record<string, boolean> {
  try {
    const raw = localStorage.getItem(storageKey());
    if (raw) return JSON.parse(raw);
  } catch {}
  return {};
}

/** Linear pace 09:00→19:00 mapped to total pauses. */
function expectedByNow(total: number, now: Date): number {
  const minutes = now.getHours() * 60 + now.getMinutes();
  const start = START_HOUR * 60;
  const end = END_HOUR * 60;
  if (minutes <= start) return 0;
  if (minutes >= end) return total;
  return ((minutes - start) / (end - start)) * total;
}

export function MindfulnessCard() {
  const [done, setDone] = useState<Record<string, boolean>>(() => loadDone());
  const [now, setNow] = useState(() => new Date());

  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), 60_000);
    return () => window.clearInterval(id);
  }, []);

  const toggle = (id: PauseId) => {
    const next = { ...done, [id]: !done[id] };
    setDone(next);
    try { localStorage.setItem(storageKey(), JSON.stringify(next)); } catch {}
  };

  const total = PAUSES.length;
  const completed = PAUSES.filter((p) => done[p.id]).length;
  const pct = (completed / total) * 100;
  const expected = expectedByNow(total, now);
  const expectedPct = Math.min((expected / total) * 100, 100);
  const depleted = completed + 0.5 < expected && completed < total;
  const behind = Math.max(0, Math.ceil(expected - completed));

  // Hide pauses already done; if all done, show a calm "all clear" state.
  const remaining = useMemo(() => PAUSES.filter((p) => !done[p.id]), [done]);

  return (
    <Card className={cn(depleted ? "bg-peach/15 border-peach/20" : "bg-sage-light border-white/10", "h-full transition-colors")}>
      <CardContent className="flex flex-col gap-2 p-4 h-full">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Wind className={cn("h-5 w-5", depleted ? "text-peach-foreground" : "text-sage")} />
            <p className={cn("text-sm font-semibold", depleted ? "text-peach-foreground" : "text-sage")}>Pause & Reset</p>
          </div>
          <span className="text-[11px] text-muted-foreground tabular-nums">{completed}/{total}</span>
        </div>

        {/* Paced progress bar with expected-pace marker */}
        <div className="relative">
          <Progress
            value={pct}
            className={cn(
              "h-2",
              depleted ? "bg-peach/25 [&>div]:bg-peach" : "bg-sage/20 [&>div]:bg-sage",
            )}
          />
          {expectedPct > 0 && expectedPct < 100 && (
            <div
              className="absolute top-1/2 -translate-y-1/2 h-3 w-px bg-foreground/40"
              style={{ left: `${expectedPct}%` }}
              aria-hidden
            />
          )}
        </div>

        {depleted && (
          <p className="text-[10px] text-peach-foreground/90 leading-tight flex items-center gap-1">
            <AlertCircle className="h-3 w-3" />
            {behind === 1 ? "1 pause behind — take a breath" : `${behind} pauses behind — take one now`}
          </p>
        )}

        <div className="flex flex-col gap-1.5 mt-0.5">
          {remaining.length === 0 ? (
            <p className="text-xs text-sage flex items-center gap-1.5">
              <Check className="h-3.5 w-3.5 shrink-0" /> All done for today — nice work
            </p>
          ) : (
            remaining.map((p) => {
              const Icon = p.icon;
              return (
                <button
                  key={p.id}
                  onClick={() => toggle(p.id)}
                  className="text-xs text-foreground/80 flex items-center gap-1.5 text-left rounded hover:bg-background/40 transition-colors px-1 py-0.5 -mx-1"
                >
                  <Icon className={cn("h-3.5 w-3.5 shrink-0", depleted ? "text-peach-foreground" : "text-sage")} />
                  <span className="flex-1">{p.label}</span>
                  <span className="text-[10px] text-muted-foreground">tap when done</span>
                </button>
              );
            })
          )}
        </div>
      </CardContent>
    </Card>
  );
}
