import { useEffect, useState } from "react";
import { format, startOfMonth, startOfQuarter } from "date-fns";
import { Card, CardContent } from "@/components/ui/card";
import { Textarea } from "@/components/ui/textarea";
import { Button } from "@/components/ui/button";
import { Compass, Telescope, Save } from "lucide-react";
import * as api from "@/lib/apiClient";
import { useToast } from "@/hooks/use-toast";

interface Props {
  kind: "monthly" | "quarterly";
}

const PROMPTS = {
  monthly: [
    { key: "engaging", label: "Am I engaging or withdrawing?" },
    { key: "honest", label: "Did I say the hard thing or swallow it?" },
    { key: "patterns", label: "Any patterns I want to monitor?" },
  ],
  quarterly: [
    { key: "learning", label: "Am I still learning?" },
    { key: "relationship", label: "Do I have one real relationship at work?" },
    { key: "giving", label: "Is this role still giving me something?" },
    { key: "decision", label: "What conscious decision am I making this quarter?" },
  ],
} as const;

export function ReflectionCard({ kind }: Props) {
  const { toast } = useToast();
  const periodStart = format(
    kind === "monthly" ? startOfMonth(new Date()) : startOfQuarter(new Date()),
    "yyyy-MM-dd",
  );
  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    api.getReflection(kind, periodStart).then((data) => {
      if (data) setAnswers((data.answers as Record<string, string>) ?? {});
    }).catch(() => {});
  }, [kind, periodStart]);

  const save = async () => {
    setSaving(true);
    try {
      await api.upsertReflection({ kind, period_start: periodStart, answers });
      toast({ title: kind === "monthly" ? "Monthly check-in saved" : "Quarterly review saved" });
    } catch {
      toast({ title: "Couldn't save", variant: "destructive" });
    }
    setSaving(false);
  };

  const Icon = kind === "monthly" ? Compass : Telescope;
  const tone = kind === "monthly" ? "bg-peach-light" : "bg-lavender-light";
  const iconTone = kind === "monthly" ? "text-peach" : "text-lavender";

  return (
    <Card className={tone}>
      <CardContent className="p-4 space-y-3">
        <div className="flex items-center gap-2">
          <Icon className={`h-5 w-5 ${iconTone}`} />
          <div>
            <p className="font-semibold text-sm">
              {kind === "monthly" ? "Monthly engagement check-in" : "Quarterly role review"}
            </p>
            <p className="text-[11px] text-muted-foreground">
              {kind === "monthly" ? "Pattern monitor" : "Conscious decisions, not exit-cycle ones"}
            </p>
          </div>
        </div>

        <div className="space-y-2">
          {PROMPTS[kind].map((p) => (
            <div key={p.key}>
              <label className="text-[11px] font-medium text-muted-foreground">{p.label}</label>
              <Textarea
                value={answers[p.key] ?? ""}
                onChange={(e) => setAnswers({ ...answers, [p.key]: e.target.value })}
                rows={2}
                className="bg-background/70 text-sm mt-1 resize-none"
              />
            </div>
          ))}
        </div>

        <Button onClick={save} disabled={saving} size="sm" className="w-full">
          <Save className="h-3.5 w-3.5 mr-1.5" />
          {saving ? "Saving…" : "Save"}
        </Button>
      </CardContent>
    </Card>
  );
}
