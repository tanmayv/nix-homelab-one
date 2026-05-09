import { Briefcase, Sparkles, BookOpen, Footprints, Music, Palette, Flower2, Gamepad2, ChefHat } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";
import { useLogoffCountdown } from "@/hooks/useLogoffCountdown";
import { cn } from "@/lib/utils";

const urgencyColors = {
  green: "text-sage",
  yellow: "text-peach",
  red: "text-peach",
  done: "text-lavender",
};

const HOBBY_IDEAS = [
  { icon: BookOpen, label: "Read a few pages", detail: "10 min, anything that's not work" },
  { icon: Footprints, label: "Walk it off", detail: "Loop around the block, no phone" },
  { icon: Music, label: "Put on a record", detail: "Something you actually love" },
  { icon: Palette, label: "Make something", detail: "Doodle, knit, write — no goal" },
  { icon: Flower2, label: "Tend the plants", detail: "Water, prune, just look" },
  { icon: Gamepad2, label: "Play, on purpose", detail: "Game, puzzle, anything light" },
  { icon: ChefHat, label: "Cook something fun", detail: "Try one new thing for dinner" },
] as const;

function pickHobbyForToday() {
  const d = new Date();
  const dayOfYear = Math.floor((d.getTime() - new Date(d.getFullYear(), 0, 0).getTime()) / 86400000);
  return HOBBY_IDEAS[dayOfYear % HOBBY_IDEAS.length];
}

export function LogoffCountdown({ logoff }: { logoff?: string }) {
  const { countdown, urgency, isLate } = useLogoffCountdown(logoff);

  if (urgency === "done") {
    const hobby = pickHobbyForToday();
    const Icon = hobby.icon;
    return (
      <Card className="bg-lavender-light border border-white/10 h-full">
        <CardContent className="flex flex-col gap-2 p-4 h-full">
          <div className="flex items-center justify-between gap-1.5">
            <div className="flex items-center gap-1.5">
              <Sparkles className="h-3.5 w-3.5 text-lavender" />
              <p className="text-[10px] uppercase tracking-wider font-semibold text-lavender">Past logoff</p>
            </div>
            <p className="text-xs font-medium text-muted-foreground">{countdown}</p>
          </div>
          <div className="flex items-start gap-2.5">
            <div className="h-8 w-8 rounded-full bg-white/8 flex items-center justify-center shrink-0">
              <Icon className="h-4 w-4 text-lavender" />
            </div>
            <div className="min-w-0">
              <p className="text-sm font-semibold leading-tight">{hobby.label}</p>
              <p className="text-[11px] text-muted-foreground leading-snug mt-0.5">{hobby.detail}</p>
            </div>
          </div>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card className="bg-sky-light border border-white/10 h-full">
      <CardContent className="flex items-center gap-3 p-4 h-full">
        <Briefcase className={cn("h-5 w-5 shrink-0", urgencyColors[urgency])} />
        <div className="min-w-0">
          <p className="text-[10px] uppercase tracking-wider text-muted-foreground/70">
            {isLate ? "Past logoff" : "Until log off"}
          </p>
          <p className={cn("text-4xl font-black leading-none tracking-tight number-glow mt-0.5", urgencyColors[urgency])}>
            {countdown}
          </p>
        </div>
      </CardContent>
    </Card>
  );
}
