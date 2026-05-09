import { useTimeOfDay } from "@/hooks/useTimeOfDay";

export function TimeOfDayBanner() {
  const { label, message, emoji } = useTimeOfDay();

  return (
    <div className="flex items-center gap-2 rounded-lg border border-border/40 bg-card/60 px-3 py-2">
      <span className="text-base leading-none">{emoji}</span>
      <span className="text-sm font-semibold">{label}</span>
      <span className="text-muted-foreground/60 text-xs">·</span>
      <span className="text-xs text-muted-foreground truncate">{message}</span>
    </div>
  );
}
