// Shared supplement schedule + storage helpers.
// Used by both SupplementsCard (to render & toggle) and the meal-suggestion
// engine (to nudge the user to take any supplement they haven't yet ticked off
// alongside their next meal).

import type { CycleForecast } from "@/hooks/useCycleForecast";
import { format } from "date-fns";

export interface Supplement {
  id: string;
  label: string;
  detail: string;
  /** Which meal this supplement pairs best with. */
  pairsWith?: "breakfast" | "lunch" | "snack" | "dinner" | "evening";
  /** Short absorption tip — what to take it *with* (or avoid) for best uptake. */
  absorbWith?: string;
}

const STORAGE_PREFIX = "supplements-";

export function getSupplementsStorageKey(date: Date = new Date()): string {
  return `${STORAGE_PREFIX}${format(date, "yyyy-MM-dd")}`;
}

export function loadTakenSupplements(date: Date = new Date()): Record<string, boolean> {
  try {
    const raw = localStorage.getItem(getSupplementsStorageKey(date));
    if (raw) return JSON.parse(raw);
  } catch {
    // ignore
  }
  return {};
}

// ===== Daily produce rotation =====
// Cycles a different fruit + veggie pick each day so the recommendation never
// feels repetitive. Tagged by cycle phase where it actually helps.
type ProducePick = {
  label: string;
  detail: string;
  // Optional phase the pick is *especially* good for. Untagged = always-good.
  phase?: "Menstrual" | "Follicular" | "Ovulation" | "Luteal" | "Late Luteal";
};

const FRUITS: ProducePick[] = [
  { label: "🍌 Banana + a few walnuts", detail: "Potassium + magnesium — eases bloating & cramps", phase: "Menstrual" },
  { label: "🍎 Apple with skin", detail: "Pectin fiber feeds gut bacteria — good gut day", phase: "Follicular" },
  { label: "🍓 A bowl of strawberries", detail: "Vitamin C boosts iron absorption from greens", phase: "Menstrual" },
  { label: "🍊 1 orange or kinnow", detail: "Bright burst of C — pair with iron-rich lunch" },
  { label: "🥭 ½ ripe mango", detail: "Vitamin A + natural sugars — gentle energy lift" },
  { label: "🍇 A small bunch of grapes", detail: "Resveratrol + hydration — easy afternoon snack" },
  { label: "🍐 1 pear", detail: "Soft fiber, easy on a sensitive stomach", phase: "Late Luteal" },
  { label: "🥝 1–2 kiwis", detail: "More C than an orange + helps overnight digestion" },
  { label: "🫐 Handful of blueberries", detail: "Antioxidants for skin & focus", phase: "Ovulation" },
  { label: "🍉 A wedge of watermelon", detail: "Hydrating + lycopene — perfect on hot days" },
  { label: "🍑 1 peach or plum", detail: "Beta-carotene + fiber — light & sweet" },
  { label: "🍍 2 rings of pineapple", detail: "Bromelain helps with bloating", phase: "Late Luteal" },
  { label: "🥥 Tender coconut water + malai", detail: "Electrolytes + healthy fat — natural rehydration" },
  { label: "🍈 Slice of papaya", detail: "Eases digestion + skin-friendly enzymes" },
  { label: "🍒 Handful of pomegranate seeds", detail: "Iron + polyphenols — great with curd", phase: "Menstrual" },
];

const VEGGIES: ProducePick[] = [
  { label: "🥬 Cooked palak (spinach)", detail: "Iron + folate — sauté with garlic & a squeeze of lemon", phase: "Menstrual" },
  { label: "🥦 Broccoli, lightly steamed", detail: "Sulforaphane supports estrogen detox", phase: "Late Luteal" },
  { label: "🥕 2 raw carrots / carrot sticks", detail: "Beta-carotene + fiber, supports hormone balance" },
  { label: "🍅 Tomato + cucumber salad", detail: "Hydrating + lycopene — squeeze lime, sprinkle salt" },
  { label: "🫑 Stuffed capsicum or stir-fry", detail: "Vitamin C + colour variety on the plate" },
  { label: "🍠 Half a sweet potato", detail: "Steady carbs + B6 — calming for PMS week", phase: "Late Luteal" },
  { label: "🥒 Cucumber raita", detail: "Cooling + probiotics from curd" },
  { label: "🌶️ Stir-fried beans / bhindi", detail: "Magnesium + fiber — easy weeknight side" },
  { label: "🥗 Mixed sprouts chaat", detail: "Plant protein + zinc + fiber in one bowl", phase: "Follicular" },
  { label: "🍆 Baingan bharta", detail: "Antioxidants + fiber, mash with onion & coriander" },
  { label: "🌽 Steamed corn with lime & chilli", detail: "Fiber + folate — light evening snack" },
  { label: "🧄 Garlic-sautéed methi (fenugreek)", detail: "Iron + helps stabilise blood sugar", phase: "Late Luteal" },
  { label: "🥬 Lauki / bottle gourd sabzi", detail: "Light, hydrating, super gentle on digestion" },
  { label: "🫛 Matar (peas) + paneer", detail: "Plant protein + calcium combo" },
  { label: "🥬 Beetroot raita or salad", detail: "Boosts iron + nitrates for circulation", phase: "Menstrual" },
];

/** Pick today's produce: prefer phase-tagged options when one matches, else rotate by date. */
function pickDailyProduce(list: ProducePick[], phase: string | undefined, dayOfYear: number): ProducePick {
  const matches = phase ? list.filter((p) => p.phase === phase) : [];
  if (matches.length > 0) return matches[dayOfYear % matches.length];
  // Untagged general rotation — skip phase-tagged ones to keep variety
  const general = list.filter((p) => !p.phase);
  const pool = general.length > 0 ? general : list;
  return pool[dayOfYear % pool.length];
}

