import { Scissors, X, Check } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { differenceInDays } from "date-fns";

interface SalonNudgeCardProps {
  lastVisit: string | null;
  intervalDays: number;
  onDismiss: () => void;
  onBooked: () => void;
}

export function SalonNudgeCard({ lastVisit, intervalDays, onDismiss, onBooked }: SalonNudgeCardProps) {
  const daysSince = lastVisit ? differenceInDays(new Date(), new Date(lastVisit)) : intervalDays;
  const daysUntil = intervalDays - daysSince;

  if (daysUntil > 3) return null;

  const overdue = daysUntil <= 0;

  return (
    <Card className={overdue ? "bg-peach-light border-peach/30" : "bg-lavender-light"}>
      <CardContent className="p-4">
        <div className="flex items-start justify-between">
          <div className="flex items-center gap-2">
            <Scissors className="h-5 w-5 text-lavender" />
            <div>
              <p className="font-semibold text-sm">
                {overdue ? "Time to book a salon visit!" : `Salon visit in ${daysUntil} days`}
              </p>
              <p className="text-xs text-muted-foreground">
                {lastVisit ? `Last visit: ${daysSince} days ago` : "No visits logged yet"}
              </p>
            </div>
          </div>
          <div className="flex gap-1">
            <Button size="sm" variant="ghost" onClick={onBooked} className="h-7 w-7 p-0">
              <Check className="h-4 w-4" />
            </Button>
            <Button size="sm" variant="ghost" onClick={onDismiss} className="h-7 w-7 p-0">
              <X className="h-4 w-4" />
            </Button>
          </div>
        </div>
      </CardContent>
    </Card>
  );
}
