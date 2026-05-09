// Mifflin-St Jeor BMR + activity multipliers → daily macro targets
export interface BodyMetrics {
  height_cm?: number | null;
  weight_kg?: number | null;
  age?: number | null;
  activity_level?: string | null;
}

export interface NutritionTargets {
  calories: number;
  protein: number; // g
  carbs: number;   // g
  fiber: number;   // g
  sugar: number;   // g (max)
}

const ACTIVITY: Record<string, number> = {
  sedentary: 1.2,
  light: 1.375,
  moderate: 1.55,
  active: 1.725,
};

const DEFAULTS: NutritionTargets = {
  calories: 1750,
  protein: 50,
  carbs: 220,
  fiber: 25,
  sugar: 50,
};

// Female formula (this app's user is 31F)
export function calculateTargets(m: BodyMetrics): NutritionTargets {
  const { height_cm, weight_kg, age, activity_level } = m;
  if (!height_cm || !weight_kg || !age) return DEFAULTS;

  const bmr = 10 * weight_kg + 6.25 * height_cm - 5 * age - 161;
  const calories = Math.round(bmr * (ACTIVITY[activity_level ?? "sedentary"] ?? 1.2));

  return {
    calories,
    protein: Math.round(weight_kg * 0.8),
    carbs: Math.round((calories * 0.5) / 4),
    fiber: Math.round((calories / 1000) * 14),
    sugar: Math.round((calories * 0.1) / 4), // WHO max
  };
}
