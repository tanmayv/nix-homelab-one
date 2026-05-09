import { differenceInDays, addDays } from "date-fns";
import type { Weather } from "./useWeather";

export interface CycleForecast {
  phase: string;
  cycleDay: number;
  energy: string;
  energyLevel: number;
  mood: string;
  tips: string;
  eat: string;
  doActivity: string;
  seeds: string[];
  seedPhase: "follicular" | "luteal";
  nextPeriodDate: Date;
  daysUntilNext: number;
  meals: { breakfast: string; lunch: string; dinner: string; snack: string };
  /** 3 alternative ideas per meal, in case the main `meals` idea isn't doable. */
  mealAlternatives: {
    breakfast: string[];
    lunch: string[];
    dinner: string[];
    snack: string[];
  };
}

const PHASES = [
  {
    name: "Menstrual",
    days: [1, 5],
    energy: "Low & depleted",
    energyLevel: 25,
    mood: "Inward & restorative",
    tips: "Rest, gentle movement, comfort foods",
    eat: "Warm & iron-rich: dal, spinach, beetroot, dark chocolate, soups",
    doActivity: "Rest, light walking, restorative yoga",
    seeds: ["flax", "pumpkin"],
    seedPhase: "follicular" as const,
    meals: {
      breakfast: "Spinach & mushroom omelette with whole-grain toast + dates",
      lunch: "Palak dal + brown rice + boiled egg + beetroot salad",
      dinner: "Methi paratha with curd + warm turmeric milk",
      snack: "Dark chocolate (70%+) with a handful of pumpkin seeds",
    },
    mealAlternatives: {
      breakfast: [
        "Spinach & mushroom omelette with whole-grain toast + dates",
        "Ragi porridge with jaggery, ghee & banana",
        "Besan chilla with beetroot chutney + a boiled egg",
      ],
      lunch: [
        "Palak dal + brown rice + boiled egg + beetroot salad",
        "Rajma + jeera rice + cucumber raita",
        "Veggie khichdi with extra ghee + curd",
      ],
      dinner: [
        "Methi paratha with curd + warm turmeric milk",
        "Mixed-veg soup with paneer toast + chamomile tea",
        "Dal-rice with a side of sautéed spinach + ghee",
      ],
      snack: [
        "Dark chocolate (70%+) with a handful of pumpkin seeds",
        "Warm milk with dates & a pinch of cinnamon",
        "Roasted chana + a few walnuts",
      ],
    },
  },
  {
    name: "Follicular",
    days: [6, 13],
    energy: "Rising",
    energyLevel: 60,
    mood: "Optimistic, creative",
    tips: "Great for new projects, social plans, intense workouts",
    eat: "Fresh & light: sprouts, oranges, curd, eggs, paneer",
    doActivity: "Strength training, cardio, try something new",
    seeds: ["flax", "pumpkin"],
    seedPhase: "follicular" as const,
    meals: {
      breakfast: "Veggie scramble (egg + bell peppers + onion) on sourdough + orange",
      lunch: "Sprouts & paneer salad bowl with lemon-flax dressing",
      dinner: "Stir-fried tofu/paneer + broccoli + quinoa",
      snack: "Greek yoghurt with berries + flax seeds",
    },
    mealAlternatives: {
      breakfast: [
        "Veggie scramble (egg + bell peppers + onion) on sourdough + orange",
        "Greek yoghurt parfait with fruit, oats & flax",
        "Paneer-bhurji wrap with a side of orange",
      ],
      lunch: [
        "Sprouts & paneer salad bowl with lemon-flax dressing",
        "Chickpea & veggie quinoa bowl with tahini",
        "Egg & avocado sandwich with side salad",
      ],
      dinner: [
        "Stir-fried tofu/paneer + broccoli + quinoa",
        "Grilled fish/paneer with sautéed greens & rice",
        "Veggie stir-fry with eggs over brown rice",
      ],
      snack: [
        "Greek yoghurt with berries + flax seeds",
        "Apple slices with peanut butter",
        "Boiled egg + a handful of sprouts chaat",
      ],
    },
  },
  {
    name: "Ovulation",
    days: [14, 16],
    energy: "Peak",
    energyLevel: 95,
    mood: "Confident, social",
    tips: "Best energy, high productivity window",
    eat: "Berries, quinoa, raw veggies, lots of water",
    doActivity: "High-intensity workouts, dance, step out & socialise",
    seeds: ["sesame", "sunflower"],
    seedPhase: "luteal" as const,
    meals: {
      breakfast: "Berry-banana smoothie bowl with sunflower seeds + boiled egg on side",
      lunch: "Quinoa Buddha bowl: chickpeas, raw veg, avocado, tahini drizzle",
      dinner: "Egg bhurji with multigrain roti + cucumber raita",
      snack: "Hummus with carrot/cucumber sticks + sesame crackers",
    },
    mealAlternatives: {
      breakfast: [
        "Berry-banana smoothie bowl with sunflower seeds + boiled egg on side",
        "Avocado toast with poached eggs + orange juice",
        "Overnight oats with berries, sunflower seeds & curd",
      ],
      lunch: [
        "Quinoa Buddha bowl: chickpeas, raw veg, avocado, tahini drizzle",
        "Grilled chicken/paneer salad with lots of raw veg",
        "Rajma-rice with a big cucumber-tomato kachumber",
      ],
      dinner: [
        "Egg bhurji with multigrain roti + cucumber raita",
        "Tandoori paneer/chicken with sautéed veg",
        "Veggie stir-fry over quinoa with sesame seeds",
      ],
      snack: [
        "Hummus with carrot/cucumber sticks + sesame crackers",
        "Fruit salad with a sprinkle of sunflower seeds",
        "Sprouts chaat with lemon & onion",
      ],
    },
  },
  {
    name: "Early Luteal",
    days: [17, 22],
    energy: "Steady",
    energyLevel: 55,
    mood: "Grounded & focused",
    tips: "Wrap up tasks, prep for slower days",
    eat: "Bananas, sweet potato, dark chocolate, nuts",
    doActivity: "Pilates, light yoga, longer walks",
    seeds: ["sesame", "sunflower"],
    seedPhase: "luteal" as const,
    meals: {
      breakfast: "Sweet potato & spinach frittata + banana",
      lunch: "Rajma + jeera rice + boiled egg + green salad",
      dinner: "Roasted veggie bowl with paneer + tahini-sesame sauce",
      snack: "Banana with almond butter + a square of dark chocolate",
    },
    mealAlternatives: {
      breakfast: [
        "Sweet potato & spinach frittata + banana",
        "Peanut butter & banana toast + a boiled egg",
        "Oats with milk, banana & a few almonds",
      ],
      lunch: [
        "Rajma + jeera rice + boiled egg + green salad",
        "Sweet potato & chickpea bowl with tahini",
        "Dal-rice with sautéed spinach & a boiled egg",
      ],
      dinner: [
        "Roasted veggie bowl with paneer + tahini-sesame sauce",
        "Khichdi with ghee + curd + roasted veggies",
        "Veggie soup + grilled paneer/cheese toast",
      ],
      snack: [
        "Banana with almond butter + a square of dark chocolate",
        "Roasted makhana with a few cashews",
        "Curd with sesame seeds & a drizzle of honey",
      ],
    },
  },
  {
    name: "Late Luteal",
    days: [23, 35],
    energy: "Drained & sensitive",
    energyLevel: 30,
    mood: "Irritable, raw, tender",
    tips: "Self-care, lighter schedule, save big decisions for later",
    eat: "Oats, rice, sweet potato, banana, curd; skip sugar; herbal tea",
    doActivity: "Stretching, gentle yoga, journaling, early sleep",
    seeds: ["sesame", "sunflower"],
    seedPhase: "luteal" as const,
    meals: {
      breakfast: "Oats porridge with banana, sesame seeds & warm milk + soft-boiled egg",
      lunch: "Khichdi (moong dal + rice) with ghee + curd + steamed veggies",
      dinner: "Veggie & paneer soup with whole-grain bread; chamomile tea",
      snack: "Roasted makhana + a handful of walnuts",
    },
    mealAlternatives: {
      breakfast: [
        "Oats porridge with banana, sesame seeds & warm milk + soft-boiled egg",
        "Ragi dosa with coconut chutney + a boiled egg",
        "Sweet potato mash with ghee, banana & cinnamon",
      ],
      lunch: [
        "Khichdi (moong dal + rice) with ghee + curd + steamed veggies",
        "Dal-rice with sautéed pumpkin/sweet potato",
        "Curd-rice with tempered curry leaves + boiled egg",
      ],
      dinner: [
        "Veggie & paneer soup with whole-grain bread; chamomile tea",
        "Rava upma with veggies + warm milk",
        "Moong dal cheela with curd + fennel-cardamom water (caffeine-free)",
      ],
      snack: [
        "Roasted makhana + a handful of walnuts",
        "Warm milk with dates & a pinch of nutmeg",
        "Banana with almond butter (skip refined sugar)",
      ],
    },
  },
];

