import { useState, useEffect } from "react";

interface TimeOfDay {
  label: string;
  message: string;
  emoji: string;
  color: string;
}

// Day-aware evening/night messaging.
// - Friday eve: maximum hype — weekend is here.
// - Saturday eve: easy weekend joy.
// - Sunday eve: gentle nudge toward prepping for the week ahead.
// - Mon–Thu eve: happy, celebratory wind-down — "you did the thing".
const getEveningMessage = (dow: number): { message: string; emoji: string } => {
  if (dow === 5) return { message: "Friday! 🎉 Slow down, you earned it — soft music, comfy clothes", emoji: "🌆" };
  if (dow === 6) return { message: "Saturday evening — savour the slowness", emoji: "✨" };
  if (dow === 0) return { message: "Sunday eve — peek at the week ahead, lay out tomorrow's outfit", emoji: "📅" };
  return { message: "You showed up today 💛 wind down, make it cosy", emoji: "🌇" };
};

const getNightMessage = (dow: number): { message: string; emoji: string } => {
  if (dow === 5) return { message: "Friday night — no alarm tomorrow, enjoy it", emoji: "🌙" };
  if (dow === 6) return { message: "Saturday night vibes — soft lights, slow scroll", emoji: "🌙" };
  if (dow === 0) return { message: "Sunday night — early sleep is the best gift to Monday-you", emoji: "🌙" };
  return { message: "Today's done ✨ tea, book, screens dim", emoji: "🌙" };
};

const getTimeOfDay = (hour: number, dow: number): TimeOfDay => {
  if (hour >= 5 && hour < 8) return { label: "Early Morning", message: "Rise & shine — morning routine time", emoji: "🌅", color: "peach" };
  if (hour >= 8 && hour < 12) return { label: "Morning", message: "Good morning — stay hydrated & focused", emoji: "☀️", color: "peach" };
  if (hour >= 12 && hour < 17) return { label: "Afternoon", message: "Afternoon — time for a stretch or snack", emoji: "🌤️", color: "sky" };
  if (hour >= 17 && hour < 20) {
    const { message, emoji } = getEveningMessage(dow);
    return { label: "Evening", message, emoji, color: "lavender" };
  }
  if (hour >= 20 && hour < 24) {
    const { message, emoji } = getNightMessage(dow);
    return { label: "Night", message, emoji, color: "lavender" };
  }
  return { label: "Late Night", message: "Rest time — consider sleeping", emoji: "💤", color: "muted" };
};

export function useTimeOfDay() {
  const [timeOfDay, setTimeOfDay] = useState<TimeOfDay>(() => {
    const now = new Date();
    return getTimeOfDay(now.getHours(), now.getDay());
  });

  useEffect(() => {
    const interval = setInterval(() => {
      const now = new Date();
      setTimeOfDay(getTimeOfDay(now.getHours(), now.getDay()));
    }, 60000);
    return () => clearInterval(interval);
  }, []);

  return timeOfDay;
}
