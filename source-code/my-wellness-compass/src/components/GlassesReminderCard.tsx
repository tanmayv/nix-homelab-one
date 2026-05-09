import { useEffect, useState } from "react";
import { Glasses, X } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { format } from "date-fns";

const STORAGE_KEY = "glasses-reminder:dismissedOn";

/**
 * Small inline nudge on the Dashboard that reminds the user to put their
 * glasses on. Shows during typical screen-time hours (07:00–20:00),
 * dismissible for the rest of the day.
 */
export function GlassesReminderCard() {
  const today = format(new Date(), "yyyy-MM-dd");
  const [dismissed, setDismissed] = useState<boolean>(() => {
    try {
      return localStorage.getItem(STORAGE_KEY) === today;
    } catch {
      return false;
    }
  });
  const [hour, setHour] = useState(() => new Date().getHours());

  useEffect(() => {
    const id = setInterval(() => setHour(new Date().getHours()), 60_000);
    return () => clearInterval(id);
  }, []);

  if (dismissed) return null;
  if (hour < 7 || hour >= 20) return null;

  const dismiss = () => {
    try {
      localStorage.setItem(STORAGE_KEY, today);
    } catch {}
    setDismissed(true);
    window.dispatchEvent(new CustomEvent("skincare:changed"));
  };

  return (
    <Card className="bg-lavender-light">
      <CardContent className="p-3 flex items-center gap-3">
        <div className="h-9 w-9 rounded-full bg-background/70 flex items-center justify-center shrink-0">
          <Glasses className="h-4 w-4 text-lavender" />
        </div>
        <div className="flex-1 min-w-0">
          <p className="text-sm font-medium text-foreground leading-tight">
            Put your glasses on
          </p>
          <p className="text-xs text-muted-foreground leading-tight">
            Skip the squint — keep them on through screen time
          </p>
        </div>
        <Button
          size="icon"
          variant="ghost"
          className="h-7 w-7 shrink-0"
          onClick={dismiss}
          aria-label="Dismiss for today"
        >
          <X className="h-4 w-4" />
        </Button>
      </CardContent>
    </Card>
  );
}
