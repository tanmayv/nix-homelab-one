import { Sparkles } from "lucide-react";
import { BottomNav } from "@/components/BottomNav";

export default function Coach() {
  return (
    <div className="min-h-screen pb-20 bg-background">
      <div className="mx-auto max-w-md flex flex-col h-[calc(100vh-0px)]">
        <div className="flex items-center gap-2 p-4 border-b bg-card/60">
          <div className="h-9 w-9 rounded-full bg-primary/15 flex items-center justify-center">
            <Sparkles className="h-4 w-4 text-primary" />
          </div>
          <div>
            <p className="text-sm font-semibold">Coach</p>
            <p className="text-[11px] text-muted-foreground">Here to listen &amp; tweak your routine</p>
          </div>
        </div>
        <div className="flex-1 flex flex-col items-center justify-center gap-3 px-6 text-center">
          <div className="text-3xl">💛</div>
          <p className="text-sm font-medium">Coach is currently unavailable</p>
          <p className="text-xs text-muted-foreground">The AI Coach has been disabled.</p>
        </div>
      </div>
      <BottomNav />
    </div>
  );
}
