import { useState } from "react";
import * as api from "@/lib/apiClient";
import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { Input } from "@/components/ui/input";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger } from "@/components/ui/dialog";
import { useToast } from "@/hooks/use-toast";
import { format } from "date-fns";
import { Plus, Sparkles, AlertCircle } from "lucide-react";
import { lookupLocalFood } from "@/lib/foodDatabase";

const ALL_MEAL_TYPES = ["breakfast", "lunch", "dinner", "snack"] as const;
type MealType = (typeof ALL_MEAL_TYPES)[number];

const FOOD_CACHE_KEY = "meal_estimate_cache";
function getCacheKey(desc: string, mealType: string) {
  return `${mealType}:${desc.trim().toLowerCase()}`;
}
function loadFoodCache(): Record<string, any> {
  try { return JSON.parse(localStorage.getItem(FOOD_CACHE_KEY) || "{}"); }
  catch { return {}; }
}
function saveFoodCache(cache: Record<string, any>) {
  const entries = Object.entries(cache);
  const trimmed = entries.length > 100 ? Object.fromEntries(entries.slice(-100)) : cache;
  localStorage.setItem(FOOD_CACHE_KEY, JSON.stringify(trimmed));
}

interface AddMealDialogProps {
  onAdded: () => void;
  loggedMealTypes?: string[];
}

export function AddMealDialog({ onAdded, loggedMealTypes = [] }: AddMealDialogProps) {
  const { toast } = useToast();
  const [open, setOpen] = useState(false);

  const availableTypes = ALL_MEAL_TYPES.filter(t => t === "snack" || !loggedMealTypes.includes(t));

  const [mealType, setMealType] = useState<MealType>(() => {
    const h = new Date().getHours();
    const timeBased: MealType = h < 10 ? "breakfast" : h < 15 ? "lunch" : h < 19 ? "snack" : "dinner";
    return (availableTypes as readonly string[]).includes(timeBased) ? timeBased : (availableTypes[0] ?? "snack");
  });
  const [desc, setDesc] = useState("");
  const [calories, setCalories] = useState("");
  const [protein, setProtein] = useState("");
  const [carbs, setCarbs] = useState("");
  const [fiber, setFiber] = useState("");
  const [sugar, setSugar] = useState("");
  const today = format(new Date(), "yyyy-MM-dd");

  const reset = () => {
    setDesc(""); setCalories(""); setProtein(""); setCarbs(""); setFiber(""); setSugar("");
  };

  const hasEstimate = calories !== "" && Number(calories) > 0;

  const save = async () => {
    if (!desc.trim() || !hasEstimate) return;
    try {
      await api.addMeal({
        log_date: today,
        meal_type: mealType,
        description: desc,
        calories: calories ? Number(calories) : null,
        protein_g: protein ? Number(protein) : null,
        carbs_g: carbs ? Number(carbs) : null,
        fiber_g: fiber ? Number(fiber) : null,
        sugar_g: sugar ? Number(sugar) : null,
      });
      toast({ title: "Meal added!" });
      reset();
      setOpen(false);
      onAdded();
    } catch (e) {
      console.error("Meal insert failed:", e);
      toast({ title: "Couldn't save meal", variant: "destructive" });
    }
  };

  const applyAnalysis = (data: any) => {
    if (!data) return;
    if (data.description && !desc.trim()) setDesc(data.description);
    setCalories(String(Math.round(Number(data.calories) || 0)));
    setProtein(String(Math.round(Number(data.protein) || 0)));
    setCarbs(String(Math.round(Number(data.carbs) || 0)));
    setFiber(String(Math.round(Number(data.fiber) || 0)));
    setSugar(String(Math.round(Number(data.sugar) || 0)));
  };

  const estimateFromText = () => {
    if (!desc.trim()) {
      toast({ title: "Type what you ate first", variant: "destructive" });
      return;
    }

    // 1. Local food database (instant, no network)
    const localResult = lookupLocalFood(desc);
    if (localResult) {
      applyAnalysis(localResult);
      toast({ title: "Estimated!", description: "From local data — review and save." });
      return;
    }

    // 2. localStorage cache (previously estimated meals)
    const cache = loadFoodCache();
    const cacheKey = getCacheKey(desc, mealType);
    if (cache[cacheKey]) {
      applyAnalysis(cache[cacheKey]);
      toast({ title: "Estimated!", description: "From saved data — review and save." });
      return;
    }

    toast({ title: "Not found", description: "Enter nutrition values manually.", variant: "destructive" });
  };

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button size="sm" variant="ghost" className="h-8 w-8 p-0">
          <Plus className="h-4 w-4" />
        </Button>
      </DialogTrigger>
      <DialogContent className="max-w-md">
        <DialogHeader>
          <DialogTitle>Add Meal</DialogTitle>
        </DialogHeader>
        <div className="space-y-3">
          <div className="flex gap-2">
            {availableTypes.map(t => (
              <Button
                key={t}
                size="sm"
                variant={mealType === t ? "default" : "outline"}
                onClick={() => setMealType(t)}
                className="flex-1 text-xs capitalize"
              >
                {t}
              </Button>
            ))}
          </div>

          <Textarea
            placeholder="What did you eat? e.g. 2 chapati and dal"
            value={desc}
            onChange={e => setDesc(e.target.value)}
            className="min-h-[60px]"
          />

          <Button
            className="w-full"
            variant={hasEstimate ? "outline" : "default"}
            onClick={estimateFromText}
            disabled={!desc.trim()}
          >
            <Sparkles className="h-4 w-4 mr-2" />
            {hasEstimate ? "Re-estimate" : "Estimate"}
          </Button>

          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="text-xs text-muted-foreground">Calories</label>
              <Input type="number" value={calories} onChange={e => setCalories(e.target.value)} placeholder="—" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground">Protein (g)</label>
              <Input type="number" value={protein} onChange={e => setProtein(e.target.value)} placeholder="—" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground">Carbs (g)</label>
              <Input type="number" value={carbs} onChange={e => setCarbs(e.target.value)} placeholder="—" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground">Fiber (g)</label>
              <Input type="number" value={fiber} onChange={e => setFiber(e.target.value)} placeholder="—" />
            </div>
            <div className="col-span-2">
              <label className="text-xs text-muted-foreground">Sugar (g)</label>
              <Input type="number" value={sugar} onChange={e => setSugar(e.target.value)} placeholder="—" />
            </div>
          </div>

          {!hasEstimate && desc.trim() && (
            <p className="flex items-center gap-1.5 text-xs text-muted-foreground">
              <AlertCircle className="h-3.5 w-3.5 text-peach shrink-0" />
              Tap <strong>Estimate</strong> or fill in Calories to save
            </p>
          )}

          <Button onClick={save} className="w-full" disabled={!desc.trim() || !hasEstimate}>
            Save Meal
          </Button>
        </div>
      </DialogContent>
    </Dialog>
  );
}
