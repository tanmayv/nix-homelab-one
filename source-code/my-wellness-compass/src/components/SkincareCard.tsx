import { useEffect, useMemo, useState } from "react";
import { Check, Sun, Moon, Droplet, ChevronDown, Sparkles } from "lucide-react";
import { motion } from "framer-motion";
import { Card, CardContent } from "@/components/ui/card";
import { cn } from "@/lib/utils";
import { format } from "date-fns";
import { applyOverrides } from "@/lib/customizations";
import { useCustomizations } from "@/hooks/useCustomizations";

export interface SkincareStep {
  id: string;
  label: string;
  detail?: string;
}

// Exported so the Settings customize page can list every possible step.
export function getAllSkincareSteps(): SkincareStep[] {
  return [...buildAM(), ...buildAllPMVariants(), ...buildAllBodyVariants()];
}

function buildAllBodyVariants(): SkincareStep[] {
  return [
    { id: "body-drybrush", label: "Dry brush", detail: "Natural bristle, circular motions upward — before shower" },
    { id: "body-exfoliate", label: "Exfoliating wash", detail: "Lactic Acid 10% / WOW Exfoliating Wash · arms, thighs, back" },
    { id: "body-moisturise", label: "Body moisturise", detail: "Vitamin C body lotion within 3 mins, on damp skin · focus knees, elbows, upper arms" },
  ];
}

// Body exfoliation 3x per week: Mon, Wed, Fri
function isBodyExfoliationDay(dow: number): boolean {
  return dow === 1 || dow === 3 || dow === 5;
}

function buildBody(dow: number): SkincareStep[] {
  if (isBodyExfoliationDay(dow)) {
    return [
      { id: "body-drybrush", label: "Dry brush", detail: "Natural bristle, circular motions upward — before shower" },
      { id: "body-exfoliate", label: "Exfoliating wash", detail: "Lactic Acid 10% / WOW Exfoliating Wash · arms, thighs, back" },
      { id: "body-moisturise", label: "Body moisturise", detail: "Vitamin C lotion within 3 mins on damp skin · knees, elbows, upper arms" },
    ];
  }
  return [
    { id: "body-moisturise", label: "Body moisturise", detail: "After shower on damp skin — consistency > scrubbing" },
  ];
}

function buildAllPMVariants(): SkincareStep[] {
  // Use one canonical PM template (same ids regardless of weekday)
  return [
    { id: "pm-cleanse", label: "Cleanse", detail: "Salicylic wash" },
    { id: "pm-active", label: "Active (rotates by day)", detail: "Niacinamide / AHA-BHA / Retinol / rest" },
    { id: "pm-eye", label: "Eye serum", detail: "Caffeine 5%" },
    { id: "pm-moist", label: "Moisturise", detail: "CeraVe Moisturising Cream" },
    { id: "pm-lip", label: "Lip", detail: "Vaseline" },
  ];
}

// Mon=1 ... Sun=0
function activeForDay(dow: number): { name: string; detail: string; isRest?: boolean } {
  switch (dow) {
    case 1: return { name: "Niacinamide 10%", detail: "Few drops, pat in" };
    case 2: return { name: "AHA/BHA Peel", detail: "10 mins, then rinse" };
    case 3: return { name: "Niacinamide 10%", detail: "Few drops, pat in" };
    case 4: return { name: "AHA/BHA Peel", detail: "10 mins, then rinse" };
    case 5: return { name: "Niacinamide 10%", detail: "Few drops, pat in" };
    case 6: return { name: "Retinol 0.2%", detail: "Pea-size, avoid eyes" };
    default: return { name: "Rest day", detail: "Clay mask + cleanse + moisturise only", isRest: true };
  }
}

function buildAM(): SkincareStep[] {
  return [
    { id: "am-cleanse", label: "Cleanse", detail: "Salicylic 2% wash · 60 sec, rinse" },
    { id: "am-vitc", label: "Vitamin C", detail: "Ascorbyl Glucoside 12% · 2–3 drops" },
    { id: "am-eye", label: "Eye serum", detail: "Caffeine 5% · tap under eyes" },
    { id: "am-moist", label: "Moisturise", detail: "Light gel, thin layer" },
    { id: "am-spf", label: "SPF ⚡", detail: "Oxi-Zinc SPF 50 · generous, always last" },
    { id: "am-lip", label: "Lip balm", detail: "SPF lip balm" },
  ];
}

function buildPM(dow: number): SkincareStep[] {
  const active = activeForDay(dow);
  return [
    { id: "pm-cleanse", label: "Cleanse", detail: "Salicylic wash" },
    {
      id: "pm-active",
      label: active.isRest ? "Active · Rest" : `Active · ${active.name}`,
      detail: active.detail,
    },
    { id: "pm-eye", label: "Eye serum", detail: "Caffeine 5%" },
    { id: "pm-moist", label: "Moisturise", detail: "CeraVe Moisturising Cream" },
    { id: "pm-lip", label: "Lip", detail: "Vaseline" },
  ];
}

