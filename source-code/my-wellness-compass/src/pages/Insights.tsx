import { useEffect, useMemo, useState } from "react";
import * as api from "@/lib/apiClient";
import { BottomNav } from "@/components/BottomNav";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { BarChart, Bar, XAxis, YAxis, Tooltip, ResponsiveContainer } from "recharts";
import { format, subDays } from "date-fns";
import { BarChart3, NotebookPen, Compass, Telescope, CalendarCheck, AlertCircle, Sparkles } from "lucide-react";

const KIND_META: Record<string, { label: string; Icon: typeof NotebookPen; tone: string }> = {
  daily: { label: "Daily reflection", Icon: NotebookPen, tone: "text-sage" },
  monthly: { label: "Monthly check-in", Icon: Compass, tone: "text-peach" },
  quarterly: { label: "Quarterly review", Icon: Telescope, tone: "text-lavender" },
};

const TAG_LABELS: Record<string, string> = {
  office_commute: "Office commute",
  weekend_overload: "Weekend overload",
  low_energy: "Low energy",
  cycle_sensitive: "Cycle-sensitive phase",
  poor_sleep: "Poor sleep",
  dehydration: "Dehydration",
  packed_todo: "Packed to-do",
  social_overload: "Social overload",
  screen_fatigue: "Screen fatigue",
  hormonal: "Hormonal",
  unknown: "Unclear",
};

const INTENT_LABELS: Record<string, string> = {
  learn: "Learn",
  exercise: "Move",
  create: "Create",
  deepwork: "Deep work",
  social: "Connect",
  other: "Other",
};

