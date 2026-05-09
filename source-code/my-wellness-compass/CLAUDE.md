# My Wellness Compass — Agent Guide

## What this app is

A personal wellness dashboard for a single user (no auth, demo-user mode). It tracks menstrual cycle phase, nutrition, water, sleep, energy, skincare, supplements, and to-dos — all tuned to where the user is in her cycle and her work schedule. An AI Coach tab lets her talk to a Gemini-backed assistant that can propose real changes to her settings.

---

## Tech stack

- **React 18 + TypeScript** via Vite (port 8080)
- **Tailwind CSS + shadcn/ui** (Radix primitives, `components.json`)
- **Supabase** (Postgres + Edge Functions) — project `mbaclsymrauogqnljfiu`
- **TanStack Query** for server state (used lightly; most data is fetched in `useEffect` directly)
- **React Router v6** for navigation
- **Recharts** for bar charts on Insights
- **Framer Motion** for animations
- **dnd-kit** for drag-and-drop (todo list)
- **Gemini 2.5 Flash** via Lovable AI gateway for the Coach and food analysis

---

## Running locally

```bash
cd "My Wellness Compass"
npm install --legacy-peer-deps
npm run dev          # http://localhost:8080
```

`.env` already contains `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`, and `VITE_SUPABASE_PROJECT_ID`. No extra setup needed for the frontend.

Edge functions run on Supabase and require `LOVABLE_API_KEY` set in the Supabase project dashboard.

---

## Deployment

### Infrastructure

| Service | URL / ID |
|---|---|
| **GitHub repo** | https://github.com/Kamayani16/my-wellness-compass (private) |
| **Supabase project** | `mbaclsymrauogqnljfiu` — https://supabase.com/dashboard/project/mbaclsymrauogqnljfiu |

### Run locally

```bash
npm run dev          # dev server at http://localhost:8080
```

### Production build (local preview)

```bash
npm run build        # outputs to dist/
npm run preview      # serves dist/ at http://localhost:4173
```

### Database migrations

New SQL migrations go in `supabase/migrations/` with filename format `YYYYMMDDHHMMSS_description.sql`.

To apply them, paste the SQL into the Supabase SQL editor:
> https://supabase.com/dashboard/project/mbaclsymrauogqnljfiu/sql/new

There is no `supabase db push` wired up — all migrations are applied manually via the dashboard.

### Add the app to iPhone (PWA)

The PWA can be served from any HTTPS origin. Run `npm run build`, then serve the `dist/` folder via any static host (e.g. a local ngrok tunnel or any static server). Then in Safari:

1. Open the served URL in **Safari**
2. Tap the **Share** button → **Add to Home Screen**
3. Tap **Add** — the app will appear on your home screen and open full-screen with no browser chrome

---

## Routes

| Path | Page | Description |
|---|---|---|
| `/` | `Dashboard` | Main daily view — cycle card, nutrition, water, check-in, overstim/high-energy |
| `/todo` | `Todo` | Daily to-do list with drag-and-drop, date strip |
| `/rhythm` | `Rhythm` | Energy logging + daily/weekly/monthly/quarterly reflections |
| `/coach` | `Coach` | AI chat with actionable proposals |
| `/insights` | `Insights` | 14-day water & calorie charts, overstim & high-energy patterns, reflections |
| `/settings` | `SettingsPage` | Profile, body metrics, office days, location, bedtime, reminders, cycle, customisations |

Navigation is always via `BottomNav` (5-tab bar fixed at bottom).

---

## No authentication

There is no login. All Supabase queries use a hardcoded UUID:

```ts
// src/lib/demoUser.ts
export const DEMO_USER_ID = "00000000-0000-0000-0000-000000000001";
```

Every table row is scoped to this `user_id`. Adding real auth would mean replacing `DEMO_USER_ID` with `supabase.auth.getUser()`.

---

## Supabase database tables

