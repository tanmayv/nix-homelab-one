import type { Weather } from "@/hooks/useWeather";
import { differenceInDays } from "date-fns";

export interface CheckIn {
  workMode?: "office" | "home" | "out";
  energy?: "low" | "okay" | "great" | "overwhelmed";
  intent?: "rest" | "balanced" | "active";
}

export type TaskCategory = "wellness" | "office" | "workout" | "personal" | "supplements" | "selfcare";

export interface SuggestedTask {
  id: string;
  label: string;
  detail: string;
  category: TaskCategory;
  isSupplement?: boolean;
  contextIcon?: "weather" | "office";
  /** Hour window [startHour, endHour) during which this task should appear. */
  window?: [number, number];
}

interface Args {
  waterGlasses: number;
  waterGoal: number;
  bedtime?: string;
  weather?: Weather | null;
  isOfficeDay?: boolean;
  checkIn?: CheckIn;
  lastSalonVisit?: string | null;
  salonIntervalDays?: number;
  /** Mindfulness minutes logged today (from the home Mindfulness card). */
  mindfulnessMinutes?: number;
  /** Count of supplements still untaken (from the home Supplements card). */
  untakenSupplementsCount?: number;
}

function parseBedtimeHour(bedtime?: string): number {
  if (!bedtime) return 23;
  const [h, m] = bedtime.split(":").map(Number);
  return (h ?? 23) + (m ?? 0) / 60;
}

