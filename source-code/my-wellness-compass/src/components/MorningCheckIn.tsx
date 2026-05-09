import { useEffect, useMemo, useState } from "react";
import { Card, CardContent } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Sparkles, X } from "lucide-react";
import { format } from "date-fns";

export interface CheckInAnswers {
  workMode?: "office" | "home" | "out";
  sleep?: "poor" | "okay" | "good";
  energy?: "low" | "okay" | "great" | "overwhelmed";
  intent?: "rest" | "balanced" | "active";
}

interface Question {
  id: keyof CheckInAnswers;
  prompt: string;
  options: { value: string; label: string }[];
}

interface Props {
  defaultIsOfficeDay: boolean;
  onAnswered: (answers: CheckInAnswers) => void;
}

const STORAGE_PREFIX = "checkin:";

export function MorningCheckIn({ defaultIsOfficeDay, onAnswered }: Props) {
  const today = format(new Date(), "yyyy-MM-dd");
  const storageKey = `${STORAGE_PREFIX}${today}`;

  const [answers, setAnswers] = useState<CheckInAnswers>({});
  const [step, setStep] = useState(0);
  const [dismissed, setDismissed] = useState(false);

  const dow = new Date().getDay();
  const isWeekend = dow === 0 || dow === 6;

  const questions: Question[] = useMemo(() => [
    {
      id: "sleep",
      prompt: "How did you sleep last night?",
      options: [
        { value: "poor", label: "Rough 😩" },
        { value: "okay", label: "Okay 😐" },
        { value: "good", label: "Well 😊" },
      ],
    },
    {
      id: "energy",
      prompt: "How's your energy this morning?",
      options: [
        { value: "low", label: "Low 😴" },
        { value: "okay", label: "Okay 🙂" },
        { value: "great", label: "Great ✨" },
        { value: "overwhelmed", label: "Overwhelmed 🫨" },
      ],
    },
    {
      id: "intent",
      prompt: isWeekend ? "How do you want today to feel?" : "What kind of day do you want?",
      options: isWeekend
        ? [
            { value: "rest", label: "Slow 🌿" },
            { value: "balanced", label: "Social 👫" },
            { value: "active", label: "Adventurous ✨" },
          ]
        : [
            { value: "rest", label: "Restful" },
            { value: "balanced", label: "Balanced" },
            { value: "active", label: "Active" },
          ],
    },
  ], [isWeekend]);

  useEffect(() => {
    try {
      const raw = localStorage.getItem(storageKey);
      if (raw) {
        const saved = JSON.parse(raw) as CheckInAnswers;
        setAnswers(saved);
        onAnswered(saved);
        if (saved.sleep && saved.energy && saved.intent) {
          setDismissed(true);
        }
      }
    } catch {}
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [storageKey]);

  const persist = (next: CheckInAnswers) => {
    try { localStorage.setItem(storageKey, JSON.stringify(next)); } catch {}
    onAnswered(next);
  };

  const pick = (value: string) => {
    const q = questions[step];
    const next = { ...answers, [q.id]: value } as CheckInAnswers;
    setAnswers(next);
    persist(next);
    if (step < questions.length - 1) {
      setStep(step + 1);
    } else {
      setDismissed(true);
    }
  };

  if (dismissed) return null;

  const q = questions[step];
  const current = answers[q.id];

  return (
    <Card className="bg-lavender-light">
      <CardContent className="p-3.5">
        <div className="flex items-center justify-between mb-2.5">
          <div className="flex items-center gap-2">
            <Sparkles className="h-3.5 w-3.5 text-lavender" />
            <span className="text-xs font-medium text-muted-foreground">
              Check-in · {step + 1}/{questions.length}
            </span>
          </div>
          <button
            type="button"
            onClick={() => setDismissed(true)}
            className="text-muted-foreground hover:text-foreground"
            aria-label="Dismiss"
          >
            <X className="h-4 w-4" />
          </button>
        </div>
        <p className="text-sm font-semibold mb-2">{q.prompt}</p>
        <div
          className="grid gap-2"
          style={{ gridTemplateColumns: q.options.length > 3 ? "1fr 1fr" : `repeat(${q.options.length}, minmax(0, 1fr))` }}
        >
          {q.options.map(opt => (
            <Button
              key={opt.value}
              size="sm"
              variant={current === opt.value ? "default" : "outline"}
              onClick={() => pick(opt.value)}
              className="text-xs h-8 px-2 leading-tight"
            >
              {opt.label}
            </Button>
          ))}
        </div>
      </CardContent>
    </Card>
  );
}
