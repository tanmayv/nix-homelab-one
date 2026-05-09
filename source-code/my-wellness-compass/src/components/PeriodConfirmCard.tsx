import { useState } from "react";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Heart, X } from "lucide-react";
import { format, addDays, differenceInDays } from "date-fns";
import { Calendar } from "@/components/ui/calendar";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import * as api from "@/lib/apiClient";
import { useToast } from "@/hooks/use-toast";

interface Props {
  predictedDate: Date;
  previousStartIso: string;
  previousEntryId: string;
  daysOverdue: number;
  onResolved: () => void;
  onSnooze: () => void;
}

export function PeriodConfirmCard({
  predictedDate,
  previousStartIso,
  previousEntryId,
  daysOverdue,
  onResolved,
  onSnooze,
}: Props) {
  const { toast } = useToast();
  const [pickerOpen, setPickerOpen] = useState(false);
  const [saving, setSaving] = useState(false);

  const logStart = async (startDate: Date) => {
    setSaving(true);
    const startIso = format(startDate, "yyyy-MM-dd");
    const prevStart = new Date(previousStartIso);
    const cycleLen = differenceInDays(startDate, prevStart);

    await api.updateCycleEntry(previousEntryId, {
      end_date: format(addDays(startDate, -1), "yyyy-MM-dd"),
      cycle_length: cycleLen > 0 ? cycleLen : null,
    }).catch(() => {});

    await api.addCycleEntry({ start_date: startIso }).catch(() => {});

    toast({ title: "Period start logged ✨", description: format(startDate, "MMM d") });
    setSaving(false);
    onResolved();
  };

  const headline =
    daysOverdue === 0
      ? "Your period is expected today"
      : daysOverdue > 0
        ? `Your period was expected ${daysOverdue} day${daysOverdue === 1 ? "" : "s"} ago`
        : `Your period is expected in ${Math.abs(daysOverdue)} day${Math.abs(daysOverdue) === 1 ? "" : "s"}`;

  return (
    <Card className="bg-peach-light">
      <CardContent className="p-4">
        <div className="flex items-start justify-between mb-2">
          <div className="flex items-center gap-2">
            <Heart className="h-4 w-4 text-peach" />
            <span className="text-xs font-medium text-muted-foreground">Period check-in</span>
          </div>
          <button
            type="button"
            onClick={onSnooze}
            className="text-muted-foreground hover:text-foreground"
            aria-label="Remind me tomorrow"
          >
            <X className="h-4 w-4" />
          </button>
        </div>
        <p className="text-sm font-semibold mb-1">{headline}</p>
        <p className="text-xs text-muted-foreground mb-3">
          Cycles shift — confirm so today's recommendations stay accurate.
        </p>
        <div className="flex flex-col gap-2">
          <Button
            size="sm"
            disabled={saving}
            onClick={() => logStart(new Date())}
            className="w-full text-sm h-9"
          >
            Started today
          </Button>
          <div className="grid grid-cols-2 gap-2">
            <Popover open={pickerOpen} onOpenChange={setPickerOpen}>
              <PopoverTrigger asChild>
                <Button
                  size="sm"
                  variant="outline"
                  disabled={saving}
                  className="w-full text-sm h-9"
                >
                  Different day
                </Button>
              </PopoverTrigger>
              <PopoverContent className="w-auto p-0" align="center">
                <Calendar
                  mode="single"
                  selected={predictedDate}
                  onSelect={(d) => {
                    if (d) {
                      setPickerOpen(false);
                      logStart(d);
                    }
                  }}
                  disabled={(d) => d > new Date() || d < new Date(previousStartIso)}
                />
              </PopoverContent>
            </Popover>
            <Button
              size="sm"
              variant="outline"
              disabled={saving}
              onClick={onSnooze}
              className="w-full text-sm h-9"
            >
              Not yet
            </Button>
          </div>
        </div>
      </CardContent>
    </Card>
  );
}
