// Bottom sheet shown when the user taps the "Feeling great" button.
// Captures the surge: pick an intent, see cycle-aware suggestions, log it.
// Tone leans into the user's current cycle week — Week 2 (follicular) gets
// "go big" prompts, Week 4 (late luteal) reminds to channel it gently.

import { useState } from "react";
import { Sheet, SheetContent, SheetHeader, SheetTitle, SheetDescription } from "@/components/ui/sheet";
import { Button } from "@/components/ui/button";
import { BookOpen, Dumbbell, Palette, Users, Brain, MoreHorizontal, Check, Timer, Play } from "lucide-react";
import { logHighEnergyEvent, type HighEnergyIntent } from "@/lib/logHighEnergyEvent";
import { useFocusSession } from "@/hooks/useFocusSession";

interface Props {
  open: boolean;
  onClose: () => void;
  cycleWeek?: number | null;
}

const INTENTS: { id: HighEnergyIntent; label: string; icon: typeof BookOpen; tint: string }[] = [
  { id: "learn", label: "Learn", icon: BookOpen, tint: "bg-sky/20 text-sky" },
  { id: "exercise", label: "Move", icon: Dumbbell, tint: "bg-sage/20 text-sage" },
  { id: "create", label: "Create", icon: Palette, tint: "bg-peach/30 text-peach-foreground" },
  { id: "deepwork", label: "Deep work", icon: Brain, tint: "bg-lavender/20 text-lavender" },
  { id: "social", label: "Connect", icon: Users, tint: "bg-peach/20 text-peach-foreground" },
  { id: "other", label: "Something else", icon: MoreHorizontal, tint: "bg-muted text-muted-foreground" },
];

function suggestionFor(intent: HighEnergyIntent, week: number | null | undefined): string {
  // Cycle-aware nudges so the suggestion matches what her body's actually up for.
  const w = week ?? 0;
  if (intent === "learn") {
    if (w === 2) return "Pick the hardest thing on your reading list — your brain's primed for it.";
    if (w === 4) return "Choose something gentle: a podcast or short article, not a dense textbook.";
    return "Block 25 minutes for one focused learning sprint.";
  }
  if (intent === "exercise") {
    if (w === 1) return "Keep it light — a walk or stretch, not a max-effort session.";
    if (w === 2) return "Go hard. This is your peak strength window.";
    if (w === 4) return "Yoga, mobility, or a slow walk. Honour the lower-output phase.";
    return "Pick something you'll actually enjoy — momentum matters more than intensity.";
  }
  if (intent === "create") {
    if (w === 2) return "Your most original ideas live here. Capture, don't edit yet.";
    if (w === 4) return "Let it be messy. Reflective work fits this week.";
    return "Set a 30-min timer and just start — perfection later.";
  }
  if (intent === "deepwork") {
    if (w === 2) return "90-minute focus block. Phone in another room. Go.";
    if (w === 4) return "Pick admin or detail work — easier to sustain than novel problem-solving.";
    return "One task. Timer on. Notifications off.";
  }
  if (intent === "social") {
    if (w === 2) return "Reach out to one person you've been meaning to reconnect with.";
    if (w === 4) return "Stick to people who feel safe — you're more sensitive right now.";
    return "Quality over quantity — one good conversation is enough.";
  }
  return "Whatever it is, give it a clear edge: start time, end time, one outcome.";
}

