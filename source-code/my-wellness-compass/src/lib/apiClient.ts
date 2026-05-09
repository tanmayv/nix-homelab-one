const BASE = (import.meta.env.VITE_API_URL as string | undefined) ?? "";

async function req<T>(path: string, opts?: RequestInit): Promise<T> {
  const res = await fetch(`${BASE}${path}`, {
    headers: { "Content-Type": "application/json" },
    ...opts,
  });
  if (!res.ok) {
    const text = await res.text().catch(() => res.statusText);
    throw new Error(text);
  }
  return res.json() as Promise<T>;
}

const get  = <T>(path: string) => req<T>(path);
const post = <T>(path: string, body: unknown) => req<T>(path, { method: "POST", body: JSON.stringify(body) });
const put  = <T>(path: string, body: unknown) => req<T>(path, { method: "PUT",  body: JSON.stringify(body) });
const patch = <T>(path: string, body: unknown) => req<T>(path, { method: "PATCH", body: JSON.stringify(body) });
const del  = <T>(path: string) => req<T>(path, { method: "DELETE" });

// ── Profile ──────────────────────────────────────────────────────────────────
export const getProfile = () => get<any>("/api/profile");
export const updateProfile = (data: Record<string, unknown>) => patch<any>("/api/profile", data);

// ── Daily logs ───────────────────────────────────────────────────────────────
export const getDailyLog  = (date: string) => get<any>(`/api/daily-log?date=${date}`);
export const getDailyLogs = (from: string) => get<any[]>(`/api/daily-log?from=${from}`);
export const upsertDailyLog = (data: { log_date: string; water_glasses?: number; mindfulness_minutes?: number; notes?: string }) =>
  put<any>("/api/daily-log", data);

// ── Meals ────────────────────────────────────────────────────────────────────
export const getMeals     = (date: string) => get<any[]>(`/api/meals?date=${date}`);
export const getMealRange = (from: string) => get<any[]>(`/api/meals?from=${from}`);
export const addMeal      = (data: Record<string, unknown>) => post<any>("/api/meals", data);
export const deleteMeal   = (id: string) => del<any>(`/api/meals/${id}`);

// ── Cycle entries ─────────────────────────────────────────────────────────────
export const getCycleEntries  = (limit = 12) => get<any[]>(`/api/cycle-entries?limit=${limit}`);
export const addCycleEntry    = (data: Record<string, unknown>) => post<any>("/api/cycle-entries", data);
export const updateCycleEntry = (id: string, data: Record<string, unknown>) => patch<any>(`/api/cycle-entries/${id}`, data);

// ── Energy logs ───────────────────────────────────────────────────────────────
export const getEnergyLog       = (date: string) => get<any>(`/api/energy-log?date=${date}`);
export const getLatestEnergyLog = () => get<any>("/api/energy-log/latest");
export const upsertEnergyLog    = (data: Record<string, unknown>) => put<any>("/api/energy-log", data);

// ── Reflections ───────────────────────────────────────────────────────────────
export const getReflection     = (kind: string, period_start: string) =>
  get<any>(`/api/reflections?kind=${encodeURIComponent(kind)}&period_start=${encodeURIComponent(period_start)}`);
export const getReflections    = (limit: number) => get<any[]>(`/api/reflections?limit=${limit}`);
export const getReflectionsSince = (from: string) => get<any[]>(`/api/reflections?from=${from}`);
export const upsertReflection  = (data: Record<string, unknown>) => put<any>("/api/reflections", data);

// ── Weekly updates ────────────────────────────────────────────────────────────
export const getWeeklyUpdate  = (week_start: string) => get<any>(`/api/weekly-updates?week_start=${week_start}`);
export const getWeeklyUpdates = (limit: number) => get<any[]>(`/api/weekly-updates?limit=${limit}`);
export const upsertWeeklyUpdate = (data: Record<string, unknown>) => put<any>("/api/weekly-updates", data);

// ── Todo states ───────────────────────────────────────────────────────────────
export const getTodoState  = (date: string) => get<any>(`/api/todo-state?date=${date}`);
export const getTodoStates = (from: string) => get<any[]>(`/api/todo-states/range?from=${from}`);
export const upsertTodoState = (state_date: string, day_state: unknown) =>
  put<any>("/api/todo-state", { state_date, day_state });

// ── Targets ───────────────────────────────────────────────────────────────────
export const getTargetState = (cadence: string, period_key: string) =>
  get<any>(`/api/targets?cadence=${encodeURIComponent(cadence)}&period_key=${encodeURIComponent(period_key)}`);
export const upsertTargetState = (cadence: string, period_key: string, completions: unknown) =>
  put<any>("/api/targets", { cadence, period_key, completions });

// ── Customizations ────────────────────────────────────────────────────────────
export const getCustomizations   = (domain: string) => get<any[]>(`/api/customizations?domain=${domain}`);
export const upsertCustomizations = (domain: string, rows: unknown[], keepIds: string[]) =>
  put<any>("/api/customizations", { domain, rows, keepIds });

// ── Events ────────────────────────────────────────────────────────────────────
export const getOverstimEvents       = (from: string) => get<any[]>(`/api/events/overstim?from=${from}`);
export const getRecentOverstimEvents = (limit: number) => get<any[]>(`/api/events/overstim?limit=${limit}`);
export const logOverstimEvent        = (data: Record<string, unknown>) => post<any>("/api/events/overstim", data);
export const getHighEnergyEvents     = (from: string) => get<any[]>(`/api/events/high-energy?from=${from}`);
export const logHighEnergyEvent      = (data: Record<string, unknown>) => post<any>("/api/events/high-energy", data);

// ── Salon visits ──────────────────────────────────────────────────────────────
export const getLatestSalonVisit = () => get<any>("/api/salon-visits/latest");
export const addSalonVisit       = (data: Record<string, unknown>) => post<any>("/api/salon-visits", data);
