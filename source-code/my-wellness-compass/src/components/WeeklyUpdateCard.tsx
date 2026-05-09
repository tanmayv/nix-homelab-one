import { useEffect, useState } from "react";
import { format, startOfWeek } from "date-fns";
import { Card, CardContent } from "@/components/ui/card";
import { Textarea } from "@/components/ui/textarea";
import { Button } from "@/components/ui/button";
import { CalendarCheck, Save } from "lucide-react";
import * as api from "@/lib/apiClient";
import { useToast } from "@/hooks/use-toast";

export function WeeklyUpdateCard() {
  const { toast } = useToast();
  const weekStart = format(startOfWeek(new Date(), { weekStartsOn: 1 }), "yyyy-MM-dd");
  const [produced, setProduced] = useState("");
  const [blockers, setBlockers] = useState("");
  const [nextWeek, setNextWeek] = useState("");
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    api.getWeeklyUpdate(weekStart).then((data) => {
      if (data) {
        setProduced(data.produced ?? "");
        setBlockers(data.blockers ?? "");
        setNextWeek(data.next_week ?? "");
      }
    }).catch(() => {});
  }, [weekStart]);

  const save = async () => {
    setSaving(true);
    try {
      await api.upsertWeeklyUpdate({ week_start: weekStart, produced, blockers, next_week: nextWeek });
      toast({ title: "Saved this week's update ✨" });
    } catch {
      toast({ title: "Couldn't save update", variant: "destructive" });
    }
    setSaving(false);
  };

  return (
    <Card className="bg-sky-light">
      <CardContent className="p-4 space-y-3">
        <div className="flex items-center gap-2">
          <CalendarCheck className="h-5 w-5 text-sky" />
          <div>
            <p className="font-semibold text-sm">Friday: 3-line manager update</p>
            <p className="text-[11px] text-muted-foreground">Week of {format(new Date(weekStart), "MMM d")}. 10 min, compounds.</p>
          </div>
        </div>

        <div className="space-y-2">
          <div>
            <label className="text-[11px] font-medium text-muted-foreground">What I produced</label>
            <Textarea
              value={produced}
              onChange={(e) => setProduced(e.target.value)}
              placeholder="Shipped X · drafted Y · unblocked Z"
              rows={2}
              className="bg-background/70 text-sm mt-1 resize-none"
            />
          </div>
          <div>
            <label className="text-[11px] font-medium text-muted-foreground">Blockers / asks</label>
            <Textarea
              value={blockers}
              onChange={(e) => setBlockers(e.target.value)}
              placeholder="Need decision on… waiting on…"
              rows={2}
              className="bg-background/70 text-sm mt-1 resize-none"
            />
          </div>
          <div>
            <label className="text-[11px] font-medium text-muted-foreground">Plan for next week</label>
            <Textarea
              value={nextWeek}
              onChange={(e) => setNextWeek(e.target.value)}
              placeholder="Focus on…"
              rows={2}
              className="bg-background/70 text-sm mt-1 resize-none"
            />
          </div>
        </div>

        <Button onClick={save} disabled={saving} size="sm" className="w-full">
          <Save className="h-3.5 w-3.5 mr-1.5" />
          {saving ? "Saving…" : "Save update"}
        </Button>
      </CardContent>
    </Card>
  );
}
