import { useEffect, useState } from "react";
import { differenceInDays } from "date-fns";
import * as api from "@/lib/apiClient";

export interface CycleDayInfo {
  cycleDay: number | null;
  cycleLength: number;
  startDate: string | null;
}

export function useCycleDay(): CycleDayInfo {
  const [info, setInfo] = useState<CycleDayInfo>({ cycleDay: null, cycleLength: 28, startDate: null });

  useEffect(() => {
    api.getCycleEntries(12).then((data) => {
      if (!data || data.length === 0) return;

      let avgCycleLength = 28;
      if (data.length >= 2) {
        const sorted = [...data].sort((a, b) => new Date(b.start_date).getTime() - new Date(a.start_date).getTime());
        const gaps: number[] = [];
        for (let i = 0; i < sorted.length - 1; i++) {
          const diff = Math.round(
            (new Date(sorted[i].start_date).getTime() - new Date(sorted[i + 1].start_date).getTime()) /
              (1000 * 60 * 60 * 24),
          );
          if (diff > 0 && diff < 60) gaps.push(diff);
        }
        if (gaps.length > 0) avgCycleLength = Math.round(gaps.reduce((a, b) => a + b, 0) / gaps.length);
      } else if (data[0].cycle_length) {
        avgCycleLength = data[0].cycle_length;
      }

      const startDate = data[0].start_date;
      const daysSinceStart = differenceInDays(new Date(), new Date(startDate)) + 1;
      const cycleDay = ((daysSinceStart - 1) % avgCycleLength) + 1;
      setInfo({ cycleDay, cycleLength: avgCycleLength, startDate });
    }).catch(() => {});
  }, []);

  return info;
}
