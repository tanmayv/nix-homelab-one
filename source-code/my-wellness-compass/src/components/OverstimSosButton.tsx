// Floating "It's too much" SOS button. Always visible at bottom-right (above
// the bottom nav) when freeze mode is NOT already active. Single tap activates
// freeze mode.

import { Button } from "@/components/ui/button";
import { LifeBuoy } from "lucide-react";

interface Props {
  onTrigger: () => void;
}

export function OverstimSosButton({ onTrigger }: Props) {
  return (
    <Button
      type="button"
      onClick={onTrigger}
      size="sm"
      variant="outline"
      className="fixed bottom-24 right-4 z-40 rounded-full bg-card/95 backdrop-blur border-border/70 text-foreground gap-2 h-9 px-3.5 shadow-pop hover:bg-bubblegum-light hover:border-bubblegum/30 hover:text-bubblegum transition-colors"
      aria-label="I feel overwhelmed"
    >
      <LifeBuoy className="h-4 w-4 text-bubblegum" strokeWidth={2} />
      <span className="text-xs font-medium">Too much</span>
    </Button>
  );
}