export function buildSuggestedTasks({
  waterGlasses,
  waterGoal,
  bedtime,
  weather,
  isOfficeDay,
  checkIn,
  lastSalonVisit,
  salonIntervalDays = 25,
  mindfulnessMinutes = 0,
  untakenSupplementsCount = 0,
}: Args): SuggestedTask[] {
  const now = new Date();
  const hour = now.getHours() + now.getMinutes() / 60;
  const day = now.getDay();
  const isWeekend = day === 0 || day === 6;
  const bedHour = parseBedtimeHour(bedtime);
  const wakeStart = 7;

  const hydrationMultiplier = weather?.isHot ? 1.2 : 1;
  const adjustedGoal = Math.round(waterGoal * hydrationMultiplier);
  const progress = Math.max(0, Math.min(1, (hour - wakeStart) / Math.max(1, bedHour - wakeStart)));
  const expectedWater = Math.round(progress * adjustedGoal);

  const all: SuggestedTask[] = [];

  // ===== WELLNESS =====
  // NOTE: water, breaths, glasses, bath, exfoliate, winddown, vitamins
  // are intentionally NOT here — they live as dedicated cards on the home
  // screen (WaterCard, MindfulnessCard, GlassesReminderCard, SkincareCard,
  // SleepCountdown, SupplementsCard).
  //
  // EXCEPTION: late in the day, if the user has clearly *missed* a tracker
  // (e.g. zero mindfulness, supplements untaken, water far behind), we surface
  // a single fallback nudge so the to-do becomes the safety net for things the
  // home screen failed to land. These only appear in the evening so we don't
  // pile up duplicates throughout the day.
  const eveningStart = Math.max(18, bedHour - 4); // ~4 hrs before bed
  const isEvening = hour >= eveningStart && hour < bedHour;

  if (isEvening) {
    // Water: surface only if real risk of missing the goal (≥50% short).
    if (waterGlasses < adjustedGoal * 0.5) {
      const remaining = Math.max(1, adjustedGoal - waterGlasses);
      all.push({
        id: "missed-water",
        category: "wellness",
        label: `Catch up on water (${remaining} to go)`,
        detail: "Sip steadily over the next hour — you're behind for today",
        window: [eveningStart, bedHour],
      });
    }

    // Mindfulness: zero minutes logged → 5-min reset before bed.
    if (mindfulnessMinutes <= 0) {
      all.push({
        id: "missed-mindfulness",
        category: "wellness",
        label: "5 mindful minutes",
        detail: "No mindfulness logged today — a short breath/body scan before bed",
        window: [eveningStart, bedHour],
      });
    }

    // Supplements: any still untaken → grouped reminder.
    if (untakenSupplementsCount > 0) {
      all.push({
        id: "missed-supplements",
        category: "supplements",
        label: `Take remaining supplement${untakenSupplementsCount === 1 ? "" : "s"}`,
        detail: `${untakenSupplementsCount} still untaken — grab them with dinner or warm milk`,
        window: [eveningStart, bedHour],
      });
    }
  }

  // Eye breaks: only during work hours
  all.push({
    id: "eye-break",
    category: "wellness",
    label: "Eye break from screen",
    detail: "20-20-20: every 20 min, look 20 ft away for 20 seconds",
    window: [10, 18],
  });

  // Only surface the rest-pause prompt when low energy collides with a demanding day:
  //  - "overwhelmed" always qualifies
  //  - plain "low" only on weekdays AND office/out days (pushing through real demand)
  // Plain low-energy WFH mornings won't trigger it.
  const restPauseWarranted =
    checkIn?.energy === "overwhelmed" ||
    (checkIn?.energy === "low" && !isWeekend && (isOfficeDay || checkIn?.workMode === "out"));
  if (restPauseWarranted) {
    all.push({
      id: "rest-pause",
      category: "wellness",
      label: "Take a real pause",
      detail: "Low energy — step outside for 5 min of sunlight, or lie down with eyes closed for 10 min",
      window: [12, 16],
    });
  }

  // ===== SELF-CARE =====
  // Salon nudge (within window) — show all day
  const daysSinceSalon = lastSalonVisit ? differenceInDays(new Date(), new Date(lastSalonVisit)) : salonIntervalDays;
  const daysUntilSalon = salonIntervalDays - daysSinceSalon;
  if (daysUntilSalon <= 3) {
    all.push({
      id: "salon",
      category: "selfcare",
      label: daysUntilSalon <= 0 ? "Book salon visit" : `Salon visit in ${daysUntilSalon} day${daysUntilSalon === 1 ? "" : "s"}`,
      detail: lastSalonVisit ? `Last visit: ${daysSinceSalon} days ago` : "No visits logged — time to book",
      window: [wakeStart, bedHour],
    });
  }

  // ===== OFFICE / WORK =====
  if (!isWeekend) {
    if (isOfficeDay) {
      all.push({
        id: "commute-prep",
        category: "office",
        label: "Pack for office",
        detail: weather?.isRainy
          ? "Grab an umbrella ☂️ — rain expected"
          : weather?.isHot
            ? "Bottle, sunglasses, light layers"
            : "Lunch, charger, water bottle",
        contextIcon: "office",
        window: [wakeStart, 10],
      });
    }
  }

  if (isOfficeDay && !isWeekend) {
    all.push({
      id: "desk-stretch",
      category: "office",
      label: "Desk stretch break",
      detail: "Long sitting — neck rolls, shoulder shrugs, stand & walk 2 min",
      contextIcon: "office",
      window: [11, 17],
    });
  }

  // Camera-on reminder for virtual meetings — every workday, mid-morning into afternoon
  if (!isWeekend) {
    all.push({
      id: "camera-on",
      category: "office",
      label: "Camera on for virtual meetings",
      detail: "Show up fully — presence builds trust and visibility",
      contextIcon: "office",
      window: [9, 18],
    });
    all.push({
      id: "work-posture",
      category: "office",
      label: "Sit at your desk properly",
      detail: "Table + chair, monitor at eye level — 10 min of good posture → sustained focus",
      contextIcon: "office",
      window: [9, 18],
    });
    all.push({
      id: "work-close-loop",
      category: "office",
      label: "Close one item end-to-end",
      detail: "Finish it fully, then send a quick update — done beats 90% done",
      contextIcon: "office",
      window: [10, 18],
    });
  }

  // Weekend learning suggestions
  if (isWeekend) {
    all.push({
      id: "learning-read",
      category: "personal",
      label: "Read something you've been putting off",
      detail: "10–20 min on any topic you're curious about",
      window: [9, 21],
    });
    all.push({
      id: "learning-skill",
      category: "personal",
      label: "Practice a skill for 30 min",
      detail: "Course, video, hands-on — pick one thing and go deeper",
      window: [10, 20],
    });
  }

  // Weekly networking nudge — Tuesdays (early enough in the week to act on it)
  if (day === 2) {
    all.push({
      id: "network-weekly",
      category: "office",
      label: "Make 1 connection this week",
      detail: "New intro or nurture an existing one — DM, coffee, or a thoughtful reply",
      contextIcon: "office",
      window: [9, 18],
    });
  }

  if (isOfficeDay && !isWeekend) {
    all.push({
      id: "leave-office",
      category: "office",
      label: "Wrap up & commute home",
      detail: weather?.isRainy ? "Rain — leave a bit early, traffic will be slow" : "Close laptop, walk away from desk",
      contextIcon: "office",
      window: [16, 19],
    });
  }

  // ===== WORKOUT / MOVEMENT =====
  if (checkIn?.intent === "active") {
    // Active workout: morning OR early evening — skip the hot midday window
    all.push({
      id: "movement",
      category: "workout",
      label: "Move your body",
      detail: weather?.isRainy ? "Indoor: 15 min yoga / dance" : "Walk, jog, or quick workout — your pick",
      window: [wakeStart, 10],
    });
    all.push({
      id: "movement-evening",
      category: "workout",
      label: "Move your body",
      detail: weather?.isRainy ? "Indoor: 15 min yoga / dance" : "Walk, jog, or quick workout",
      window: [17, Math.min(20, bedHour - 1)],
    });
  } else if (!isOfficeDay) {
    all.push({
      id: "stretch",
      category: "workout",
      label: "Stretch break",
      detail: "Roll shoulders, neck, hips — 2 min",
      window: [12, 17],
    });
  }

  // Step outside: ONLY when it's actually pleasant. If hot, restrict to early/evening.
  if (!weather?.isHot) {
    all.push({
      id: "outside-am",
      category: "workout",
      label: "Step outside",
      detail: weather?.isRainy
        ? "Raining — try a window break + deep breaths instead"
        : weather?.isPleasant
          ? `Perfect ${Math.round(weather.tempC)}°C — enjoy 10 min of daylight`
          : "10 min of daylight resets your circadian rhythm",
      contextIcon: weather ? "weather" : undefined,
      window: [wakeStart, 10],
    });
    all.push({
      id: "outside-pm",
      category: "workout",
      label: "Step outside",
      detail: weather?.isRainy
        ? "Window break + deep breaths"
        : isOfficeDay
          ? "Walk around the block — reset your eyes"
          : "10 min of daylight",
      contextIcon: weather ? "weather" : undefined,
      window: [17, Math.min(19, bedHour - 1)],
    });
  } else {
    // Hot day: only suggest stepping out in early evening
    all.push({
      id: "outside-evening",
      category: "workout",
      label: "Step outside (cooler now)",
      detail: `${Math.round(weather.tempC)}°C earlier — air's gentler now, 10 min walk`,
      contextIcon: "weather",
      window: [17.5, Math.min(19.5, bedHour - 1)],
    });
  }

  // ===== PERSONAL =====
  if (checkIn?.workMode === "out") {
    all.push({
      id: "out-prep",
      category: "personal",
      label: "Out & about prep",
      detail: weather?.isHot
        ? "Sunscreen, hat, water bottle"
        : weather?.isRainy
          ? "Umbrella + waterproof bag"
          : "Comfy shoes, light bag",
      window: [wakeStart, 10],
    });
  }

  // ===== SUPPLEMENTS =====
  // NOTE: supplements are tracked via SupplementsCard on the home screen,
  // not as to-do items.

  // ===== POST-DINNER: PREP FOR TOMORROW =====
  // After dinner (8pm) until wind-down — tiny prep tasks that make tomorrow easier.
  const prepStart = 20;
  const prepEnd = Math.max(prepStart + 0.5, bedHour - 0.5);

  // Soak chia/overnight oats — only on days when breakfast is the next thing,
  // i.e. avoid Saturday → Sunday duplication isn't really a concern, keep daily.
  all.push({
    id: "prep-soak",
    category: "personal",
    label: "Soak chia / overnight oats",
    detail: "1 tbsp chia + milk, or oats + yogurt — fridge overnight for an easy breakfast",
    window: [prepStart, prepEnd],
  });

  // Tomorrow's first sip — set water by the bed
  all.push({
    id: "prep-water-bedside",
    category: "personal",
    label: "Bottle of water by the bed",
    detail: "Big sip first thing tomorrow rehydrates faster than coffee",
    window: [prepStart, prepEnd],
  });

  // Tomorrow's outfit + bag — only useful before a weekday office/out morning
  const tomorrowDow = (day + 1) % 7;
  const tomorrowIsWorkday = tomorrowDow >= 1 && tomorrowDow <= 5;
  if (tomorrowIsWorkday) {
    all.push({
      id: "prep-outfit",
      category: "personal",
      label: "Lay out tomorrow's outfit",
      detail: "One less decision in the morning — saves 10 min of rush",
      window: [prepStart, prepEnd],
    });
  }

  // 3-line plan for tomorrow — gentle, not work-heavy
  all.push({
    id: "prep-tomorrow-plan",
    category: "personal",
    label: "Jot 3 things for tomorrow",
    detail: "One must-do · one nice-to-do · one kind-to-self thing",
    window: [prepStart, prepEnd],
  });

  // Filter to current hour window
  return all.filter((t) => {
    if (!t.window) return true;
    const [start, end] = t.window;
    return hour >= start && hour < end;
  });
}

