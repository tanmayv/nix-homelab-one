import { useState, useEffect } from "react";

export interface SleepCountdownResult {
  countdown: string;
  urgency: "green" | "yellow" | "red";
  isLate: boolean;
  sleepHours: number | null;       // tonight's sleep window in hours
  sleepUrgency: "green" | "yellow" | "red" | null;
}

/** Minutes from bedtime to wake time (always forward across midnight if needed). */
function computeSleepHours(bedtime: string, waketime: string): number {
  const [bh, bm] = bedtime.split(":").map(Number);
  const [wh, wm] = waketime.split(":").map(Number);
  const bedMins = bh * 60 + bm;
  const wakeMins = wh * 60 + wm;
  const totalMins = wakeMins > bedMins ? wakeMins - bedMins : wakeMins + 24 * 60 - bedMins;
  return Math.round((totalMins / 60) * 10) / 10;
}

export function useSleepCountdown(
  bedtime: string = "22:30:00",
  waketime: string = "07:00:00",
): SleepCountdownResult {
  const [result, setResult] = useState<SleepCountdownResult>({
    countdown: "", urgency: "green", isLate: false, sleepHours: null, sleepUrgency: null,
  });

  useEffect(() => {
    const update = () => {
      const now = new Date();
      const [h, m] = bedtime.split(":").map(Number);
      const bed = new Date(now);
      bed.setHours(h, m, 0, 0);

      const sh = computeSleepHours(bedtime, waketime);
      const sleepUrgency = sh >= 7 ? "green" : sh >= 6 ? "yellow" : "red";

      if (now >= bed) {
        const elapsed = now.getTime() - bed.getTime();
        const hours = Math.floor(elapsed / 3600000);
        const mins = Math.floor((elapsed % 3600000) / 60000);
        const label = hours > 0 ? `${hours}h ${mins}m late` : `${mins}m late`;
        // Recalculate actual remaining sleep from NOW to wake time
        const [wh, wm] = waketime.split(":").map(Number);
        const wake = new Date(now);
        wake.setHours(wh, wm, 0, 0);
        if (wake <= now) wake.setDate(wake.getDate() + 1);
        const remainMins = Math.round((wake.getTime() - now.getTime()) / 60000);
        const remainHours = Math.round((remainMins / 60) * 10) / 10;
        const remUrgency = remainHours >= 7 ? "green" : remainHours >= 6 ? "yellow" : "red";
        setResult({ countdown: label, urgency: "red", isLate: true, sleepHours: remainHours, sleepUrgency: remUrgency });
      } else {
        const diff = bed.getTime() - now.getTime();
        const hours = Math.floor(diff / 3600000);
        const mins = Math.floor((diff % 3600000) / 60000);
        const urgency = hours < 1 ? "red" : hours < 3 ? "yellow" : "green";
        setResult({ countdown: `${hours}h ${mins}m`, urgency, isLate: false, sleepHours: sh, sleepUrgency });
      }
    };

    update();
    const interval = setInterval(update, 60000);
    return () => clearInterval(interval);
  }, [bedtime, waketime]);

  return result;
}
