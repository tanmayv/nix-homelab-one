import { useEffect, useState } from "react";
import { format } from "date-fns";
import { Card, CardContent } from "@/components/ui/card";
import { Textarea } from "@/components/ui/textarea";
import { Button } from "@/components/ui/button";
import { NotebookPen, Save } from "lucide-react";
import * as api from "@/lib/apiClient";
import { useToast } from "@/hooks/use-toast";

const PROMPTS = [
  { key: "wins", label: "Small wins today", placeholder: "Anything that went well, however small…" },
  { key: "drains", label: "What took energy", placeholder: "A meeting, a thought loop, a task…" },
  { key: "tomorrow", label: "One thing for tomorrow", placeholder: "The single thing that would make tomorrow feel good…" },
] as const;

export function DailyReflectionCard({ onSaved }: { onSaved?: () => void }) {
  const { toast } = useToast();
  const today = format(new Date(), "yyyy-MM-dd");
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    api.getReflection("daily", today).then((data) => {
      if (data) setAnswers((data.answers as Record<string, string>) ?? {});
    }).catch(() => {});
  }, [today]);

  const save = async () => {
    setSaving(true);
    try {
      await api.upsertReflection({ kind: "daily", period_start: today, answers });
      toast({ title: "Saved to insights ✨" });
      onSaved?.();
    } catch {
      toast({ title: "Couldn't save reflection", variant: "destructive" });
    }
    setSaving(false);
  };

  return (
    <Card className="bg-sage-light">
      <CardContent className="p-4 space-y-3">
        <div className="flex items-center gap-2">
          <NotebookPen className="h-5 w-5 text-sage" />
          <div>
            <p className="font-semibold text-sm">Daily reflection</p>
            <p className="text-[11px] text-muted-foreground">3 lines. Saves to your insights.</p>
          </div>
        </div>

        <div className="space-y-2">
          {PROMPTS.map((p) => (
            <div key={p.key}>
              <label className="text-[11px] font-medium text-muted-foreground">{p.label}</label>
              <Textarea
                value={answers[p.key] ?? ""}
                onChange={(e) => setAnswers({ ...answers, [p.key]: e.target.value })}
                placeholder={p.placeholder}
                rows={2}
                className="bg-background/70 text-sm mt-1 resize-none"
              />
            </div>
          ))}
        </div>

        <Button onClick={save} disabled={saving} size="sm" className="w-full">
          <Save className="h-3.5 w-3.5 mr-1.5" />
          {saving ? "Saving…" : "Save reflection"}
        </Button>
      </CardContent>
    </Card>
  );
}