export function HighEnergyCaptureSheet({ open, onClose, cycleWeek }: Props) {
  const [picked, setPicked] = useState<HighEnergyIntent | null>(null);
  const [logged, setLogged] = useState(false);
  const [duration, setDuration] = useState<number>(25);
  const focus = useFocusSession();

  const reset = () => {
    setPicked(null);
    setLogged(false);
    setDuration(25);
  };

  const handleClose = () => {
    onClose();
    // small delay so the closing animation looks clean
    setTimeout(reset, 200);
  };

  const handlePick = (intent: HighEnergyIntent) => {
    setPicked(intent);
    void logHighEnergyEvent("sos", intent);
    setLogged(true);
  };

  const handleStart = () => {
    if (!picked) return;
    const label = INTENTS.find((i) => i.id === picked)?.label ?? "Focus";
    focus.start(picked, label, duration);
    handleClose();
  };

  // Suggested defaults — gentler in the late-luteal window so the user
  // doesn't over-commit during a phase that drains faster.
  const durationOptions = cycleWeek === 4 ? [15, 25, 45] : [25, 60, 90];

  const headline = cycleWeek === 2
    ? "Peak window — what do you want to use it on?"
    : cycleWeek === 4
      ? "Nice surge. Let's channel it gently."
      : "Lovely. What does this energy want to go toward?";

  return (
    <Sheet open={open} onOpenChange={(o) => !o && handleClose()}>
      <SheetContent side="bottom" className="rounded-t-3xl">
        <SheetHeader className="text-left">
          <SheetTitle className="flex items-center gap-2">
            <span className="text-2xl">✨</span>
            <span>{headline}</span>
          </SheetTitle>
          <SheetDescription>
            Capturing it makes it more likely you'll actually use it. We'll also remember the pattern.
          </SheetDescription>
        </SheetHeader>

        {!picked ? (
          <div className="grid grid-cols-2 gap-2 mt-4">
            {INTENTS.map(({ id, label, icon: Icon, tint }) => (
              <button
                key={id}
                type="button"
                onClick={() => handlePick(id)}
                className="flex items-center gap-3 p-3 rounded-xl border bg-card hover:bg-accent/40 transition-colors text-left"
              >
                <div className={`h-9 w-9 rounded-full flex items-center justify-center shrink-0 ${tint}`}>
                  <Icon className="h-4 w-4" />
                </div>
                <span className="text-sm font-medium">{label}</span>
              </button>
            ))}
          </div>
        ) : (
          <div className="mt-4 space-y-4">
            <div className="rounded-xl bg-sage/10 border border-sage/30 p-4 space-y-2">
              <div className="flex items-center gap-2">
                <div className="h-7 w-7 rounded-full bg-sage/30 flex items-center justify-center">
                  <Check className="h-4 w-4 text-sage" />
                </div>
                <p className="text-sm font-medium">Logged — {INTENTS.find((i) => i.id === picked)?.label}</p>
              </div>
              <p className="text-sm text-muted-foreground">{suggestionFor(picked, cycleWeek)}</p>
            </div>

            <div className="space-y-2">
              <div className="flex items-center gap-2">
                <Timer className="h-4 w-4 text-sunshine" />
                <p className="text-sm font-medium">Pick a focus block</p>
              </div>
              <div className="grid grid-cols-3 gap-2">
                {durationOptions.map((mins) => (
                  <button
                    key={mins}
                    type="button"
                    onClick={() => setDuration(mins)}
                    className={`rounded-xl border p-2.5 text-center transition-colors ${
                      duration === mins
                        ? "border-sunshine bg-sunshine-light text-foreground"
                        : "border-border bg-card hover:bg-accent/40"
                    }`}
                  >
                    <p className="text-base font-semibold">{mins}</p>
                    <p className="text-[10px] uppercase tracking-wider text-muted-foreground">min</p>
                  </button>
                ))}
              </div>
              <p className="text-[11px] text-muted-foreground">
                We'll mute the "take a break" prompts while you're in flow.
              </p>
            </div>

            <div className="flex gap-2">
              <Button variant="outline" size="sm" className="flex-1" onClick={reset}>
                Pick another
              </Button>
              <Button size="sm" className="flex-1 gap-1.5" onClick={handleStart}>
                <Play className="h-3.5 w-3.5" />
                Start {duration}m
              </Button>
            </div>

            {logged && (
              <p className="text-[11px] text-muted-foreground text-center">
                Surfacing in Insights so you can spot when your high-energy windows hit.
              </p>
            )}
          </div>
        )}
      </SheetContent>
    </Sheet>
  );
}