export function SkincareCard() {
  const today = format(new Date(), "yyyy-MM-dd");
  const storageKey = `skincare-${today}`;
  const hour = new Date().getHours();
  const dow = new Date().getDay();

  // Active windows: AM 5-12, PM 17-24. Afternoon gap (12-17) collapses AM card.
  const activeWindow: "am" | "pm" | null = hour >= 5 && hour < 12 ? "am" : hour >= 17 ? "pm" : null;
  // In the afternoon gap, show the AM card collapsed so steps can still be ticked off
  const isAfternoonGap = hour >= 12 && hour < 17;
  const [manuallyExpanded, setManuallyExpanded] = useState(false);

  const [done, setDone] = useState<Record<string, boolean>>({});

  useEffect(() => {
    try {
      const raw = localStorage.getItem(storageKey);
      if (raw) setDone(JSON.parse(raw));
    } catch {
      // ignore
    }
  }, [storageKey]);

  const overrides = useCustomizations("skincare");
  const am = useMemo(() => applyOverrides(buildAM(), overrides), [overrides]);
  const pm = useMemo(() => applyOverrides(buildPM(dow), overrides), [dow, overrides]);
  const body = useMemo(() => applyOverrides(buildBody(dow), overrides), [dow, overrides]);

  // Before 5am — not relevant
  if (hour < 5) return null;

  // Afternoon gap: show AM card collapsed
  if (isAfternoonGap && !manuallyExpanded) {
    const amDone = am.filter(s => done[s.id]).length;
    const allDone = amDone === am.length;
    return (
      <Card className="bg-sky-light">
        <CardContent className="p-3">
          <button
            type="button"
            onClick={() => setManuallyExpanded(true)}
            className="w-full flex items-center justify-between gap-2"
          >
            <div className="flex items-center gap-2">
              <Sun className="h-4 w-4 text-sky shrink-0" />
              <span className="text-sm font-semibold">AM Skincare</span>
              <span className={`text-xs tabular-nums ${allDone ? "text-sage font-medium" : "text-muted-foreground"}`}>
                {amDone}/{am.length} {allDone ? "✓" : "done"}
              </span>
            </div>
            <ChevronDown className="h-4 w-4 text-muted-foreground shrink-0" />
          </button>
        </CardContent>
      </Card>
    );
  }

  const activeView = activeWindow ?? "am"; // when manually expanded in afternoon, show AM

  const steps = activeView === "am" ? am : pm;

  const toggle = (id: string) => {
    const next = { ...done, [id]: !done[id] };
    setDone(next);
    localStorage.setItem(storageKey, JSON.stringify(next));
    globalThis.dispatchEvent(new CustomEvent("skincare:changed"));
  };

  const doneCount = steps.filter((s) => done[s.id]).length;
  const bodyDoneCount = body.filter((s) => done[s.id]).length;
  const allStepsDone = doneCount === steps.length && steps.length > 0;
  const Icon = activeView === "am" ? Sun : Moon;
  const title = activeView === "am" ? "AM Skincare" : "PM Skincare";
  const showBody = activeView === "am";
  const isExfoliationDay = isBodyExfoliationDay(dow);
  const canCollapse = isAfternoonGap && manuallyExpanded;

  const renderStep = (s: SkincareStep, idx: number, accent: "sky" | "peach") => {
    const checked = !!done[s.id];
    const dotClass = accent === "sky" ? "bg-sky border-sky" : "bg-peach border-peach";
    return (
      <button
        key={s.id}
        onClick={() => toggle(s.id)}
        className={cn(
          "w-full flex items-start gap-2.5 rounded-lg p-2.5 text-left transition-colors",
          checked ? "bg-background/50" : "bg-background/80 hover:bg-background"
        )}
      >
        <div
          className={cn(
            "mt-0.5 h-4 w-4 rounded-full border-2 flex items-center justify-center shrink-0",
            checked ? dotClass : "border-muted-foreground/40"
          )}
        >
          {checked && <Check className="h-3 w-3 text-background" strokeWidth={3} />}
        </div>
        <div className="flex-1 min-w-0">
          <p className={cn("text-sm font-medium leading-tight", checked && "line-through text-muted-foreground")}>
            <span className="text-muted-foreground mr-1.5 tabular-nums">{idx + 1}.</span>
            {s.label}
          </p>
          {s.detail && <p className="text-[11px] text-muted-foreground mt-0.5">{s.detail}</p>}
        </div>
      </button>
    );
  };

  return (
    <Card className="bg-sky-light">
      <CardContent className="p-4 space-y-4">
        <div>
          <div className="flex items-center justify-between mb-3">
            <div className="flex items-center gap-2">
              <Icon className="h-5 w-5 text-sky" />
              <span className="font-semibold">{title}</span>
            </div>
            <div className="flex items-center gap-2">
              {allStepsDone ? (
                <motion.span
                  initial={{ scale: 0.8, opacity: 0 }}
                  animate={{ scale: 1, opacity: 1 }}
                  transition={{ type: "spring", stiffness: 500, damping: 18 }}
                  className="text-xs text-sage font-medium flex items-center gap-1"
                >
                  <Sparkles className="h-3 w-3" /> Done!
                </motion.span>
              ) : (
                <span className="text-xs text-muted-foreground tabular-nums">{doneCount}/{steps.length}</span>
              )}
              {canCollapse && (
                <button
                  type="button"
                  onClick={() => setManuallyExpanded(false)}
                  className="text-muted-foreground hover:text-foreground"
                  aria-label="Collapse"
                >
                  <ChevronDown className="h-4 w-4 rotate-180" />
                </button>
              )}
            </div>
          </div>

          <div className="space-y-2">
            {steps.map((s, idx) => renderStep(s, idx, "sky"))}
          </div>
        </div>

        {showBody && (
          <div className="pt-3 border-t border-background/60">
            <div className="flex items-center justify-between mb-3">
              <div className="flex items-center gap-2">
                <Droplet className="h-5 w-5 text-peach" />
                <span className="font-semibold">Body care</span>
                <span className="text-[10px] uppercase tracking-wide text-muted-foreground">
                  {isExfoliationDay ? "Exfoliation day" : "Moisturise day"}
                </span>
              </div>
              <span className="text-xs text-muted-foreground tabular-nums">
                {bodyDoneCount}/{body.length}
              </span>
            </div>

            <div className="space-y-2">
              {body.map((s, idx) => renderStep(s, idx, "peach"))}
            </div>
          </div>
        )}
      </CardContent>
    </Card>
  );
}
