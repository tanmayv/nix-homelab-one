import { useEffect, useMemo, useRef, useState } from "react";
import * as api from "@/lib/apiClient";
import { useTimeOfDay } from "@/hooks/useTimeOfDay";
import { Briefcase, Home as HomeIcon, MapPin } from "lucide-react";
import { cn } from "@/lib/utils";
import { SleepCountdown } from "@/components/SleepCountdown";
import { LogoffCountdown } from "@/components/LogoffCountdown";
import { WaterCard } from "@/components/WaterCard";
import { MindfulnessCard } from "@/components/MindfulnessCard";
import { NutritionProgress } from "@/components/NutritionProgress";
import { DailyScorecard } from "@/components/DailyScorecard";
import { SupplementsCard } from "@/components/SupplementsCard";
import { SkincareCard } from "@/components/SkincareCard";
import { EnergyDipSnackCard } from "@/components/EnergyDipSnackCard";
import { FreezeMode } from "@/components/FreezeMode";
import { OverstimSosButton } from "@/components/OverstimSosButton";
import { OverstimAutoPrompt } from "@/components/OverstimAutoPrompt";
import { HighEnergyButton } from "@/components/HighEnergyButton";
import { HighEnergyCaptureSheet } from "@/components/HighEnergyCaptureSheet";
import { FocusSessionBanner } from "@/components/FocusSessionBanner";
import { useFocusSession } from "@/hooks/useFocusSession";
import { useHiddenReminderCards } from "@/hooks/useHiddenReminderCards";

import { MorningCheckIn, type CheckInAnswers } from "@/components/MorningCheckIn";
import { MoodMascot } from "@/components/MoodMascot";
import { PeriodConfirmCard } from "@/components/PeriodConfirmCard";
import { PlanTomorrowCard } from "@/components/PlanTomorrowCard";
import { useTodoPlan } from "@/hooks/useTodoPlan";
import { getCycleForecast, CycleForecast } from "@/hooks/useCycleForecast";
import { useWeather } from "@/hooks/useWeather";
import { BottomNav } from "@/components/BottomNav";
import { useOverstimulation } from "@/hooks/useOverstimulation";
import { detectOverstimRisk } from "@/lib/overstimSignals";
import { cycleDayToWeek } from "@/lib/cycleWeek";

import { format } from "date-fns";
import { calculateTargets } from "@/lib/nutritionTargets";
import { deriveEnergyLevel } from "@/lib/energyLevel";
import { useToast } from "@/hooks/use-toast";

function useLiveClock() {
  const [time, setTime] = useState(() => format(new Date(), "h:mm a"));
  useEffect(() => {
    const id = setInterval(() => setTime(format(new Date(), "h:mm a")), 30000);
    return () => clearInterval(id);
  }, []);
  return time;
}

