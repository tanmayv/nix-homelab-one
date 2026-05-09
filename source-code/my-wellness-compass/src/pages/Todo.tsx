import { useEffect, useState } from "react";
import { format } from "date-fns";
import * as api from "@/lib/apiClient";
import { TodoList } from "@/components/TodoList";
import { BottomNav } from "@/components/BottomNav";
import { useWeather } from "@/hooks/useWeather";
import { MorningCheckIn, type CheckInAnswers } from "@/components/MorningCheckIn";
import { CycleWeekBanner } from "@/components/CycleWeekBanner";
import { CycleForecastCard } from "@/components/CycleForecastCard";
import { useCycleDay } from "@/hooks/useCycleDay";
import { buildSupplements, loadTakenSupplements } from "@/lib/supplements";
import { getCycleForecast, type CycleForecast } from "@/hooks/useCycleForecast";

export default function TodoPage() {
  const today = format(new Date(), "yyyy-MM-dd");
  const [profile, setProfile] = useState<any>(null);
  const [dailyLog, setDailyLog] = useState<any>(null);
  const [lastSalonVisit, setLastSalonVisit] = useState<string | null>(null);
  const [checkIn, setCheckIn] = useState<CheckInAnswers>({});
  const [forecast, setForecast] = useState<CycleForecast | null>(null);
  const [cycleStart, setCycleStart] = useState<{ date: string; length: number } | null>(null);
  const { cycleDay } = useCycleDay();

  useEffect(() => {
    (async () => {
      const [profileData, logData, salonVisit, cycleData] = await Promise.all([
        api.getProfile().catch(() => null),
        api.getDailyLog(today).catch(() => null),
        api.getLatestSalonVisit().catch(() => null),
        api.getCycleEntries(12).catch(() => [] as any[]),
      ]);
      if (profileData) setProfile(profileData);
      if (logData) setDailyLog(logData);
      if (salonVisit) setLastSalonVisit(salonVisit.visited_at);

      if (cycleData && cycleData.length > 0) {
        let avgLen = 28;
        if (cycleData.length >= 2) {
          const sorted = [...cycleData].sort((a, b) => new Date(b.start_date).getTime() - new Date(a.start_date).getTime());
          const gaps: number[] = [];
          for (let i = 0; i < sorted.length - 1; i++) {
            const diff = Math.round((new Date(sorted[i].start_date).getTime() - new Date(sorted[i + 1].start_date).getTime()) / 86400000);
            if (diff > 0 && diff < 60) gaps.push(diff);
          }
          if (gaps.length > 0) avgLen = Math.round(gaps.reduce((a, b) => a + b, 0) / gaps.length);
        } else if (cycleData[0].cycle_length) {
          avgLen = cycleData[0].cycle_length;
        }
        setCycleStart({ date: cycleData[0].start_date, length: avgLen });
      }
    })();
  }, [today]);

  const weather = useWeather(
    profile?.latitude ? Number(profile.latitude) : null,
    profile?.longitude ? Number(profile.longitude) : null,
  );
  const defaultIsOfficeDay = Array.isArray(profile?.office_days)
    ? (profile.office_days as number[]).includes(new Date().getDay())
    : false;
  const isOfficeDay = checkIn.workMode ? checkIn.workMode === "office" : defaultIsOfficeDay;
  const currentHour = new Date().getHours();

  useEffect(() => {
    if (cycleStart) {
      setForecast(getCycleForecast(cycleStart.date, cycleStart.length, { weather, isOfficeDay, checkIn }));
    }
  }, [cycleStart, weather, isOfficeDay, checkIn]);

  const supplements = buildSupplements(null, new Date().getHours() + new Date().getMinutes() / 60);
  const taken = loadTakenSupplements();
  const untakenSupplementsCount = supplements.filter((s) => !taken[s.id]).length;

  return (
    <div className="min-h-screen pb-20 bg-background">
      <div className="mx-auto max-w-md p-4 space-y-4">
        <h1 className="text-2xl font-bold text-foreground">To-do</h1>
        <CycleWeekBanner cycleDay={cycleDay} compact />
        <MorningCheckIn defaultIsOfficeDay={defaultIsOfficeDay} onAnswered={setCheckIn} />
        <CycleForecastCard
          forecast={forecast}
          workMode={checkIn.workMode ?? null}
          checkInEnergy={checkIn.energy ?? null}
          hour={currentHour}
        />
        <TodoList
          waterGlasses={dailyLog?.water_glasses ?? 0}
          waterGoal={profile?.daily_water_goal ?? 8}
          bedtime={profile?.bedtime}
          weather={weather}
          isOfficeDay={isOfficeDay}
          checkIn={checkIn}
          lastSalonVisit={lastSalonVisit}
          salonIntervalDays={profile?.salon_interval_days ?? 25}
          cycleDay={cycleDay}
          mindfulnessMinutes={dailyLog?.mindfulness_minutes ?? 0}
          untakenSupplementsCount={untakenSupplementsCount}
        />
      </div>
      <BottomNav />
    </div>
  );
}
