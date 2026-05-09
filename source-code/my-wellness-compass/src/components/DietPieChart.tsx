import { PieChart, Pie, Cell, ResponsiveContainer, Legend, Tooltip } from "recharts";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Apple } from "lucide-react";

// Daily goals for 31F, sedentary/slow lifestyle (~1800 cal/day)
const DAILY_GOALS = {
  protein: 50, // grams
  carbs: 225,  // grams
  fiber: 25,   // grams
  sugar: 25,   // grams (limit)
};

const COLORS = {
  protein: "hsl(280, 45%, 65%)",  // lavender
  carbs: "hsl(200, 60%, 55%)",    // sky
  fiber: "hsl(150, 25%, 50%)",    // sage
  sugar: "hsl(20, 70%, 65%)",     // peach
};

interface DietPieChartProps {
  meals: Array<{
    protein_g?: number | null;
    carbs_g?: number | null;
    fiber_g?: number | null;
    sugar_g?: number | null;
  }>;
}

export function DietPieChart({ meals }: DietPieChartProps) {
  const totals = meals.reduce(
    (acc, m) => ({
      protein: acc.protein + (Number(m.protein_g) || 0),
      carbs: acc.carbs + (Number(m.carbs_g) || 0),
      fiber: acc.fiber + (Number(m.fiber_g) || 0),
      sugar: acc.sugar + (Number(m.sugar_g) || 0),
    }),
    { protein: 0, carbs: 0, fiber: 0, sugar: 0 }
  );

  const hasData = totals.protein + totals.carbs + totals.fiber + totals.sugar > 0;

  const pieData = [
    { name: "Protein", value: totals.protein, goal: DAILY_GOALS.protein, color: COLORS.protein },
    { name: "Carbs", value: totals.carbs, goal: DAILY_GOALS.carbs, color: COLORS.carbs },
    { name: "Fiber", value: totals.fiber, goal: DAILY_GOALS.fiber, color: COLORS.fiber },
    { name: "Sugar", value: totals.sugar, goal: DAILY_GOALS.sugar, color: COLORS.sugar },
  ];

  const goalData = pieData.map(d => ({
    ...d,
    percent: d.goal > 0 ? Math.round((d.value / d.goal) * 100) : 0,
  }));

  return (
    <Card className="bg-muted/50">
      <CardHeader className="pb-2 p-4">
        <CardTitle className="flex items-center gap-2 text-base">
          <Apple className="h-5 w-5 text-sage" />
          Diet Breakdown
        </CardTitle>
        <p className="text-xs text-muted-foreground">Goals for 31F · Slow & serendipity lifestyle</p>
      </CardHeader>
      <CardContent className="p-4 pt-0">
        {!hasData ? (
          <p className="text-sm text-muted-foreground text-center py-6">Log meals to see your diet breakdown</p>
        ) : (
          <>
            <ResponsiveContainer width="100%" height={180}>
              <PieChart>
                <Pie
                  data={pieData}
                  cx="50%"
                  cy="50%"
                  innerRadius={40}
                  outerRadius={70}
                  paddingAngle={3}
                  dataKey="value"
                >
                  {pieData.map((entry, i) => (
                    <Cell key={i} fill={entry.color} strokeWidth={0} />
                  ))}
                </Pie>
                <Tooltip
                  formatter={(value: number, name: string) => [`${value}g`, name]}
                  contentStyle={{ borderRadius: 8, fontSize: 12 }}
                />
                <Legend
                  formatter={(value: string) => <span className="text-xs">{value}</span>}
                />
              </PieChart>
            </ResponsiveContainer>
            <div className="grid grid-cols-2 gap-2 mt-2">
              {goalData.map(d => (
                <div key={d.name} className="flex items-center gap-2 text-xs">
                  <div className="h-2.5 w-2.5 rounded-full shrink-0" style={{ backgroundColor: d.color }} />
                  <span className="text-muted-foreground">{d.name}</span>
                  <span className="ml-auto font-medium">
                    {d.value}g
                    <span className="text-muted-foreground">/{d.goal}g</span>
                  </span>
                  <span className={`text-xs font-medium ${d.percent > 100 ? "text-destructive" : "text-sage"}`}>
                    {d.percent}%
                  </span>
                </div>
              ))}
            </div>
          </>
        )}
      </CardContent>
    </Card>
  );
}
