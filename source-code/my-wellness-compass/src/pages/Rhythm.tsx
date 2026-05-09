import { format } from "date-fns";
import { BottomNav } from "@/components/BottomNav";
import { EnergyLogger } from "@/components/EnergyLogger";
import { WeeklyUpdateCard } from "@/components/WeeklyUpdateCard";
import { ReflectionCard } from "@/components/ReflectionCard";
import { DailyReflectionCard } from "@/components/DailyReflectionCard";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useCycleDay } from "@/hooks/useCycleDay";
import { TargetsCard } from "@/components/TargetsCard";
import { CurrentWeekRhythm } from "@/components/CurrentWeekRhythm";
import { cycleDayToWeek } from "@/lib/cycleWeek";

export default function Rhythm() {
  const { cycleDay } = useCycleDay();
  const isPeriodWeek = cycleDay !== null && cycleDay !== undefined && cycleDayToWeek(cycleDay) === 1;

  return (
    <div className="min-h-screen pb-20 bg-background">
      <div className="mx-auto max-w-md p-4 space-y-4">
        <h1 className="text-2xl font-bold text-foreground">Rhythm</h1>

        <Tabs defaultValue="daily" className="w-full">
          <TabsList className="grid w-full grid-cols-4 h-9">
            <TabsTrigger value="daily" className="text-xs">Daily</TabsTrigger>
            <TabsTrigger value="weekly" className="text-xs">Weekly</TabsTrigger>
            <TabsTrigger value="monthly" className="text-xs">Monthly</TabsTrigger>
            <TabsTrigger value="quarterly" className="text-xs">Quarterly</TabsTrigger>
          </TabsList>

          <TabsContent value="daily" className="space-y-3 mt-3">
            <EnergyLogger cycleDay={cycleDay} variant="morning" />
            <EnergyLogger cycleDay={cycleDay} variant="evening" />
            <DailyReflectionCard />
            {/* Cycle week rhythm — below check-in and reflections.
                Expanded by default on period week, collapsed otherwise. */}
            <CurrentWeekRhythm cycleDay={cycleDay} defaultCollapsed={!isPeriodWeek} />
          </TabsContent>

          <TabsContent value="weekly" className="space-y-3 mt-3">
            <TargetsCard cadence="weekly" />
            <WeeklyUpdateCard />
          </TabsContent>

          <TabsContent value="monthly" className="space-y-3 mt-3">
            <TargetsCard cadence="monthly" />
            <ReflectionCard kind="monthly" />
          </TabsContent>

          <TabsContent value="quarterly" className="space-y-3 mt-3">
            <TargetsCard cadence="quarterly" />
            <ReflectionCard kind="quarterly" />
          </TabsContent>
        </Tabs>
      </div>
      <BottomNav />
    </div>
  );
}