function getDayOfYear(d: Date = new Date()): number {
  const start = new Date(d.getFullYear(), 0, 0);
  return Math.floor((d.getTime() - start.getTime()) / 86400000);
}

function extractWords(text: string): string[] {
  return text.toLowerCase().replace(/[^\w\s]/g, " ").split(/\s+/).filter((w) => w.length >= 5);
}

function fruitAlreadyLogged(fruitLabel: string, descriptions: string[]): boolean {
  if (descriptions.length === 0) return false;
  const fruitWords = extractWords(fruitLabel);
  const combined = descriptions.join(" ").toLowerCase();
  return fruitWords.some((w) => combined.includes(w));
}

/** Build today's recommended supplements + produce based on cycle phase + day. */
export function buildSupplements(forecast: CycleForecast | null, hour: number, loggedDescriptions: string[] = []): Supplement[] {
  const list: Supplement[] = [];
  const dayOfYear = getDayOfYear();
  const phase = forecast?.phase;

  if (forecast?.seeds?.length) {
    const isFollicular = forecast.seedPhase === "follicular";
    list.push({
      id: isFollicular ? "seeds-follicular" : "seeds-luteal",
      label: `${forecast.seeds.join(" + ")} seeds (1 tbsp each)`,
      detail: `${isFollicular ? "Follicular" : "Luteal"} phase — supports hormone balance`,
      pairsWith: "breakfast",
      absorbWith: "Grind fresh • mix into curd, oats or smoothie",
    });
  }

  // Vitamin D — Sundays only (weekly dose)
  if (new Date().getDay() === 0) {
    list.push({
      id: "vit-d",
      label: "Vitamin D (weekly)",
      detail: hour < 14 ? "Take with breakfast or lunch (fat-soluble)" : "Take with your next fatty meal",
      pairsWith: hour < 11 ? "breakfast" : "lunch",
      absorbWith: "With healthy fat (ghee, nuts, eggs, paneer)",
    });
  }

  list.push({
    id: "vit-b",
    label: "Vitamin B complex",
    detail: "Take with lunch — boosts afternoon energy",
    pairsWith: "lunch",
    absorbWith: "With food • avoid coffee/tea within 1 hr",
  });

  list.push({
    id: "omega",
    label: "Omega-3",
    detail: "Take with dinner — better absorbed with evening meal",
    pairsWith: "dinner",
    absorbWith: "With a fat-containing meal",
  });

  if (forecast?.phase?.includes("Late Luteal") || forecast?.phase === "Menstrual") {
    list.push({
      id: "magnesium",
      label: "Magnesium",
      detail: "Evening — eases cramps & supports sleep",
      pairsWith: "evening",
      absorbWith: "On its own • 2 hrs after calcium / iron",
    });
  }

  // ===== Daily produce — fruit (with breakfast/snack) + veggie (with lunch/dinner) =====
  const fruit = pickDailyProduce(FRUITS, phase, dayOfYear);
  if (!fruitAlreadyLogged(fruit.label, loggedDescriptions)) {
    list.push({
      id: "fruit-today",
      label: `Fruit today: ${fruit.label}`,
      detail: fruit.detail,
      pairsWith: hour < 11 ? "breakfast" : "snack",
      absorbWith: "Whole fruit • skin on where possible",
    });
  }

  const veggie = pickDailyProduce(VEGGIES, phase, dayOfYear + 3); // +3 offset so fruit & veggie don't sync
  list.push({
    id: "veggie-today",
    label: `Veggie today: ${veggie.label}`,
    detail: veggie.detail,
    pairsWith: hour < 15 ? "lunch" : "dinner",
    absorbWith: "Add a drizzle of fat (ghee/olive oil) for fat-soluble vitamins",
  });

  return list;
}

/** All possible supplement ids — used by Settings to let user toggle/edit each one. */
export function getAllSupplements(): Supplement[] {
  return [
    { id: "seeds-follicular", label: "Flax + Pumpkin seeds (1 tbsp each)", detail: "Follicular phase — supports hormone balance", pairsWith: "breakfast", absorbWith: "Grind fresh • mix into curd, oats or smoothie" },
    { id: "seeds-luteal", label: "Sesame + Sunflower seeds (1 tbsp each)", detail: "Luteal phase — supports hormone balance", pairsWith: "breakfast", absorbWith: "Grind fresh • mix into curd, oats or smoothie" },
    { id: "vit-d", label: "Vitamin D (weekly, Sundays)", detail: "Take with breakfast or lunch (fat-soluble)", pairsWith: "breakfast", absorbWith: "With healthy fat (ghee, nuts, eggs, paneer)" },
    { id: "vit-b", label: "Vitamin B complex", detail: "Take with lunch — boosts afternoon energy", pairsWith: "lunch", absorbWith: "With food • avoid coffee/tea within 1 hr" },
    { id: "omega", label: "Omega-3", detail: "Take with dinner — better absorbed with evening meal", pairsWith: "dinner", absorbWith: "With a fat-containing meal" },
    { id: "magnesium", label: "Magnesium", detail: "Evening — soothes the body & supports sleep (week 4 / period)", pairsWith: "evening", absorbWith: "On its own • 2 hrs after calcium / iron" },
    { id: "fruit-today", label: "Daily fruit pick", detail: "Rotates each day — phase- & season-aware", pairsWith: "breakfast", absorbWith: "Whole fruit • skin on where possible" },
    { id: "veggie-today", label: "Daily veggie pick", detail: "Rotates each day — phase- & season-aware", pairsWith: "lunch", absorbWith: "Add a drizzle of fat for fat-soluble vitamins" },
  ];
}
