import { useMemo, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Switch } from "@/components/ui/switch";
import { ChevronDown, RotateCcw, Sliders } from "lucide-react";
import { cn } from "@/lib/utils";
import {
  type Domain,
  type Customizable,
  loadOverrides,
  setOverride,
  resetOverride,
  resetDomain,
} from "@/lib/customizations";
import { useCustomizations } from "@/hooks/useCustomizations";
import { getAllSkincareSteps } from "@/components/SkincareCard";
import { getAllSupplements } from "@/components/SupplementsCard";
import { getAllPossibleTasks } from "@/lib/todoSuggestions";
import { WEEK_RHYTHMS } from "@/lib/cycleWeek";

interface SectionProps {
  domain: Domain;
  title: string;
  items: Customizable[];
}

function CustomizeSection({ domain, title, items }: SectionProps) {
  const overrides = useCustomizations(domain);
  const [open, setOpen] = useState(false);
  const editedCount = items.filter((i) => overrides[i.id]).length;

  return (
    <Card>
      <button
        type="button"
        onClick={() => setOpen((v) => !v)}
        className="w-full flex items-center justify-between p-4 text-left"
      >
        <div>
          <p className="text-sm font-semibold">{title}</p>
          <p className="text-[11px] text-muted-foreground">
            {editedCount > 0 ? `${editedCount} customized` : "Toggle off or rename items"}
          </p>
        </div>
        <ChevronDown className={cn("h-4 w-4 transition-transform", open && "rotate-180")} />
      </button>
      {open && (
        <CardContent className="pt-0 space-y-3">
          {editedCount > 0 && (
            <button
              type="button"
              onClick={() => resetDomain(domain)}
              className="flex items-center gap-1 text-[11px] text-muted-foreground hover:text-foreground"
            >
              <RotateCcw className="h-3 w-3" /> Reset all in this section
            </button>
          )}
          <div className="space-y-3">
            {items.map((item) => (
              <ItemEditor key={item.id} domain={domain} item={item} />
            ))}
          </div>
        </CardContent>
      )}
    </Card>
  );
}

function ItemEditor({ domain, item }: { domain: Domain; item: Customizable }) {
  const overrides = useCustomizations(domain);
  const o = overrides[item.id];
  const enabled = !o?.hidden;
  const [expanded, setExpanded] = useState(false);
  const [labelDraft, setLabelDraft] = useState(o?.label ?? item.label);
  const [detailDraft, setDetailDraft] = useState(o?.detail ?? item.detail ?? "");
  const isEdited = !!o;

  const save = () => {
    const labelChanged = labelDraft.trim() !== item.label;
    const detailChanged = detailDraft.trim() !== (item.detail ?? "");
    setOverride(domain, item.id, {
      label: labelChanged ? labelDraft.trim() : undefined,
      detail: detailChanged ? detailDraft.trim() : undefined,
    });
    setExpanded(false);
  };

  return (
    <div className="rounded-lg border border-border/60 p-3 space-y-2">
      <div className="flex items-start justify-between gap-3">
        <div className="flex-1 min-w-0">
          <p className={cn("text-sm font-medium leading-tight", !enabled && "text-muted-foreground line-through")}>
            {o?.label ?? item.label}
          </p>
          {(o?.detail ?? item.detail) && (
            <p className="text-[11px] text-muted-foreground mt-0.5">
              {o?.detail ?? item.detail}
            </p>
          )}
        </div>
        <Switch
          checked={enabled}
          onCheckedChange={(checked) => setOverride(domain, item.id, { hidden: !checked })}
        />
      </div>
      <div className="flex items-center gap-2">
        <button
          type="button"
          onClick={() => setExpanded((v) => !v)}
          className="text-[11px] text-muted-foreground hover:text-foreground"
        >
          {expanded ? "Cancel" : "Edit text"}
        </button>
        {isEdited && (
          <button
            type="button"
            onClick={() => {
              resetOverride(domain, item.id);
              setLabelDraft(item.label);
              setDetailDraft(item.detail ?? "");
              setExpanded(false);
            }}
            className="text-[11px] text-muted-foreground hover:text-foreground flex items-center gap-1"
          >
            <RotateCcw className="h-3 w-3" /> Reset
          </button>
        )}
      </div>
      {expanded && (
        <div className="space-y-2 pt-1">
          <div>
            <label className="text-[10px] uppercase tracking-wide text-muted-foreground">Label</label>
            <Input
              value={labelDraft}
              onChange={(e) => setLabelDraft(e.target.value)}
              className="h-8 text-sm"
            />
          </div>
          <div>
            <label className="text-[10px] uppercase tracking-wide text-muted-foreground">Detail</label>
            <Input
              value={detailDraft}
              onChange={(e) => setDetailDraft(e.target.value)}
              className="h-8 text-sm"
            />
          </div>
          <Button size="sm" className="h-8" onClick={save}>Save</Button>
        </div>
      )}
    </div>
  );
}

export function CustomizePanel() {
  const skincareItems = useMemo<Customizable[]>(() => getAllSkincareSteps(), []);
  const supplementItems = useMemo<Customizable[]>(() => getAllSupplements(), []);
  const todoItems = useMemo<Customizable[]>(() => getAllPossibleTasks(), []);
  const rhythmItems = useMemo<Customizable[]>(() => {
    const out: Customizable[] = [];
    for (const w of [1, 2, 3, 4] as const) {
      const r = WEEK_RHYTHMS[w];
      out.push({ id: `w${w}-morning`, label: `${r.label} · Morning`, detail: r.morning });
      out.push({ id: `w${w}-midday`, label: `${r.label} · Midday`, detail: r.midday });
      out.push({ id: `w${w}-evening`, label: `${r.label} · Evening`, detail: r.evening });
      out.push({ id: `w${w}-work`, label: `${r.label} · Work note`, detail: r.workNote });
    }
    return out;
  }, []);

  return (
    <div className="space-y-3">
      <h2 className="text-base font-semibold flex items-center gap-2">
        <Sliders className="h-4 w-4" /> Customize
      </h2>
      <p className="text-xs text-muted-foreground">
        Toggle items off to hide them, or rename their text to fit your routine. Stored on this device.
      </p>
      <CustomizeSection domain="skincare" title="Skincare steps" items={skincareItems} />
      <CustomizeSection domain="supplements" title="Supplements" items={supplementItems} />
      <CustomizeSection domain="todo" title="To-do suggestions" items={todoItems} />
      <CustomizeSection domain="rhythm" title="Cycle week guidance" items={rhythmItems} />
    </div>
  );
}