| Table | Purpose |
|---|---|
| `profiles` | User settings: bedtime, water goal, office days, height/weight/age, location (lat/lng/city), salon interval |
| `daily_logs` | Per-day water glasses + mindfulness minutes |
| `meals` | Per-meal nutrition (calories, protein, carbs, fiber, sugar, fat, description, food_items JSON, image_url) |
| `energy_logs` | Morning + evening energy rating (1–5), note, cycle_day/week |
| `cycle_entries` | Period start dates with optional cycle_length and end_date |
| `overstim_events` | Each "Too much" activation with inferred tags, cycle phase, source, is_office_day |
| `high_energy_events` | Each "Feeling great" capture with intent, cycle phase, time of day |
| `coach_conversations` | Chat threads with title + timestamps |
| `coach_messages` | Messages per conversation (role, content, proposals JSON) |
| `reflections` | Daily/monthly/quarterly reflection answers (JSON blob) |
| `weekly_updates` | Weekly produced/blockers/next-week fields |
| `salon_visits` | Timestamps of salon visits |
| `seed_logs` | Seed cycling tracking per phase |

Types are auto-generated at `src/integrations/supabase/types.ts`.

---

## Supabase Edge Functions

### `coach-chat`
- **Model**: `google/gemini-2.5-flash` via `https://ai.gateway.lovable.dev`
- Receives `{ messages, context }` where `context` is a rich JSON snapshot (profile, cycle, meals, energy, catalogs of customisable items)
- Calls a `propose_changes` tool to return structured proposals the user can approve in the UI
- Has a Gemini quirk workaround: if the model returns empty content when calling a tool, a second plain-text call is made to get the reply
- Requires `LOVABLE_API_KEY` env var

### `analyze-food`
- **Model**: `google/gemini-2.5-flash` (multimodal)
- Receives `{ image?, mealType?, description? }` — either a base64 JPEG or text description
- Returns a JSON object: `{ description, calories, protein, carbs, fat, fiber, sugar, foodItems[] }`
- Calibrated for Indian/Western home cooking with conservative macros

### `infer-overstim-reason`
- Infers why the user hit overstimulation (tags like `office_commute`, `cycle_sensitive`, `poor_sleep`) using AI

---

## Cycle forecast system

`src/hooks/useCycleForecast.ts` — `getCycleForecast(lastPeriodStart, cycleLength, ctx)`

Five phases with hard-coded day ranges:
- **Menstrual** (days 1–5): low energy, rest
- **Follicular** (days 6–13): rising, creative
- **Ovulation** (days 14–16): peak energy
- **Early Luteal** (days 17–22): steady, focus
- **Late Luteal** (days 23–35): drained, sensitive

Each phase carries: energy forecast, mood, tips, eat suggestions, activity suggestion, meal suggestions (+ 3 alternatives per meal), and seed cycling seeds.

The forecast dynamically layers weather (rainy/hot/cold/pleasant) and office-day context on top of the base phase.

**Period confirmation guard**: if the predicted next-period date has passed and the user hasn't confirmed it started, `cycleDay` is frozen at `cycleLength` to avoid silently starting a new cycle on stale data.

---

## Customisation system

`src/lib/customizations.ts` — localStorage-backed overrides for todo tasks, skincare steps, and supplements.

```ts
// Domains: "skincare" | "supplements" | "todo" | "rhythm"
// localStorage keys: "custom:skincare", "custom:supplements", "custom:todo", "custom:rhythm"
setOverride(domain, id, { hidden?: true, label?: string, detail?: string })
loadOverrides(domain)  // returns OverrideMap
applyOverrides(items, overrides)  // filters hidden items, applies label/detail patches
```

Changes fire a `custom:changed` CustomEvent on `window` so all components re-render reactively.

The Coach applies proposals via `src/lib/coachProposals.ts` (`applyProposal`), which calls `setOverride` for todo/skincare/supplement changes and Supabase `.update()` for profile changes. It also fuzzy-resolves IDs the LLM may have hallucinated.

---

## Dashboard state machine

The dashboard has two mutually exclusive overlay modes:

1. **Freeze Mode** (`overstim.isActive`): hides all normal cards, shows `FreezeMode` component, suppresses SOS and High Energy buttons
2. **Focus Session** (`focus.isActive`): shows `FocusSessionBanner`, suppresses overstim auto-prompts

Overstimulation activates via:
- `OverstimSosButton` (manual "Too much")
- `OverstimAutoPrompt` (auto-detected from office day + cycle week + check-in state)
- Morning check-in answer of "overwhelmed"

High energy captures via `HighEnergyButton` → `HighEnergyCaptureSheet` with intent selection.

