import { useEffect, useState } from "react";
import * as api from "@/lib/apiClient";
import { Calendar } from "@/components/ui/calendar";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { useToast } from "@/hooks/use-toast";
import { format, differenceInDays, addDays } from "date-fns";
import { Heart } from "lucide-react";

export function CycleSettings() {
  const { toast } = useToast();
  const [cycles, setCycles] = useState<any[]>([]);
  const [selectedDate, setSelectedDate] = useState<Date | undefined>(new Date());
  const [periodDuration, setPeriodDuration] = useState(5);
  const [cycleLength, setCycleLength] = useState(28);

  useEffect(() => {
    load();
  }, []);

  const load = async () => {
    const data = await api.getCycleEntries(100).catch(() => [] as any[]);
    setCycles(data);
    if (data.length > 0 && data[0].cycle_length) {
      setCycleLength(data[0].cycle_length);
    }
  };

  const logPeriodStart = async () => {
    if (!selectedDate) return;
    const dateStr = format(selectedDate, "yyyy-MM-dd");
    const endDateStr = format(addDays(selectedDate, periodDuration - 1), "yyyy-MM-dd");

    if (cycles.length > 0) {
      const prevStart = new Date(cycles[0].start_date);
      const calculatedLen = differenceInDays(selectedDate, prevStart);
      const finalLen = calculatedLen > 0 && calculatedLen < 60 ? calculatedLen : cycleLength;
      await api.updateCycleEntry(cycles[0].id, {
        end_date: format(addDays(selectedDate, -1), "yyyy-MM-dd"),
        cycle_length: finalLen,
      }).catch(() => {});
    }

    await api.addCycleEntry({
      start_date: dateStr,
      end_date: endDateStr,
      cycle_length: cycleLength,
    }).catch(() => {});

    toast({ title: "Period logged!", description: `${periodDuration}-day period from ${format(selectedDate, "MMM d")}` });
    load();
  };

  const periodDates = cycles.flatMap(c => {
    const start = new Date(c.start_date);
    const end = c.end_date ? new Date(c.end_date) : addDays(start, periodDuration - 1);
    const dates: Date[] = [];
    for (let d = new Date(start); d <= end; d = addDays(d, 1)) dates.push(new Date(d));
    return dates;
  });

  const avgCycleLength = cycles.filter(c => c.cycle_length).reduce(
    (sum, c, _, arr) => sum + c.cycle_length / arr.length, 0
  );

  return (
    <Card>
      <CardHeader className="pb-2">
        <CardTitle className="flex items-center gap-2 text-base">
          <Heart className="h-5 w-5 text-peach" /> Cycle Tracker
        </CardTitle>
      </CardHeader>
      <CardContent className="space-y-3">
        <div className="flex justify-center">
          <Calendar
            mode="single"
            selected={selectedDate}
            onSelect={setSelectedDate}
            modifiers={{ period: periodDates }}
            modifiersStyles={{ period: { backgroundColor: "hsl(var(--peach) / 0.3)", borderRadius: "0" } }}
          />
        </div>

        <div className="grid grid-cols-2 gap-3">
          <div>
            <label className="text-xs text-muted-foreground">Period duration (days)</label>
            <Input
              type="number"
              min={1}
              max={10}
              value={periodDuration}
              onChange={e => setPeriodDuration(Number(e.target.value))}
            />
          </div>
          <div>
            <label className="text-xs text-muted-foreground">Cycle length (days)</label>
            <Input
              type="number"
              min={21}
              max={45}
              value={cycleLength}
              onChange={e => setCycleLength(Number(e.target.value))}
            />
          </div>
        </div>

        <Button onClick={logPeriodStart} className="w-full">
          Log Period Start ({selectedDate ? format(selectedDate, "MMM d") : "select date"})
        </Button>

        {cycles.length > 0 && (
          <div className="space-y-2 pt-2 border-t">
            {avgCycleLength > 0 && (
              <p className="text-sm text-muted-foreground">Average cycle: {Math.round(avgCycleLength)} days</p>
            )}
            {cycles.slice(0, 5).map(c => (
              <div key={c.id} className="flex justify-between text-sm">
                <span>{format(new Date(c.start_date), "MMM d, yyyy")}</span>
                <span className="text-muted-foreground">
                  {c.end_date
                    ? `${differenceInDays(new Date(c.end_date), new Date(c.start_date)) + 1}d period`
                    : "ongoing"}
                  {c.cycle_length ? ` · ${c.cycle_length}d cycle` : ""}
                </span>
              </div>
            ))}
          </div>
        )}
      </CardContent>
    </Card>
  );
}