export default function Dashboard() {
  const today = format(new Date(), "yyyy-MM-dd");
  const { toast } = useToast();
  const clock = useLiveClock();

  const [profile, setProfile] = useState<any>(null);
  const [dailyLog, setDailyLog] = useState<any>(null);
  const [meals, setMeals] = useState<any[]>([]);
  const [forecast, setForecast] = useState<CycleForecast | null>(null);
  const [cycleStart, setCycleStart] = useState<{ date: string; length: number; id: string } | null>(null);
  const [checkIn, setCheckIn] = useState<CheckInAnswers>({});
  const [todayEnergy, setTodayEnergy] = useState<number | null>(null);
  const [periodSnoozedUntil, setPeriodSnoozedUntil] = useState<string | null>(() => {
    try {
      return localStorage.getItem("period-confirm:snoozedUntil");
    } catch {
      return null;
    }
  });

  const weather = useWeather(profile?.latitude ? Number(profile.latitude) : null, profile?.longitude ? Number(profile.longitude) : null);
  const defaultIsOfficeDay = Array.isArray(profile?.office_days)
    ? (profile?.office_days as number[]).includes(new Date().getDay())
    : false;

  const todayKey = `checkin:${today}`;
  const [workMode, setWorkMode] = useState<"office" | "home" | "out">(() => {
    try {
      const saved = localStorage.getItem(todayKey);
      if (saved) {
        const p = JSON.parse(saved) as CheckInAnswers;
        if (p.workMode) return p.workMode;
      }
    } catch {}
    return "home";
  });
  const workModeInitialized = useRef(false);
  useEffect(() => {
    if (profile && !workModeInitialized.current) {
      workModeInitialized.current = true;
      try {
        const saved = localStorage.getItem(todayKey);
        if (!saved || !JSON.parse(saved).workMode) {
          setWorkMode(defaultIsOfficeDay ? "office" : "home");
        }
      } catch {
        setWorkMode(defaultIsOfficeDay ? "office" : "home");
      }
    }
  }, [profile, defaultIsOfficeDay, todayKey]);

  const handleWorkModeChange = (mode: "office" | "home" | "out") => {
    setWorkMode(mode);
    try {
      const saved = localStorage.getItem(todayKey);
      const prev = saved ? JSON.parse(saved) : {};
      localStorage.setItem(todayKey, JSON.stringify({ ...prev, workMode: mode }));
    } catch {}
    setCheckIn(prev => ({ ...prev, workMode: mode }));
  };

  const isOfficeDay = workMode === "office";

  const overstim = useOverstimulation();
  const focus = useFocusSession();
  const cycleWeek = forecast ? cycleDayToWeek(forecast.cycleDay) : null;
  const todoPlan = useTodoPlan();
  const hiddenCards = useHiddenReminderCards();
  const currentHour = new Date().getHours();
  const prePlannedToday =
    currentHour < 12 && todoPlan.today.hasUserPlan;
  const [autoPromptDismissed, setAutoPromptDismissed] = useState(false);
  const [highEnergyOpen, setHighEnergyOpen] = useState(false);
  const dayOfWeek = new Date().getDay();
  const isWeekday = dayOfWeek >= 1 && dayOfWeek <= 5;
  const showLogoff = isWeekday && checkIn.workMode !== "out";
  const autoReason = !overstim.isActive && !autoPromptDismissed && !focus.isActive
    ? detectOverstimRisk({ isOfficeDay, dayOfWeek, checkIn, cycleWeek })
    : null;

  useEffect(() => {
    if (checkIn.energy === "overwhelmed" && !overstim.isActive) {
      overstim.activate("checkin");
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [checkIn.energy]);

  useEffect(() => {
    loadData();
  }, []);

  useEffect(() => {
    if (cycleStart) {
      const todayDate = new Date();
      const predicted = new Date(cycleStart.date);
      predicted.setDate(predicted.getDate() + cycleStart.length);
      const isOverdue = todayDate >= predicted;
      const snoozedToday =
        periodSnoozedUntil && new Date(periodSnoozedUntil) > todayDate;
      const awaitingPeriodConfirmation = isOverdue && !snoozedToday;
      setForecast(
        getCycleForecast(cycleStart.date, cycleStart.length, {
          weather,
          isOfficeDay,
          checkIn,
          awaitingPeriodConfirmation,
        }),
      );
    }
  }, [weather, isOfficeDay, cycleStart, checkIn, periodSnoozedUntil]);

  const loadData = async () => {
    const [profileData, logData, mealsData, cycleData, energyData] = await Promise.all([
      api.getProfile().catch(() => null),
      api.getDailyLog(today).catch(() => null),
      api.getMeals(today).catch(() => [] as any[]),
      api.getCycleEntries(12).catch(() => [] as any[]),
      api.getEnergyLog(today).catch(() => null),
    ]);

    if (profileData) setProfile(profileData);
    if (logData) setDailyLog(logData);
    if (mealsData) setMeals(mealsData);

    if (energyData) {
      const ratings = [energyData.morning_energy, energyData.evening_energy].filter(
        (v): v is number => typeof v === "number" && v > 0,
      );
      setTodayEnergy(ratings.length ? ratings.reduce((a, b) => a + b, 0) / ratings.length : null);
    }

    if (cycleData && cycleData.length > 0) {
      let avgCycleLength = 28;
      if (cycleData.length >= 2) {
        const sorted = [...cycleData].sort((a, b) => new Date(b.start_date).getTime() - new Date(a.start_date).getTime());
        const gaps: number[] = [];
        for (let i = 0; i < sorted.length - 1; i++) {
          const diff = Math.round((new Date(sorted[i].start_date).getTime() - new Date(sorted[i + 1].start_date).getTime()) / (1000 * 60 * 60 * 24));
          if (diff > 0 && diff < 60) gaps.push(diff);
        }
        if (gaps.length > 0) avgCycleLength = Math.round(gaps.reduce((a, b) => a + b, 0) / gaps.length);
      } else if (cycleData[0].cycle_length) {
        avgCycleLength = cycleData[0].cycle_length;
      }
      setCycleStart({
        date: cycleData[0].start_date,
        length: avgCycleLength,
        id: cycleData[0].id,
      });
    }
  };

  const addWater = async () => {
    const prev = dailyLog?.water_glasses ?? 0;
    const newCount = prev + 1;
    setDailyLog((d: any) => d ? { ...d, water_glasses: newCount } : { log_date: today, water_glasses: newCount });
    try {
      await api.upsertDailyLog({ log_date: today, water_glasses: newCount });
    } catch {
      setDailyLog((d: any) => d ? { ...d, water_glasses: prev } : null);
      toast({ title: "Couldn't log water", variant: "destructive" });
    }
  };

  const removeWater = async () => {
    const prev = dailyLog?.water_glasses ?? 0;
    if (prev <= 0) return;
    const newCount = prev - 1;
    setDailyLog((d: any) => d ? { ...d, water_glasses: newCount } : null);
    try {
      await api.upsertDailyLog({ log_date: today, water_glasses: newCount });
    } catch {
      setDailyLog((d: any) => d ? { ...d, water_glasses: prev } : null);
      toast({ title: "Couldn't update water", variant: "destructive" });
    }
  };

  const totals = meals.reduce(
    (acc, m) => ({
      calories: acc.calories + (Number(m.calories) || 0),
      protein: acc.protein + (Number(m.protein_g) || 0),
      carbs: acc.carbs + (Number(m.carbs_g) || 0),
      fiber: acc.fiber + (Number(m.fiber_g) || 0),
      sugar: acc.sugar + (Number(m.sugar_g) || 0),
    }),
    { calories: 0, protein: 0, carbs: 0, fiber: 0, sugar: 0 }
  );

  const adjustedBedtime = useMemo(() => {
    const base = profile?.bedtime ?? "22:30:00";
    const sleep = checkIn.sleep;
    if (!sleep || sleep === "okay") return base;
    const [h, m] = base.split(":").map(Number);
    const baseMin = h * 60 + m;
    const delta = sleep === "poor" ? -45 : 30;
    const adjusted = Math.max(20 * 60, Math.min(24 * 60 - 1, baseMin + delta));
    const ah = Math.floor(adjusted / 60) % 24;
    const am = adjusted % 60;
    return `${String(ah).padStart(2, "0")}:${String(am).padStart(2, "0")}:00`;
  }, [profile?.bedtime, checkIn.sleep]);

  const wasOverwhelmedToday = checkIn.energy === "overwhelmed" || overstim.triggeredAt !== null;

  const recheckReason = overstim.needsRecheck && !focus.isActive
    ? "Two hours have passed. How are you feeling now?"
    : null;

  const periodPrompt = (() => {
    if (!cycleStart || !forecast) return null;
    const todayDate = new Date();
    const predicted = forecast.nextPeriodDate;
    const daysOverdue = Math.round(
      (todayDate.getTime() - predicted.getTime()) / (1000 * 60 * 60 * 24),
    );
    if (daysOverdue < -2 || daysOverdue > 7) return null;
    if (periodSnoozedUntil && new Date(periodSnoozedUntil) > todayDate) return null;
    return { predicted, daysOverdue };
  })();

  const snoozePeriodPrompt = () => {
    const tomorrow = new Date();
    tomorrow.setDate(tomorrow.getDate() + 1);
    tomorrow.setHours(0, 0, 0, 0);
    const iso = tomorrow.toISOString();
    try { localStorage.setItem("period-confirm:snoozedUntil", iso); } catch {}
    setPeriodSnoozedUntil(iso);
  };

  const onPeriodResolved = () => {
    try { localStorage.removeItem("period-confirm:snoozedUntil"); } catch {}
    setPeriodSnoozedUntil(null);
    loadData();
  };

  const WORK_MODES: { value: "office" | "home" | "out"; label: string; Icon: typeof Briefcase }[] = [
    { value: "office", label: "Office", Icon: Briefcase },
    { value: "home", label: "WFH", Icon: HomeIcon },
    { value: "out", label: "Out", Icon: MapPin },
  ];

  const { message: todMessage } = useTimeOfDay();

  return (
    <div className="min-h-screen pb-28">
      <div className="mx-auto max-w-md p-4 space-y-3">
        {/* Header */}
        <div className="flex items-start justify-between gap-3 pt-3">
          <div className="min-w-0 flex-1 space-y-1">
            <p className="text-[10px] uppercase tracking-[0.18em] text-muted-foreground/70 font-medium">
              {format(new Date(), "EEE d MMM")} · {clock}
            </p>
            <div className="flex items-center gap-2 flex-wrap">
              <h1 className="text-2xl font-bold tracking-tight text-foreground leading-tight shrink-0">
                Hello, <span className="text-gradient-primary">{profile?.display_name?.split(" ")[0] ?? "there"}</span>
              </h1>
              {isWeekday && (
                <div className="flex items-center gap-1 shrink-0">
                  {WORK_MODES.map(({ value, label, Icon }) => (
                    <button
                      key={value}
                      type="button"
                      onClick={() => handleWorkModeChange(value)}
                      title={label}
                      className={cn(
                        "flex items-center gap-1 rounded-full border transition-all",
                        workMode === value
                          ? "bg-foreground text-background border-foreground px-2 py-0.5"
                          : "border-border/50 text-muted-foreground/60 h-6 w-6 justify-center hover:border-border hover:text-muted-foreground"
                      )}
                    >
                      <Icon className="h-3 w-3 shrink-0" />
                      {workMode === value && (
                        <span className="text-[10px] font-semibold">{label}</span>
                      )}
                    </button>
                  ))}
                </div>
              )}
            </div>
            <p className="text-xs text-muted-foreground leading-snug">{todMessage}</p>
          </div>
          <MoodMascot cycleDay={forecast?.cycleDay ?? null} energy={todayEnergy} size={52} />
        </div>

        {overstim.isActive ? (
          <FreezeMode
            cycleWeek={cycleWeek}
            triggeredAt={overstim.triggeredAt}
            expiresAt={overstim.expiresAt}
            onClear={overstim.clear}
            onWaterAdded={addWater}
          />
        ) : (
          <>
            {focus.state && (
              <FocusSessionBanner
                session={focus.state}
                msRemaining={focus.msRemaining}
                isRunning={focus.isRunning}
                onCancel={focus.cancel}
              />
            )}

            <div className={showLogoff ? "grid grid-cols-2 gap-3" : ""}>
              {showLogoff && <LogoffCountdown />}
              <SleepCountdown bedtime={adjustedBedtime} waketime={profile?.wake_time ?? "07:00:00"} />
            </div>

            {recheckReason && (
              <OverstimAutoPrompt
                reason={recheckReason}
                onAccept={() => overstim.activate("checkin")}
                onDismiss={overstim.dismissRecheck}
              />
            )}

            {autoReason && (
              <OverstimAutoPrompt
                reason={autoReason}
                onAccept={() => overstim.activate("auto")}
                onDismiss={() => setAutoPromptDismissed(true)}
              />
            )}

            <MorningCheckIn defaultIsOfficeDay={defaultIsOfficeDay} onAnswered={setCheckIn} />

            {periodPrompt && cycleStart && (
              <PeriodConfirmCard
                predictedDate={periodPrompt.predicted}
                previousStartIso={cycleStart.date}
                previousEntryId={cycleStart.id}
                daysOverdue={periodPrompt.daysOverdue}
                onResolved={onPeriodResolved}
                onSnooze={snoozePeriodPrompt}
              />
            )}

            <DailyScorecard
              todayPlan={todoPlan.today}
              waterGlasses={dailyLog?.water_glasses ?? 0}
              waterGoal={profile?.daily_water_goal ?? 8}
              totalCalories={totals.calories}
              targetCalories={calculateTargets(profile ?? {}).calories}
              forecast={forecast}
            />

            {!hiddenCards.has("plan-tomorrow") && (
              <PlanTomorrowCard tomorrow={todoPlan.tomorrow} hour={currentHour} />
            )}

            {!hiddenCards.has("energy-dip-snack") && (
              <EnergyDipSnackCard energy={deriveEnergyLevel({ checkInEnergy: checkIn.energy, loggedAverage: todayEnergy })} />
            )}

            {(!hiddenCards.has("water") || !hiddenCards.has("mindfulness")) && (
              <div
                className={
                  !hiddenCards.has("water") && !hiddenCards.has("mindfulness")
                    ? "grid grid-cols-2 gap-3 items-stretch"
                    : ""
                }
              >
                {!hiddenCards.has("water") && (
                  <div id="section-water">
                    <WaterCard
                      glasses={dailyLog?.water_glasses ?? 0}
                      goal={profile?.daily_water_goal ?? 8}
                      onAdd={addWater}
                      onRemove={removeWater}
                      energyBoost={deriveEnergyLevel({ checkInEnergy: checkIn.energy, loggedAverage: todayEnergy }) === "low"}
                    />
                  </div>
                )}
                {!hiddenCards.has("mindfulness") && (
                  <div id="section-pauses">
                    <MindfulnessCard />
                  </div>
                )}
              </div>
            )}

            <div id="section-meals">
              <NutritionProgress
                totals={totals}
                targets={calculateTargets(profile ?? {})}
                hasMeals={meals.length > 0}
                loggedMealTypes={meals.map((m) => m.meal_type)}
                meals={meals}
                forecast={forecast}
                onAdded={loadData}
                energy={deriveEnergyLevel({ checkInEnergy: checkIn.energy, loggedAverage: todayEnergy })}
              />
            </div>

            {!hiddenCards.has("supplements") && (
              <div id="section-supps">
                <SupplementsCard
                  forecast={forecast}
                  energy={deriveEnergyLevel({ checkInEnergy: checkIn.energy, loggedAverage: todayEnergy })}
                  loggedDescriptions={meals.map((m) => m.description).filter((d): d is string => Boolean(d))}
                />
              </div>
            )}

            {!hiddenCards.has("skincare") && (
              <div id="section-skincare">
                <SkincareCard />
              </div>
            )}
          </>
        )}
      </div>
      {!overstim.isActive && !focus.isActive && (
        <OverstimSosButton onTrigger={() => overstim.activate("sos")} />
      )}
      {!overstim.isActive && !focus.isActive && (
        <HighEnergyButton onTrigger={() => setHighEnergyOpen(true)} />
      )}
      <HighEnergyCaptureSheet
        open={highEnergyOpen}
        onClose={() => setHighEnergyOpen(false)}
        cycleWeek={cycleWeek}
      />
      <BottomNav />
    </div>
  );
}
