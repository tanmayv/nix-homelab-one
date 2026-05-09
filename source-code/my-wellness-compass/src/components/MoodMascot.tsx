import { useMemo } from "react";
import { cycleDayToWeek, type CycleWeek } from "@/lib/cycleWeek";

interface Props {
  cycleDay?: number | null;
  energy?: number | null; // 1-5 average for today
  size?: number;
}

type Mood = "hyped" | "focused" | "steady" | "cozy";

const WEEK_MOOD: Record<CycleWeek, Mood> = {
  1: "cozy",
  2: "hyped",
  3: "focused",
  4: "cozy",
};

// Ring + bg color per cycle mood — phase info conveyed through colour, not emoji
const MOOD_BG: Record<Mood, string> = {
  hyped:   "bg-sage/20",
  focused: "bg-sky/15",
  steady:  "bg-sage/15",
  cozy:    "bg-lavender/20",
};

const MOOD_RING: Record<Mood, string> = {
  hyped:   "ring-sage/40",
  focused: "ring-sky/30",
  steady:  "ring-sage/30",
  cozy:    "ring-lavender/40",
};

// Emoji reflects TIME OF DAY — never shows a moon in the afternoon
function getTimeEmoji(): string {
  const h = new Date().getHours();
  if (h >= 5 && h < 9)  return "🌅";  // early morning
  if (h >= 9 && h < 17) return "☀️";  // daytime / afternoon
  if (h >= 17 && h < 21) return "🌇"; // evening
  return "🌙";                          // night
}

export function MoodMascot({ cycleDay, energy, size = 52 }: Props) {
  const mood = useMemo<Mood>(() => {
    let m: Mood = cycleDay ? WEEK_MOOD[cycleDayToWeek(cycleDay)] : "steady";
    if (typeof energy === "number") {
      if (energy <= 2) m = "cozy";
      else if (energy >= 4.5 && m !== "cozy") m = "hyped";
    }
    return m;
  }, [cycleDay, energy]);

  const emoji = getTimeEmoji();
  const px = Math.round(size * 0.46);

  return (
    <div
      className={`shrink-0 rounded-full flex items-center justify-center ring-2 ${MOOD_BG[mood]} ${MOOD_RING[mood]}`}
      style={{ width: size, height: size }}
    >
      <span style={{ fontSize: px, lineHeight: 1 }}>{emoji}</span>
    </div>
  );
}