---

## Key hooks

| Hook | Location | What it does |
|---|---|---|
| `useOverstimulation` | `src/hooks/useOverstimulation.ts` | Manages overstim state (active, triggeredAt, 2h recheck) |
| `useFocusSession` | `src/hooks/useFocusSession.ts` | Focus timer state |
| `useCycleDay` | `src/hooks/useCycleDay.ts` | Fetches today's cycle day from Supabase |
| `useCycleForecast` | `src/hooks/useCycleForecast.ts` | Computes full cycle forecast (pure function) |
| `useTodoPlan` | `src/hooks/useTodoPlan.ts` | Today's and tomorrow's todo plan from localStorage |
| `useCustomizations` | `src/hooks/useCustomizations.ts` | Loads overrides, listens for `custom:changed` events |
| `useHiddenReminderCards` | `src/hooks/useHiddenReminderCards.ts` | Which reminder cards the user has dismissed |
| `useWaterReminder` | `src/hooks/useWaterReminder.ts` | Browser notification-based water reminders |
| `useWeather` | `src/hooks/useWeather.ts` | Fetches weather from Open-Meteo using profile lat/lng |
| `useTimeOfDay` | `src/hooks/useTimeOfDay.ts` | Returns "morning" / "afternoon" / "evening" / "night" |
| `useSleepCountdown` | `src/hooks/useSleepCountdown.ts` | Time until bedtime |
| `useLogoffCountdown` | `src/hooks/useLogoffCountdown.ts` | Time until work logoff (weekdays only) |

---

## `src/lib/` utilities

| File | Purpose |
|---|---|
| `cycleWeek.ts` | `cycleDayToWeek(day)` → 1–4 |
| `energyLevel.ts` | `deriveEnergyLevel({checkInEnergy, loggedAverage})` → "low"/"okay"/"high" |
| `nutritionTargets.ts` | Mifflin-St Jeor BMR → `calculateTargets(profile)` |
| `overstimSignals.ts` | `detectOverstimRisk({isOfficeDay, dayOfWeek, checkIn, cycleWeek})` → reason string or null |
| `reminderCards.ts` | Static list of dismissable reminder card IDs |
| `todoPlan.ts` / `todoSuggestions.ts` | localStorage todo plan structure + full catalog of possible tasks |
| `supplements.ts` | Supplement catalog per phase |
| `reflectionInsights.ts` | Derives insights from reflection data |
| `dailyQuote.ts` | Rotating daily quotes |
| `holidays.ts` | Indian public holidays list |
| `nextMealSuggestion.ts` | Next meal suggestion based on time + logged meals |

---

## Styling conventions

- Theme uses CSS variables (`hsl(var(--sky))`, `hsl(var(--peach))`, `hsl(var(--lavender))`, `hsl(var(--sage))`, `hsl(var(--sunshine))`) defined in `src/index.css`
- `CycleTheme` component (`src/components/CycleTheme.tsx`) sets a `data-cycle-phase` attribute on `<html>` so CSS can theme per phase
- Cards follow shadcn `Card/CardContent/CardHeader/CardTitle` pattern
- Max content width: `max-w-md` (mobile-first)
- Bottom padding `pb-20` / `pb-24` to clear the fixed `BottomNav`

---

## Common patterns

**Fetching data**: `useEffect` + `supabase.from(table).select()` + local `useState`. Not wrapped in TanStack Query (TanStack is available but used sparingly).

**Upsert pattern**: check if a row exists, then `update` or `insert` manually (no `upsert` shorthand).

**Dismissable cards**: `useHiddenReminderCards` stores dismissed card IDs in localStorage; `hiddenCards.has("card-id")` gates rendering.

**Coach proposals apply instantly** via `applyProposal()` on user click — no optimistic rollback, so proposals are idempotent where possible.

---

## Testing

```bash
npm test        # vitest run (single pass)
npm run test:watch
```

Tests live in `src/test/`. Only an example test exists currently.

---

## What the app does NOT have

- User authentication (single demo user only)
- Real-time subscriptions (all data is loaded once per page mount)
- Offline support / service worker
- Push notifications (only browser Notification API for water reminders)
- Image upload to storage (food images are sent as base64 to the edge function directly)
