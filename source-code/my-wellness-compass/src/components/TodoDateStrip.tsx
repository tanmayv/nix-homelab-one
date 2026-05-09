import { useEffect, useMemo, useState } from "react";
import { addDays, format, isSameDay, isToday, subDays } from "date-fns";
import { CalendarIcon } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Calendar } from "@/components/ui/calendar";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { cn } from "@/lib/utils";
import { holidayName, isHoliday, isWeekend } from "@/lib/holidays";
import * as api from "@/lib/apiClient";

interface Props {
  selectedDate: Date;
  onSelect: (d: Date) => void;
}

const STORAGE_PREFIX = "todos:";

function loadDatesWithEntries(): Set<string> {
  const dates = new Set<string>();
  try {
    for (let i = 0; i < localStorage.length; i++) {
      const key = localStorage.key(i);
      if (!key || !key.startsWith(STORAGE_PREFIX)) continue;
      const dateStr = key.slice(STORAGE_PREFIX.length);
      try {
        const raw = localStorage.getItem(key);
        if (!raw) continue;
        const parsed = JSON.parse(raw);
        const hasCustoms = Array.isArray(parsed.customs) && parsed.customs.length > 0;
        const hasDone = parsed.done && Object.values(parsed.done).some(Boolean);
        const hasDeferred = Array.isArray(parsed.deferredSuggestions) && parsed.deferredSuggestions.length > 0;
        if (hasCustoms || hasDone || hasDeferred) dates.add(dateStr);
      } catch {
        // ignore malformed entries
      }
    }
  } catch {
    // ignore storage access errors
  }
  return dates;
}

export function TodoDateStrip({ selectedDate, onSelect }: Props) {
  const start = new Date();
  const days = Array.from({ length: 7 }, (_, i) => addDays(start, i));

  const [entryDates, setEntryDates] = useState<Set<string>>(() => loadDatesWithEntries());
  const [popoverOpen, setPopoverOpen] = useState(false);

  useEffect(() => {
    const refresh = () => setEntryDates(loadDatesWithEntries());
    const onStorage = (e: StorageEvent) => {
      if (e.key && e.key.startsWith(STORAGE_PREFIX)) refresh();
    };
    window.addEventListener("storage", onStorage);
    window.addEventListener("focus", refresh);

    const from = format(subDays(new Date(), 30), "yyyy-MM-dd");
    void api.getTodoStates(from)
      .then((rows) => {
        if (!rows) return;
        setEntryDates((prev) => {
          const merged = new Set(prev);
          for (const row of rows) {
            const s = row.day_state;
            const hasCustoms = Array.isArray(s?.customs) && s.customs.length > 0;
            const hasDone = s?.done && Object.values(s.done as Record<string, boolean>).some(Boolean);
            if (hasCustoms || hasDone) merged.add(row.state_date);
          }
          return merged;
        });
      })
      .catch(() => {});

    return () => {
      window.removeEventListener("storage", onStorage);
      window.removeEventListener("focus", refresh);
    };
  }, []);

  useEffect(() => {
    setEntryDates(loadDatesWithEntries());
  }, [selectedDate]);

  const hasEntry = (d: Date) => entryDates.has(format(d, "yyyy-MM-dd"));

  const entryDateObjects = useMemo(
    () => Array.from(entryDates).map((s) => new Date(`${s}T00:00:00`)),
    [entryDates],
  );

  return (
    <div className="flex items-center gap-2">
      <div className="flex-1 overflow-x-auto -mx-1 px-1 scrollbar-none">
        <div className="flex gap-1.5">
          {days.map((d) => {
            const active = isSameDay(d, selectedDate);
            const today = isToday(d);
            const entry = hasEntry(d);
            const holiday = isHoliday(d);
            const weekend = isWeekend(d);
            const hName = holidayName(d);
            return (
              <button
                key={d.toISOString()}
                type="button"
                onClick={() => onSelect(d)}
                title={hName ?? (weekend ? "Weekend" : undefined)}
                className={cn(
                  "flex flex-col items-center justify-center min-w-[44px] py-1.5 px-2 rounded-xl text-xs transition-colors",
                  active
                    ? "bg-sky text-sky-foreground"
                    : holiday
                      ? "bg-peach/30 text-foreground hover:bg-peach/40"
                      : weekend
                        ? "bg-lavender/20 text-foreground hover:bg-lavender/30"
                        : "bg-background/70 text-foreground hover:bg-background",
                )}
              >
                <span className="text-[10px] uppercase tracking-wide opacity-80">
                  {format(d, "EEE")}
                </span>
                <span className="text-sm font-semibold leading-tight">{format(d, "d")}</span>
                <span className="flex items-center gap-0.5 mt-0.5 h-1">
                  {today && (
                    <span
                      className={cn(
                        "h-1 w-1 rounded-full",
                        active ? "bg-sky-foreground" : "bg-sky",
                      )}
                    />
                  )}
                  {entry && (
                    <span
                      className={cn(
                        "h-1 w-1 rounded-full",
                        active ? "bg-sky-foreground" : "bg-sage",
                      )}
                    />
                  )}
                </span>
              </button>
            );
          })}
        </div>
      </div>
      <Popover
        open={popoverOpen}
        onOpenChange={(open) => {
          setPopoverOpen(open);
          if (open) setEntryDates(loadDatesWithEntries());
        }}
      >
        <PopoverTrigger asChild>
          <Button
            type="button"
            variant="ghost"
            size="icon"
            className="h-9 w-9 shrink-0 bg-background/70"
            aria-label="Pick a date"
          >
            <CalendarIcon className="h-4 w-4" />
          </Button>
        </PopoverTrigger>
        <PopoverContent className="w-auto p-0" align="end">
          <Calendar
            mode="single"
            selected={selectedDate}
            onSelect={(d) => {
              if (d) {
                onSelect(d);
                setPopoverOpen(false);
              }
            }}
            initialFocus
            modifiers={{
              hasEntry: entryDateObjects,
              holiday: (date) => isHoliday(date),
              weekend: (date) => isWeekend(date),
            }}
            modifiersClassNames={{
              hasEntry:
                "relative after:content-[''] after:absolute after:bottom-1 after:left-1/2 after:-translate-x-1/2 after:h-1 after:w-1 after:rounded-full after:bg-sage",
              holiday: "bg-peach/30 text-foreground font-semibold rounded-md",
              weekend: "text-lavender",
            }}
            className={cn("p-3 pointer-events-auto")}
          />
        </PopoverContent>
      </Popover>
    </div>
  );
}
