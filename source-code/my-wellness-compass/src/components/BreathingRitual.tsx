// Full-screen calming 2-minute box-breathing ritual.
// Phases: inhale 4s → hold 4s → exhale 4s → hold 4s, repeat.

import { useEffect, useRef, useState } from "react";
import { Dialog, DialogContent } from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";

const PHASES = [
  { label: "Breathe in", seconds: 4 },
  { label: "Hold", seconds: 4 },
  { label: "Breathe out", seconds: 4 },
  { label: "Hold", seconds: 4 },
] as const;

const TOTAL_SECONDS = 120; // 2 minutes

interface Props {
  open: boolean;
  onClose: () => void;
}

export function BreathingRitual({ open, onClose }: Props) {
  const [phaseIdx, setPhaseIdx] = useState(0);
  const [phaseSec, setPhaseSec] = useState(0);
  const [elapsed, setElapsed] = useState(0);
  const intervalRef = useRef<number | null>(null);

  useEffect(() => {
    if (!open) return;
    setPhaseIdx(0);
    setPhaseSec(0);
    setElapsed(0);

    intervalRef.current = window.setInterval(() => {
      setElapsed((e) => e + 1);
      setPhaseSec((s) => {
        const next = s + 1;
        if (next >= PHASES[phaseIdxRef.current].seconds) {
          phaseIdxRef.current = (phaseIdxRef.current + 1) % PHASES.length;
          setPhaseIdx(phaseIdxRef.current);
          return 0;
        }
        return next;
      });
    }, 1000);
    return () => {
      if (intervalRef.current) window.clearInterval(intervalRef.current);
    };
  }, [open]);

  // Use a ref so the interval callback always sees latest phase without re-subscribing
  const phaseIdxRef = useRef(0);
  useEffect(() => {
    phaseIdxRef.current = phaseIdx;
  }, [phaseIdx]);

  useEffect(() => {
    if (elapsed >= TOTAL_SECONDS && intervalRef.current) {
      window.clearInterval(intervalRef.current);
    }
  }, [elapsed]);

  const phase = PHASES[phaseIdx];
  // Scale circle: largest on inhale, smallest on exhale, steady on holds
  const scale =
    phase.label === "Breathe in"
      ? 0.7 + (phaseSec / phase.seconds) * 0.5
      : phase.label === "Breathe out"
        ? 1.2 - (phaseSec / phase.seconds) * 0.5
        : phase.label === "Hold" && phaseIdx === 1
          ? 1.2
          : 0.7;

  const done = elapsed >= TOTAL_SECONDS;

  return (
    <Dialog open={open} onOpenChange={(v) => !v && onClose()}>
      <DialogContent className="max-w-md bg-lavender-light p-8">
        <div className="flex flex-col items-center gap-6 py-4">
          {done ? (
            <>
              <div className="text-5xl">🌿</div>
              <p className="text-lg font-semibold text-center">You're back with yourself.</p>
              <p className="text-sm text-muted-foreground text-center">
                Notice how your shoulders feel. That's enough for now.
              </p>
              <Button onClick={onClose} className="mt-2">Close</Button>
            </>
          ) : (
            <>
              <p className="text-xs text-muted-foreground">
                {Math.max(0, TOTAL_SECONDS - elapsed)}s remaining
              </p>
              <div className="relative h-56 w-56 flex items-center justify-center">
                <div
                  className="absolute inset-0 rounded-full bg-lavender/40 transition-transform duration-1000 ease-in-out"
                  style={{ transform: `scale(${scale})` }}
                />
                <div
                  className="absolute inset-6 rounded-full bg-lavender/60 transition-transform duration-1000 ease-in-out"
                  style={{ transform: `scale(${scale})` }}
                />
                <p className="relative text-xl font-semibold text-foreground">{phase.label}</p>
              </div>
              <Button variant="ghost" size="sm" onClick={onClose} className="text-xs">
                End early
              </Button>
            </>
          )}
        </div>
      </DialogContent>
    </Dialog>
  );
}
