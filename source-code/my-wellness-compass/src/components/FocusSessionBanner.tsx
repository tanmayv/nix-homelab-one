// Sticky banner shown while a high-energy focus session is running.
// Displays the intent + countdown and offers a quick "End early" action.
// Sits below the page header so it stays visible as the user scrolls
// through the dashboard or navigates between tabs.

import { useEffect, useState } from "react";
import { Button } from "@/components/ui/button";
import { Sparkles, X } from "lucide-react";
import type { FocusSessionState } from "@/hooks/useFocusSession";

interface Props {
  session: FocusSessionState;
  msRemaining: number;
  isRunning: boolean;
  onCancel: () => void;
}

function formatRemaining(ms: number): string {
  const totalSec = Math.max(0, Math.ceil(ms / 1000));
  const m = Math.floor(totalSec / 60);
  const s = totalSec % 60;
  if (m === 0) return `${s}s left`;
  return s === 0 ? `${m}m left` : `${m}m ${s.toString().padStart(2, "0")}s left`;
}

export function FocusSessionBanner({ session, msRemaining, isRunning, onCancel }: Props) {
  // Local 1-second tick for a smooth countdown without thrashing parent state.
  const [, setNow] = useState(Date.now());
  useEffect(() => {
    const id = window.setInterval(() => setNow(Date.now()), 1000);
    return () => window.clearInterval(id);
  }, []);

  const liveRemaining = Math.max(0, session.endsAt - Date.now());
  const display = isRunning
    ? formatRemaining(liveRemaining || msRemaining)
    : "Nice work — afterglow window";

  const pct = isRunning
    ? Math.min(100, ((session.durationMinutes * 60 * 1000 - liveRemaining) / (session.durationMinutes * 60 * 1000)) * 100)
    : 100;

  return (
    <div className="rounded-2xl border border-sunshine/30 bg-sunshine-light/60 backdrop-blur p-3 shadow-soft overflow-hidden">
      <div className="flex items-center gap-3">
        <div className="h-9 w-9 rounded-full bg-sunshine/30 flex items-center justify-center shrink-0">
          <Sparkles className="h-4 w-4 text-sunshine" />
        </div>
        <div className="flex-1 min-w-0">
          <p className="text-xs uppercase tracking-wider text-sunshine font-semibold">
            Focus · {session.intentLabel}
          </p>
          <p className="text-sm font-medium text-foreground truncate">{display}</p>
        </div>
        <Button
          type="button"
          variant="ghost"
          size="sm"
          className="h-8 w-8 p-0 rounded-full hover:bg-sunshine/20"
          onClick={onCancel}
          aria-label={isRunning ? "End session early" : "Dismiss"}
        >
          <X className="h-4 w-4" />
        </Button>
      </div>
      <div className="mt-2 h-1 rounded-full bg-sunshine/15 overflow-hidden">
        <div
          className="h-full bg-sunshine transition-[width] duration-1000 ease-linear"
          style={{ width: `${pct}%` }}
        />
      </div>
    </div>
  );
}
