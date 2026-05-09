// Soft inline prompt shown on the dashboard when context suggests the user
// might be heading toward overstimulation. They can accept (→ freeze mode)
// or wave it off.

import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { LifeBuoy, X } from "lucide-react";

interface Props {
  reason: string;
  onAccept: () => void;
  onDismiss: () => void;
}

export function OverstimAutoPrompt({ reason, onAccept, onDismiss }: Props) {
  return (
    <Card className="bg-peach/20 border-peach/40">
      <CardContent className="p-3 flex items-start gap-3">
        <div className="h-8 w-8 rounded-full bg-peach/40 flex items-center justify-center shrink-0">
          <LifeBuoy className="h-4 w-4 text-peach-foreground" />
        </div>
        <div className="flex-1 min-w-0 space-y-2">
          <p className="text-sm">{reason}</p>
          <div className="flex gap-2">
            <Button size="sm" variant="default" className="h-8 text-xs flex-1" onClick={onAccept}>
              Yes, slow it down
            </Button>
            <Button size="sm" variant="ghost" className="h-8 text-xs" onClick={onDismiss}>
              I'm okay
            </Button>
          </div>
        </div>
        <button
          type="button"
          onClick={onDismiss}
          aria-label="Dismiss"
          className="text-muted-foreground hover:text-foreground"
        >
          <X className="h-4 w-4" />
        </button>
      </CardContent>
    </Card>
  );
}
