import { useEffect, useState } from "react";
import * as api from "@/lib/apiClient";

const STORAGE_KEY = "logoff-time";
const DEFAULT_LOGOFF = "18:00:00";

export function getLogoffTime(): string {
  try {
    return localStorage.getItem(STORAGE_KEY) || DEFAULT_LOGOFF;
  } catch {
    return DEFAULT_LOGOFF;
  }
}

export function setLogoffTime(time: string) {
  try {
    localStorage.setItem(STORAGE_KEY, time);
  } catch {}
  void api.updateProfile({ logoff_time: time }).catch(() => {});
}

export async function hydrateLogoffTimeFromSupabase(): Promise<string | null> {
  try {
    const data = await api.getProfile().catch(() => null);
    if (!data) return null;
    const t = data.logoff_time as string | null;
    if (!t) return null;
    try { localStorage.setItem(STORAGE_KEY, t); } catch {}
    return t;
  } catch {
    return null;
  }
}

export interface LogoffCountdownResult {
  countdown: string;
  urgency: "green" | "yellow" | "red" | "done";
  isLate: boolean;
}

export function useLogoffCountdown(logoff?: string): LogoffCountdownResult {
  const [result, setResult] = useState<LogoffCountdownResult>({ countdown: "", urgency: "green", isLate: false });

  useEffect(() => {
    hydrateLogoffTimeFromSupabase();
  }, []);

  useEffect(() => {
    const time = logoff || getLogoffTime();
    const update = () => {
      const now = new Date();
      const [h, m] = time.split(":").map(Number);
      const off = new Date(now);
      off.setHours(h, m, 0, 0);

      if (now >= off) {
        const elapsed = now.getTime() - off.getTime();
        const hours = Math.floor(elapsed / 3600000);
        const mins = Math.floor((elapsed % 3600000) / 60000);
        const label = hours > 0 ? `${hours}h ${mins}m late` : `${mins}m late`;
        setResult({ countdown: label, urgency: "done", isLate: true });
        return;
      }

      const diff = off.getTime() - now.getTime();
      const hours = Math.floor(diff / 3600000);
      const mins = Math.floor((diff % 3600000) / 60000);
      const urgency = hours < 1 ? "red" : hours < 2 ? "yellow" : "green";
      setResult({ countdown: `${hours}h ${mins}m`, urgency, isLate: false });
    };

    update();
    const interval = setInterval(update, 60000);
    return () => clearInterval(interval);
  }, [logoff]);

  return result;
}
