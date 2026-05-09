// Floating "Feeling great" button — positive companion to OverstimSosButton.
// Sits just above the SOS button at bottom-right. Single tap opens the
// high-energy capture sheet so the user can channel the surge intentionally.

import { Button } from "@/components/ui/button";
import { Sparkles } from "lucide-react";

interface Props {
  onTrigger: () => void;
}

export function HighEnergyButton({ onTrigger }: Props) {
  return (
    <Button
      type="button"
      onClick={onTrigger}
      size="sm"
      variant="outline"
      className="fixed bottom-36 right-4 z-40 rounded-full bg-card/95 backdrop-blur border-border/70 text-foreground gap-2 h-9 px-3.5 shadow-pop hover:bg-sunshine-light hover:border-sunshine/30 hover:text-sunshine transition-colors"
      aria-label="I have extra energy"
    >
      <Sparkles className="h-4 w-4 text-sunshine" strokeWidth={2} />
      <span className="text-xs font-medium">Feeling great</span>
    </Button>
  );
}