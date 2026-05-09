import type { SuggestedTask } from "./todoSuggestions";

/**
 * Keyword → personalized reminder task.
 * We scan recent reflection answers (especially the "drains" prompt) for these
 * patterns and surface the matching reminder in today's to-do list.
 *
 * Keep matchers simple lowercase substrings. Order matters only for de-duping
 * by task id (first match wins per id).
 */
interface Pattern {
  id: string;
  keywords: string[];
  task: Omit<SuggestedTask, "id">;
}

const PATTERNS: Pattern[] = [
  {
    id: "reminder-glasses",
    keywords: ["glasses", "specs", "eye strain", "blurry", "squint"],
    task: {
      label: "Wear your glasses",
      detail: "You've mentioned eye strain — keep them on through screen time",
      category: "wellness",
    },
  },
  {
    id: "reminder-posture",
    keywords: ["back pain", "neck pain", "slouch", "posture", "shoulders hurt", "stiff back"],
    task: {
      label: "Posture check",
      detail: "Sit tall, shoulders down — you flagged back/neck tension recently",
      category: "wellness",
    },
  },
  {
    id: "reminder-sleep",
    keywords: ["tired", "exhausted", "didn't sleep", "couldn't sleep", "bad sleep", "late night", "stayed up"],
    task: {
      label: "Protect tonight's sleep",
      detail: "You've felt tired lately — wind down 30 min earlier today",
      category: "wellness",
    },
  },
  {
    id: "reminder-screens",
    keywords: ["screens", "phone too much", "scrolling", "scroll", "doomscroll", "instagram", "reels"],
    task: {
      label: "Screen pause",
      detail: "Phone time has been draining — try a 30-min screen-free block",
      category: "wellness",
    },
  },
  {
    id: "reminder-caffeine",
    keywords: ["coffee", "caffeine", "jittery", "too much coffee"],
    task: {
      label: "Mind the caffeine",
      detail: "You noticed jitters — maybe swap the second cup for water or tea",
      category: "wellness",
    },
  },
  {
    id: "reminder-skipped-meal",
    keywords: ["skipped lunch", "skipped breakfast", "forgot to eat", "didn't eat", "no lunch", "hangry"],
    task: {
      label: "Eat on time",
      detail: "Missed meals showed up in your reflections — set a lunch reminder",
      category: "personal",
    },
  },
  {
    id: "reminder-water",
    keywords: ["dehydrated", "headache", "didn't drink water", "forgot water"],
    task: {
      label: "Hydration check",
      detail: "You've mentioned headaches/low water — keep a glass on your desk",
      category: "wellness",
    },
  },
  {
    id: "reminder-movement",
    keywords: ["sat all day", "no movement", "didn't walk", "stiff", "sluggish"],
    task: {
      label: "Get up & move",
      detail: "Sitting has felt heavy lately — short walk or stretch every hour",
      category: "workout",
    },
  },
  {
    id: "reminder-meetings",
    keywords: ["too many meetings", "back to back", "no breaks", "drained by meetings"],
    task: {
      label: "Block 25 min between meetings",
      detail: "Meeting overload came up — protect a buffer in your calendar",
      category: "office",
    },
  },
  {
    id: "reminder-overthinking",
    keywords: ["overthinking", "anxious", "anxiety", "rumination", "thought loop", "stressed"],
    task: {
      label: "Brain dump on paper",
      detail: "You've felt in your head — 3 min of writing helps unload it",
      category: "wellness",
    },
  },
  {
    id: "reminder-sunlight",
    keywords: ["didn't go outside", "no sunlight", "indoors all day", "stuck inside"],
    task: {
      label: "10 min outside",
      detail: "You've stayed indoors — even brief daylight lifts mood",
      category: "workout",
    },
  },
  {
    id: "reminder-social",
    keywords: ["lonely", "isolated", "missed friends", "no one to talk"],
    task: {
      label: "Reach out to someone",
      detail: "Connection came up in your notes — text one person you love",
      category: "personal",
    },
  },
];

interface ReflectionRow {
  answers: Record<string, string> | null;
}

/**
 * Scan reflection answers and return personalized reminder tasks.
 * Each pattern fires at most once.
 */
export function buildReflectionReminders(reflections: ReflectionRow[]): SuggestedTask[] {
  const blob = reflections
    .map((r) => Object.values(r.answers ?? {}).join(" "))
    .join(" ")
    .toLowerCase();

  if (!blob.trim()) return [];

  const tasks: SuggestedTask[] = [];
  for (const p of PATTERNS) {
    if (p.keywords.some((k) => blob.includes(k))) {
      tasks.push({ id: p.id, ...p.task });
    }
  }
  return tasks;
}

/** Stable list for Settings → Customize so users can toggle these off. */
export function getAllReflectionReminderTasks(): SuggestedTask[] {
  return PATTERNS.map((p) => ({ id: p.id, ...p.task }));
}