export const CATEGORY_META: Record<TaskCategory, { label: string; emoji: string }> = {
  wellness: { label: "Wellness", emoji: "🌿" },
  selfcare: { label: "Self-care", emoji: "💆" },
  office: { label: "Work", emoji: "💼" },
  workout: { label: "Movement", emoji: "🏃" },
  personal: { label: "Personal", emoji: "✨" },
  supplements: { label: "Supplements", emoji: "💊" },
};

export const CATEGORY_ORDER: TaskCategory[] = [
  "wellness",
  "office",
  "workout",
  "selfcare",
  "personal",
  "supplements",
];

/**
 * Returns a stable list of every possible suggested task (by id), regardless of
 * current time/weather/cycle. Used by Settings → Customize so the user can
 * toggle/edit every option even when its trigger isn't active.
 */
export function getAllPossibleTasks(): SuggestedTask[] {
  return [
    { id: "eye-break", category: "wellness", label: "Eye break from screen", detail: "20-20-20" },
    { id: "rest-pause", category: "wellness", label: "Take a real pause", detail: "Shown when energy is low" },
    { id: "missed-water", category: "wellness", label: "Catch up on water", detail: "Evening fallback when goal is at risk" },
    { id: "missed-mindfulness", category: "wellness", label: "5 mindful minutes", detail: "Evening fallback when no mindfulness logged" },
    { id: "missed-supplements", category: "supplements", label: "Take remaining supplements", detail: "Evening fallback when supplements untaken" },
    { id: "salon", category: "selfcare", label: "Salon visit reminder", detail: "Surfaces near your salon interval" },
    { id: "commute-prep", category: "office", label: "Pack for office", detail: "Office days, before 10am" },
    { id: "desk-stretch", category: "office", label: "Desk stretch break", detail: "Office days, work hours" },
    { id: "leave-office", category: "office", label: "Wrap up & commute home", detail: "Office days, late afternoon" },
    { id: "camera-on", category: "office", label: "Camera on for virtual meetings", detail: "Weekday reminder, work hours" },
    { id: "work-posture", category: "office", label: "Sit at your desk properly", detail: "Weekday work habit" },
    { id: "work-close-loop", category: "office", label: "Close one item end-to-end", detail: "Weekday, finish and update" },
    { id: "network-weekly", category: "office", label: "Make 1 connection this week", detail: "Tuesday weekly networking nudge" },
    { id: "learning-read", category: "personal", label: "Read something you've been putting off", detail: "Weekend learning suggestion" },
    { id: "learning-skill", category: "personal", label: "Practice a skill for 30 min", detail: "Weekend learning suggestion" },
    { id: "movement", category: "workout", label: "Move your body (morning)", detail: "Morning workout window" },
    { id: "movement-evening", category: "workout", label: "Move your body (evening)", detail: "Evening workout window" },
    { id: "stretch", category: "workout", label: "Stretch break", detail: "Midday on WFH days" },
    { id: "outside-am", category: "workout", label: "Step outside (morning)", detail: "Hidden on hot days" },
    { id: "outside-pm", category: "workout", label: "Step outside (evening)", detail: "Hidden on hot days" },
    { id: "outside-evening", category: "workout", label: "Step outside (cooler now)", detail: "Hot days only, after 5:30pm" },
    { id: "out-prep", category: "personal", label: "Out & about prep", detail: "When work mode = out" },
    { id: "prep-soak", category: "personal", label: "Soak chia / overnight oats", detail: "Post-dinner prep for tomorrow" },
    { id: "prep-water-bedside", category: "personal", label: "Water bottle by the bed", detail: "Post-dinner prep" },
    { id: "prep-outfit", category: "personal", label: "Lay out tomorrow's outfit", detail: "Post-dinner, weekday eve only" },
    { id: "prep-tomorrow-plan", category: "personal", label: "Jot 3 things for tomorrow", detail: "Post-dinner planning" },
    // Cycle-rhythm injected
    { id: "rhythm-deep-1", category: "office", label: "90-min deep / focus block", detail: "Cycle weeks 2 & 3 (weekdays)" },
    { id: "rhythm-deep-2", category: "office", label: "Visibility moment", detail: "Cycle week 2 (weekdays)" },
    { id: "rhythm-light-1", category: "office", label: "1 meaningful task / Plan don't decide", detail: "Cycle weeks 1 & 4 (weekdays)" },
    { id: "rhythm-friday-update", category: "office", label: "3-line manager update (Fri)", detail: "Friday afternoon" },
    { id: "rhythm-weekend-social", category: "personal", label: "Connect with people you love", detail: "Weekend mornings, weeks 2 & 3" },
    { id: "rhythm-weekend-rest", category: "selfcare", label: "Cosy / gentle solo time", detail: "Weekend mornings, weeks 1 & 4" },
    { id: "rhythm-w4-evening", category: "selfcare", label: "Magnesium + early sleep", detail: "Cycle week 4 evenings" },
  ];
}