interface ContextOpts {
  weather?: Weather | null;
  isOfficeDay?: boolean;
  checkIn?: {
    workMode?: "office" | "home" | "out";
    energy?: "low" | "okay" | "great" | "overwhelmed";
    intent?: "rest" | "balanced" | "active";
  };
  /**
   * If true and the predicted next-period date has arrived, the forecast
   * stays in the late-luteal phase instead of silently rolling into a new
   * cycle. Used while we're waiting for the user to confirm their period.
   */
  awaitingPeriodConfirmation?: boolean;
}

export function getCycleForecast(
  lastPeriodStart: string | null,
  cycleLength: number = 28,
  ctx: ContextOpts = {}
): CycleForecast | null {
  if (!lastPeriodStart) return null;

  const start = new Date(lastPeriodStart);
  const today = new Date();
  const daysSinceStart = differenceInDays(today, start) + 1;
  // If we're past the predicted next period and haven't confirmed it started,
  // freeze cycleDay at the end of the current cycle so we don't show day-1
  // menstrual recommendations on a day the user may not actually be bleeding.
  const rawCycleDay = ((daysSinceStart - 1) % cycleLength) + 1;
  const isOverdue = daysSinceStart > cycleLength;
  const cycleDay =
    ctx.awaitingPeriodConfirmation && isOverdue ? cycleLength : rawCycleDay;

  const phase = PHASES.find(p => cycleDay >= p.days[0] && cycleDay <= p.days[1]) ?? PHASES[PHASES.length - 1];
  const nextPeriodDate = addDays(start, cycleLength);
  const daysUntilNext = differenceInDays(nextPeriodDate, today);

  // Layer weather + work-mode adaptations on top of base phase
  let doActivity = phase.doActivity;
  let eat = phase.eat;
  let tips = phase.tips;
  const { weather, isOfficeDay } = ctx;

  if (weather?.isRainy) {
    doActivity = phase.name === "Ovulation" || phase.name === "Follicular"
      ? "Indoor cardio, dance workout, or yoga — it's raining outside"
      : "Cosy indoor stretching, journaling — let the rain set the mood";
  } else if (weather?.isHot) {
    doActivity = `${doActivity} — keep it indoors midday, ${Math.round(weather.tempC)}°C is a lot`;
    eat = `${eat}. Add cooling foods: cucumber, coconut water, buttermilk`;
  } else if (weather?.isCold) {
    eat = `${eat}. Warm options: soups, daytime ginger tea, cooked grains (skip caffeine after 5pm)`;
  } else if (weather?.isPleasant) {
    doActivity = `${doActivity} — perfect ${Math.round(weather.tempC)}°C, take it outside`;
  }

  if (isOfficeDay) {
    if (phase.name === "Late Luteal" || phase.name === "Menstrual") {
      tips = `${tips}. Office day — keep snacks handy, take quiet breaks`;
    } else if (phase.name === "Ovulation") {
      tips = `${tips}. Great office day for meetings & pitches ✨`;
    }
  } else {
    if (phase.name === "Menstrual" || phase.name === "Late Luteal") {
      tips = `${tips}. WFH day — perfect to rest between calls`;
    }
  }

  return {
    phase: phase.name,
    cycleDay,
    energy: phase.energy,
    energyLevel: phase.energyLevel,
    mood: phase.mood,
    tips,
    eat,
    doActivity,
    seeds: phase.seeds,
    seedPhase: phase.seedPhase,
    nextPeriodDate,
    daysUntilNext,
    meals: phase.meals,
    mealAlternatives: phase.mealAlternatives,
  };
}
