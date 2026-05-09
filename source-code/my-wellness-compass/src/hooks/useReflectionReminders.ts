import { useEffect, useState } from "react";
import { format, subDays } from "date-fns";
import * as api from "@/lib/apiClient";
import { buildReflectionReminders } from "@/lib/reflectionInsights";
import type { SuggestedTask } from "@/lib/todoSuggestions";

export function useReflectionReminders(days = 14): SuggestedTask[] {
  const [tasks, setTasks] = useState<SuggestedTask[]>([]);

  useEffect(() => {
    const since = format(subDays(new Date(), days), "yyyy-MM-dd");
    api.getReflectionsSince(since).then((data) => {
      if (data) setTasks(buildReflectionReminders(data as { answers: Record<string, string> | null }[]));
    }).catch(() => {});
  }, [days]);

  return tasks;
}
