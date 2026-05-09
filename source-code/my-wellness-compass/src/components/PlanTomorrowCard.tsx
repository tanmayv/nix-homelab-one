import { CalendarPlus, ArrowRight, CheckCircle2 } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Link } from "react-router-dom";
import { format, addDays } from "date-fns";
import type { DayPlanSummary } from "@/lib/todoPlan";

interface Props {
  tomorrow: DayPlanSummary;
  /** 0–23. Used to decide between "plan" prompt and "review" confirmation. */
  hour: number;
}

/**
 * Evening nudge to draft tomorrow's todos *tonight*. Tomorrow's plan then
 * feeds the morning forecast so it isn't only cycle-driven.
 *
 * Visibility:
 *  - Shown after 6pm.
 *  - If tomorrow has zero user-planned tasks → "Plan tomorrow" CTA.
 *  - If tomorrow already has tasks → quiet confirmation chip with a "review" link.
 *  - Hidden entirely before 6pm (the morning forecast handles it then).
 */
export function PlanTomorrowCard({ tomorrow, hour }: Props) {
  if (hour < 18) return null;

  const tomorrowDate = addDays(new Date(), 1);
  const tomorrowLabel = format(tomorrowDate, "EEE, MMM d");
  const linkTo = `/todo?date=${format(tomorrowDate, "yyyy-MM-dd")}`;

  if (tomorrow.hasUserPlan) {
    return (
      <Card className="bg-sage-light">
        <CardContent className="p-3">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="h-4 w-4 text-sage shrink-0" />
            <div className="flex-1 min-w-0">
              <p className="text-xs font-medium leading-tight">
                Tomorrow's plan is set · {tomorrow.plannedCount}{" "}
                {tomorrow.plannedCount === 1 ? "task" : "tasks"}
              </p>
              {tomorrow.previewLabels.length > 0 && (
                <p className="text-[11px] text-muted-foreground truncate mt-0.5">
                  {tomorrow.previewLabels.join(" · ")}
                </p>
              )}
            </div>
            <Button
              asChild
              size="sm"
              variant="ghost"
              className="h-7 px-2 text-xs text-sage hover:bg-sage/10"
            >
              <Link to={linkTo}>Review</Link>
            </Button>
          </div>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card className="bg-lavender-light">
      <CardContent className="p-4">
        <div className="flex items-start gap-3">
          <div className="h-9 w-9 rounded-full bg-background/70 flex items-center justify-center shrink-0">
            <CalendarPlus className="h-4 w-4 text-lavender" />
          </div>
          <div className="flex-1 min-w-0">
            <p className="text-sm font-semibold">Plan tomorrow tonight</p>
            <p className="text-xs text-muted-foreground mt-0.5 leading-relaxed">
              Drafting {tomorrowLabel} now means tomorrow's forecast can shape
              itself around what you actually need to do — not just your cycle.
            </p>
            <Button
              asChild
              size="sm"
              className="mt-3 h-8 px-3 text-xs bg-lavender hover:bg-lavender/90 text-lavender-foreground"
            >
              <Link to={linkTo} className="flex items-center gap-1">
                Plan tomorrow <ArrowRight className="h-3.5 w-3.5" />
              </Link>
            </Button>
          </div>
        </div>
      </CardContent>
    </Card>
  );
}