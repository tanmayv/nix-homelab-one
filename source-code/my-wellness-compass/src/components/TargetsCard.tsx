import { useEffect, useState } from "react";
import { CheckCircle2, Circle } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { cn } from "@/lib/utils";
import {
  AREA_META,
  getTargets,
  loadTargetState,
  saveTargetState,
  hydrateTargetStateFromSupabase,
  periodKey,
  type TargetCadence,
} from "@/lib/targets";

interface Props {
  cadence: TargetCadence;
}

const CADENCE_COPY: Record<TargetCadence, { title: string; subtitle: string }> = {
  weekly:    { title: "Weekly targets",    subtitle: "Non-negotiables for this week." },
  monthly:   { title: "Monthly targets",   subtitle: "Maintain yourself, not just your output." },
  quarterly: { title: "Quarterly targets", subtitle: "Bigger resets — make them conscious." },
};

export function TargetsCard({ cadence }: Props) {
  const targets = getTargets(cadence);
  const [done, setDone] = useState<Record<string, boolean>>({});

  useEffect(() => {
    setDone(loadTargetState(cadence));
    hydrateTargetStateFromSupabase(cadence).then((remote) => {
      if (remote) setDone(remote);
    });
  }, [cadence]);

  const toggle = (id: string) => {
    const next = { ...done, [id]: !done[id] };
    setDone(next);
    saveTargetState(cadence, next);
  };

  const completed = targets.filter((t) => done[t.id]).length;
  const copy = CADENCE_COPY[cadence];

  return (
    <Card className="bg-card">
      <CardContent className="p-4 space-y-3">
        <div className="flex items-start justify-between gap-2">
          <div>
            <p className="text-sm font-semibold">{copy.title}</p>
            <p className="text-[11px] text-muted-foreground">{copy.subtitle}</p>
          </div>
          <span className="text-[11px] text-muted-foreground shrink-0">
            {completed}/{targets.length}
          </span>
        </div>

        <div className="flex flex-col gap-2">
          {targets.map((t) => {
            const meta = AREA_META[t.area];
            const isDone = !!done[t.id];
            return (
              <button
                key={t.id}
                type="button"
                onClick={() => toggle(t.id)}
                className="flex items-start gap-2 text-left rounded-xl bg-background/70 p-3 hover:bg-background transition"
              >
                {isDone ? (
                  <CheckCircle2 className="h-5 w-5 text-sage shrink-0 mt-0.5" />
                ) : (
                  <Circle className="h-5 w-5 text-muted-foreground shrink-0 mt-0.5" />
                )}
                <div className="flex-1 min-w-0">
                  <div className="flex items-center gap-1.5 flex-wrap">
                    <span className="text-[10px] px-1.5 py-0.5 rounded-full bg-muted text-foreground">
                      {meta.emoji} {meta.label}
                    </span>
                    <p className={cn("text-sm font-medium leading-tight", isDone && "text-muted-foreground line-through")}>
                      {t.label}
                    </p>
                  </div>
                  <p className="text-[11px] text-muted-foreground mt-1 leading-relaxed">{t.detail}</p>
                </div>
              </button>
            );
          })}
        </div>

        <p className="text-[10px] text-muted-foreground/70 pt-1">
          Resets each {cadence === "weekly" ? "Monday" : cadence === "monthly" ? "month" : "quarter"} · {periodKey(cadence)}
        </p>
      </CardContent>
    </Card>
  );
}
