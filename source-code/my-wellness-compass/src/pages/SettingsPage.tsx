import { useEffect, useMemo, useState } from "react";
import * as api from "@/lib/apiClient";
import { BottomNav } from "@/components/BottomNav";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { useToast } from "@/hooks/use-toast";
import { useWaterReminder } from "@/hooks/useWaterReminder";
import { CycleSettings } from "@/components/CycleSettings";
import { CustomizePanel } from "@/components/CustomizePanel";
import { RemindersSettings } from "@/components/RemindersSettings";
import { Settings, Bell, Briefcase, MapPin, LogOut } from "lucide-react";
import { calculateTargets } from "@/lib/nutritionTargets";
import { getLogoffTime, setLogoffTime } from "@/hooks/useLogoffCountdown";

export default function SettingsPage() {
  const { toast } = useToast();

  const [bedtime, setBedtime] = useState("22:30");
  const [wakeTime, setWakeTime] = useState("07:00");
  const [logoffTime, setLogoffTimeState] = useState(() => getLogoffTime().slice(0, 5));
  const [waterInterval, setWaterInterval] = useState(60);
  const [waterGoal, setWaterGoal] = useState(8);
  const [salonInterval, setSalonInterval] = useState(25);
  const [heightCm, setHeightCm] = useState<string>("");
  const [weightKg, setWeightKg] = useState<string>("");
  const [age, setAge] = useState<string>("");
  const [activity, setActivity] = useState<string>("sedentary");
  const [officeDays, setOfficeDays] = useState<number[]>([]);
  const [city, setCity] = useState("Bengaluru");
  const [latitude, setLatitude] = useState<string>("");
  const [longitude, setLongitude] = useState<string>("");
  const [locating, setLocating] = useState(false);
  const [saving, setSaving] = useState(false);

  const [remindersEnabled, setRemindersEnabled] = useState(false);
  const { requestPermission, permissionGranted } = useWaterReminder(waterInterval, remindersEnabled);

  useEffect(() => {
    api.getProfile().then((data) => {
      if (data) {
        setBedtime(data.bedtime?.slice(0, 5) ?? "22:30");
        setWakeTime(data.wake_time?.slice(0, 5) ?? "07:00");
        setWaterInterval(data.water_reminder_interval_minutes ?? 60);
        setWaterGoal(data.daily_water_goal ?? 8);
        setSalonInterval(data.salon_interval_days ?? 25);
        setHeightCm(data.height_cm != null ? String(data.height_cm) : "");
        setWeightKg(data.weight_kg != null ? String(data.weight_kg) : "");
        setAge(data.age != null ? String(data.age) : "");
        setActivity(data.activity_level ?? "sedentary");
        setOfficeDays(Array.isArray(data.office_days) ? (data.office_days as number[]) : []);
        setCity(data.city ?? "Bengaluru");
        setLatitude(data.latitude != null ? String(data.latitude) : "");
        setLongitude(data.longitude != null ? String(data.longitude) : "");
      }
    }).catch(() => {});
  }, []);

  const previewTargets = useMemo(() => calculateTargets({
    height_cm: heightCm ? Number(heightCm) : null,
    weight_kg: weightKg ? Number(weightKg) : null,
    age: age ? Number(age) : null,
    activity_level: activity,
  }), [heightCm, weightKg, age, activity]);

  const toggleOfficeDay = (d: number) => {
    setOfficeDays(prev => prev.includes(d) ? prev.filter(x => x !== d) : [...prev, d].sort());
  };

  const useMyLocation = () => {
    if (!navigator.geolocation) {
      toast({ title: "Geolocation not supported", variant: "destructive" });
      return;
    }
    setLocating(true);
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLatitude(pos.coords.latitude.toFixed(4));
        setLongitude(pos.coords.longitude.toFixed(4));
        setLocating(false);
        toast({ title: "Location captured" });
      },
      () => {
        setLocating(false);
        toast({ title: "Couldn't get location", description: "Enter coordinates manually", variant: "destructive" });
      }
    );
  };

  const save = async () => {
    setSaving(true);
    try {
      await api.updateProfile({
        bedtime: bedtime + ":00",
        wake_time: wakeTime + ":00",
        water_reminder_interval_minutes: waterInterval,
        daily_water_goal: waterGoal,
        salon_interval_days: salonInterval,
        height_cm: heightCm ? Number(heightCm) : null,
        weight_kg: weightKg ? Number(weightKg) : null,
        age: age ? Number(age) : null,
        activity_level: activity,
        office_days: officeDays,
        city: city || null,
        latitude: latitude ? Number(latitude) : null,
        longitude: longitude ? Number(longitude) : null,
      });
      toast({ title: "Settings saved!" });
    } catch {
      toast({ title: "Couldn't save settings", variant: "destructive" });
    }
    setSaving(false);
  };

  return (
    <div className="min-h-screen pb-20 bg-background">
      <div className="mx-auto max-w-md p-4 space-y-4">
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <Settings className="h-6 w-6" /> Settings
        </h1>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base">Body Metrics</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div className="grid grid-cols-3 gap-2">
              <div>
                <label className="text-xs text-muted-foreground">Height (cm)</label>
                <Input type="number" value={heightCm} onChange={e => setHeightCm(e.target.value)} placeholder="162" />
              </div>
              <div>
                <label className="text-xs text-muted-foreground">Weight (kg)</label>
                <Input type="number" value={weightKg} onChange={e => setWeightKg(e.target.value)} placeholder="60" />
              </div>
              <div>
                <label className="text-xs text-muted-foreground">Age</label>
                <Input type="number" value={age} onChange={e => setAge(e.target.value)} placeholder="31" />
              </div>
            </div>
            <div>
              <label className="text-xs text-muted-foreground">Activity level</label>
              <Select value={activity} onValueChange={setActivity}>
                <SelectTrigger><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="sedentary">Sedentary (little exercise)</SelectItem>
                  <SelectItem value="light">Light (1–3 days/week)</SelectItem>
                  <SelectItem value="moderate">Moderate (3–5 days/week)</SelectItem>
                  <SelectItem value="active">Active (6–7 days/week)</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div className="rounded-lg bg-muted p-3 text-xs space-y-1">
              <p className="font-semibold mb-1">Your daily targets:</p>
              <p>{previewTargets.calories} cal · {previewTargets.protein}g protein · {previewTargets.carbs}g carbs</p>
              <p>{previewTargets.fiber}g fiber · {previewTargets.sugar}g sugar (max)</p>
            </div>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base flex items-center gap-2">
              <Briefcase className="h-4 w-4" /> Work Schedule
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <p className="text-xs text-muted-foreground">Tap days you go to office. Other days = WFH.</p>
            <div className="flex gap-1">
              {["S", "M", "T", "W", "T", "F", "S"].map((label, idx) => (
                <Button
                  key={idx}
                  type="button"
                  size="sm"
                  variant={officeDays.includes(idx) ? "default" : "outline"}
                  onClick={() => toggleOfficeDay(idx)}
                  className="flex-1 px-0"
                >
                  {label}
                </Button>
              ))}
            </div>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base flex items-center gap-2">
              <MapPin className="h-4 w-4" /> Location (for weather)
            </CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div>
              <label className="text-xs text-muted-foreground">City</label>
              <Input value={city} onChange={e => setCity(e.target.value)} placeholder="Bengaluru" />
            </div>
            <div className="grid grid-cols-2 gap-2">
              <div>
                <label className="text-xs text-muted-foreground">Latitude</label>
                <Input value={latitude} onChange={e => setLatitude(e.target.value)} placeholder="12.97" />
              </div>
              <div>
                <label className="text-xs text-muted-foreground">Longitude</label>
                <Input value={longitude} onChange={e => setLongitude(e.target.value)} placeholder="77.59" />
              </div>
            </div>
            <Button variant="outline" onClick={useMyLocation} disabled={locating} className="w-full">
              <MapPin className="h-4 w-4 mr-2" />
              {locating ? "Locating…" : "Use my current location"}
            </Button>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base">Sleep & Work Hours</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="text-xs text-muted-foreground">Wake up</label>
                <Input type="time" value={wakeTime} onChange={e => setWakeTime(e.target.value)} />
              </div>
              <div>
                <label className="text-xs text-muted-foreground">Bedtime</label>
                <Input type="time" value={bedtime} onChange={e => setBedtime(e.target.value)} />
              </div>
            </div>
            <p className="text-[11px] text-muted-foreground">
              Sleep budget = bedtime → wake up. Green ≥ 7h · Yellow 6–7h · Red &lt; 6h.
            </p>
            <div>
              <label className="text-xs text-muted-foreground flex items-center gap-1">
                <LogOut className="h-3 w-3" /> Work log off
              </label>
              <Input
                type="time"
                value={logoffTime}
                onChange={e => {
                  setLogoffTimeState(e.target.value);
                  setLogoffTime(e.target.value + ":00");
                }}
              />
            </div>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base">Water Reminders</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <label className="text-sm text-muted-foreground">Daily goal (glasses)</label>
            <Input type="number" min={1} max={20} value={waterGoal} onChange={e => setWaterGoal(Number(e.target.value))} />
            <label className="text-sm text-muted-foreground">Reminder interval (minutes)</label>
            <Input type="number" min={15} max={240} value={waterInterval} onChange={e => setWaterInterval(Number(e.target.value))} />
            <Button variant="outline" onClick={async () => { const ok = await requestPermission(); if (ok) setRemindersEnabled(true); }} className="w-full">
              <Bell className="h-4 w-4 mr-2" />
              {permissionGranted ? "Notifications enabled ✓" : "Enable water reminders"}
            </Button>
          </CardContent>
        </Card>

        <Card>
          <CardHeader className="pb-2">
            <CardTitle className="text-base">Salon Visits</CardTitle>
          </CardHeader>
          <CardContent className="space-y-3">
            <label className="text-sm text-muted-foreground">Reminder interval (days)</label>
            <Input type="number" min={7} max={90} value={salonInterval} onChange={e => setSalonInterval(Number(e.target.value))} />
          </CardContent>
        </Card>

        <Button onClick={save} className="w-full" disabled={saving}>
          {saving ? "Saving..." : "Save Settings"}
        </Button>

        <RemindersSettings />

        <CycleSettings />

        <CustomizePanel />
      </div>
      <BottomNav />
    </div>
  );
}