export default function Insights() {
  const [logs, setLogs] = useState<any[]>([]);
  const [meals, setMeals] = useState<any[]>([]);
  const [reflections, setReflections] = useState<any[]>([]);
  const [weeklyUpdates, setWeeklyUpdates] = useState<any[]>([]);
  const [overstim, setOverstim] = useState<any[]>([]);
  const [highEnergy, setHighEnergy] = useState<any[]>([]);

  useEffect(() => {
    const from = format(subDays(new Date(), 13), "yyyy-MM-dd");
    const eventsFrom = format(subDays(new Date(), 29), "yyyy-MM-dd");
    Promise.all([
      api.getDailyLogs(from).catch(() => [] as any[]),
      api.getMealRange(from).catch(() => [] as any[]),
      api.getReflections(20).catch(() => [] as any[]),
      api.getWeeklyUpdates(8).catch(() => [] as any[]),
      api.getOverstimEvents(eventsFrom).catch(() => [] as any[]),
      api.getHighEnergyEvents(eventsFrom).catch(() => [] as any[]),
    ]).then(([logsData, mealsData, refData, weekData, overData, heData]) => {
      setLogs(logsData);
      setMeals(mealsData);
      setReflections(refData);
      setWeeklyUpdates(weekData);
      setOverstim(overData);
      setHighEnergy(heData);
    });
  }, []);

  const chartData = Array.from({ length: 14 }, (_, i) => {
    const date = format(subDays(new Date(), 13 - i), "yyyy-MM-dd");
    const log = logs.find(l => l.log_date === date);
    const dayMeals = meals.filter(m => m.log_date === date);
    return {
      date: format(new Date(date), "MMM d"),
      water: log?.water_glasses ?? 0,
      calories: dayMeals.reduce((s: number, m: any) => s + (m.calories ?? 0), 0),
    };
  });

  const nonEmpty = (v: unknown) => typeof v === "string" && v.trim().length > 0;

  const overstimStats = useMemo(() => {
    const tagCounts: Record<string, number> = {};
    let officeCount = 0;
    let weekendCount = 0;
    overstim.forEach((e: any) => {
      (e.inferred_tags ?? []).forEach((t: string) => {
        tagCounts[t] = (tagCounts[t] ?? 0) + 1;
      });
      if (e.is_office_day) officeCount += 1;
      if (e.is_weekend) weekendCount += 1;
    });
    const topTags = Object.entries(tagCounts)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 4);
    return { topTags, officeCount, weekendCount, total: overstim.length };
  }, [overstim]);

  const highEnergyStats = useMemo(() => {
    const intentCounts: Record<string, number> = {};
    const weekCounts: Record<number, number> = {};
    const slotCounts = { morning: 0, midday: 0, afternoon: 0, evening: 0 };
    highEnergy.forEach((e: any) => {
      if (e.intent) intentCounts[e.intent] = (intentCounts[e.intent] ?? 0) + 1;
      if (e.cycle_week) weekCounts[e.cycle_week] = (weekCounts[e.cycle_week] ?? 0) + 1;
      const hr = new Date(e.triggered_at).getHours();
      if (hr < 11) slotCounts.morning += 1;
      else if (hr < 14) slotCounts.midday += 1;
      else if (hr < 18) slotCounts.afternoon += 1;
      else slotCounts.evening += 1;
    });
    const topIntents = Object.entries(intentCounts)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 4);
    const topSlot = (Object.entries(slotCounts) as [keyof typeof slotCounts, number][])
      .sort((a, b) => b[1] - a[1])[0];
    const topWeek = Object.entries(weekCounts)
      .sort((a, b) => b[1] - a[1])[0];
    return {
      total: highEnergy.length,
      topIntents,
      slotCounts,
      topSlot: topSlot && topSlot[1] > 0 ? topSlot[0] : null,
      topWeek: topWeek ? Number(topWeek[0]) : null,
    };
  }, [highEnergy]);

  return (
    <div className="min-h-screen pb-20 bg-background">
      <div className="mx-auto max-w-md p-4 space-y-4">
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <BarChart3 className="h-6 w-6 text-primary" /> Insights
        </h1>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base">Water Intake (14 days)</CardTitle>
          </CardHeader>
          <CardContent>
            <ResponsiveContainer width="100%" height={180}>
              <BarChart data={chartData}>
                <XAxis dataKey="date" tick={{ fontSize: 10 }} />
                <YAxis tick={{ fontSize: 10 }} />
                <Tooltip />
                <Bar dataKey="water" fill="hsl(var(--sky))" radius={[4, 4, 0, 0]} />
              </BarChart>
            </ResponsiveContainer>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base">Calories (14 days)</CardTitle>
          </CardHeader>
          <CardContent>
            <ResponsiveContainer width="100%" height={180}>
              <BarChart data={chartData}>
                <XAxis dataKey="date" tick={{ fontSize: 10 }} />
                <YAxis tick={{ fontSize: 10 }} />
                <Tooltip />
                <Bar dataKey="calories" fill="hsl(var(--peach))" radius={[4, 4, 0, 0]} />
              </BarChart>
            </ResponsiveContainer>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base flex items-center gap-2">
              <AlertCircle className="h-4 w-4 text-lavender" /> Overstim patterns (30 days)
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            {overstim.length === 0 ? (
              <p className="text-xs text-muted-foreground">
                No freeze-mode events yet. When you tap "Too much" on the dashboard, I'll log it here with a guess at why — and you'll start seeing patterns.
              </p>
            ) : (
              <>
                <div className="flex flex-wrap gap-2 text-xs">
                  <div className="px-2.5 py-1 rounded-md bg-muted">
                    <span className="font-semibold">{overstimStats.total}</span> events
                  </div>
                  {overstimStats.officeCount > 0 && (
                    <div className="px-2.5 py-1 rounded-md bg-muted">
                      <span className="font-semibold">{overstimStats.officeCount}</span> office days
                    </div>
                  )}
                  {overstimStats.weekendCount > 0 && (
                    <div className="px-2.5 py-1 rounded-md bg-muted">
                      <span className="font-semibold">{overstimStats.weekendCount}</span> weekends
                    </div>
                  )}
                </div>

                {overstimStats.topTags.length > 0 && (
                  <div>
                    <p className="text-[11px] text-muted-foreground mb-1.5">Most common reasons</p>
                    <div className="flex flex-wrap gap-1.5">
                      {overstimStats.topTags.map(([tag, count]) => (
                        <span
                          key={tag}
                          className="text-[11px] px-2 py-0.5 rounded-full bg-lavender/15 text-foreground/80"
                        >
                          {TAG_LABELS[tag] ?? tag} · {count}
                        </span>
                      ))}
                    </div>
                  </div>
                )}

                <div className="space-y-2 pt-1">
                  <p className="text-[11px] text-muted-foreground">Recent</p>
                  {overstim.slice(0, 5).map((e: any) => (
                    <div key={e.id} className="border-l-2 border-lavender/40 pl-3 space-y-0.5">
                      <p className="text-[10px] text-muted-foreground">
                        {format(new Date(e.triggered_at), "EEE MMM d, h:mm a")} · via {e.source}
                        {e.cycle_phase ? ` · ${e.cycle_phase}` : ""}
                      </p>
                      {e.inferred_reason && (
                        <p className="text-xs text-foreground/85">{e.inferred_reason}</p>
                      )}
                    </div>
                  ))}
                </div>
              </>
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base flex items-center gap-2">
              <Sparkles className="h-4 w-4 text-sunshine" /> High-energy patterns (30 days)
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            {highEnergy.length === 0 ? (
              <p className="text-xs text-muted-foreground">
                Tap "Feeling great" on the dashboard when you feel a surge. We'll log it here so you can spot when your peak windows tend to land.
              </p>
            ) : (
              <>
                <div className="flex flex-wrap gap-2 text-xs">
                  <div className="px-2.5 py-1 rounded-md bg-sunshine-light/70">
                    <span className="font-semibold">{highEnergyStats.total}</span> surges
                  </div>
                  {highEnergyStats.topSlot && (
                    <div className="px-2.5 py-1 rounded-md bg-sunshine-light/70">
                      Mostly <span className="font-semibold capitalize">{highEnergyStats.topSlot}</span>
                    </div>
                  )}
                  {highEnergyStats.topWeek && (
                    <div className="px-2.5 py-1 rounded-md bg-sunshine-light/70">
                      Peak in <span className="font-semibold">cycle wk {highEnergyStats.topWeek}</span>
                    </div>
                  )}
                </div>

                {highEnergyStats.topIntents.length > 0 && (
                  <div>
                    <p className="text-[11px] text-muted-foreground mb-1.5">What you channelled it into</p>
                    <div className="flex flex-wrap gap-1.5">
                      {highEnergyStats.topIntents.map(([intent, count]) => (
                        <span
                          key={intent}
                          className="text-[11px] px-2 py-0.5 rounded-full bg-sunshine/15 text-foreground/80"
                        >
                          {INTENT_LABELS[intent] ?? intent} · {count}
                        </span>
                      ))}
                    </div>
                  </div>
                )}

                <div className="space-y-2 pt-1">
                  <p className="text-[11px] text-muted-foreground">Recent</p>
                  {highEnergy.slice(0, 5).map((e: any) => (
                    <div key={e.id} className="border-l-2 border-sunshine/40 pl-3 space-y-0.5">
                      <p className="text-[10px] text-muted-foreground">
                        {format(new Date(e.triggered_at), "EEE MMM d, h:mm a")}
                        {e.cycle_phase ? ` · ${e.cycle_phase}` : ""}
                      </p>
                      {e.intent && (
                        <p className="text-xs text-foreground/85">
                          Channelled into {INTENT_LABELS[e.intent] ?? e.intent}
                        </p>
                      )}
                    </div>
                  ))}
                </div>
              </>
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base flex items-center gap-2">
              <NotebookPen className="h-4 w-4 text-sage" /> Recent reflections
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            {reflections.length === 0 ? (
              <p className="text-xs text-muted-foreground">
                Save a daily, monthly or quarterly reflection on the Rhythm tab — it'll show up here.
              </p>
            ) : (
              reflections.map((r) => {
                const meta = KIND_META[r.kind] ?? KIND_META.daily;
                const Icon = meta.Icon;
                const answers = (r.answers as Record<string, string>) ?? {};
                const entries = Object.entries(answers).filter(([, v]) => nonEmpty(v));
                if (entries.length === 0) return null;
                return (
                  <div key={r.id} className="border-l-2 border-border pl-3 space-y-1">
                    <div className="flex items-center gap-2">
                      <Icon className={`h-3.5 w-3.5 ${meta.tone}`} />
                      <p className="text-xs font-semibold">{meta.label}</p>
                      <span className="text-[10px] text-muted-foreground">
                        {format(new Date(r.period_start), "MMM d, yyyy")}
                      </span>
                    </div>
                    {entries.map(([k, v]) => (
                      <p key={k} className="text-xs text-foreground/80">
                        <span className="text-muted-foreground capitalize">{k}: </span>
                        {v}
                      </p>
                    ))}
                  </div>
                );
              })
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base flex items-center gap-2">
              <CalendarCheck className="h-4 w-4 text-sky" /> Recent weekly updates
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            {weeklyUpdates.length === 0 ? (
              <p className="text-xs text-muted-foreground">No weekly updates saved yet.</p>
            ) : (
              weeklyUpdates.map((w) => {
                const fields = [
                  ["Produced", w.produced],
                  ["Blockers", w.blockers],
                  ["Next week", w.next_week],
                ].filter(([, v]) => nonEmpty(v));
                if (fields.length === 0) return null;
                return (
                  <div key={w.id} className="border-l-2 border-border pl-3 space-y-1">
                    <p className="text-[10px] text-muted-foreground">
                      Week of {format(new Date(w.week_start), "MMM d, yyyy")}
                    </p>
                    {fields.map(([k, v]) => (
                      <p key={k as string} className="text-xs text-foreground/80">
                        <span className="text-muted-foreground">{k}: </span>
                        {v as string}
                      </p>
                    ))}
                  </div>
                );
              })
            )}
          </CardContent>
        </Card>
      </div>
      <BottomNav />
    </div>
  );
}
