# PWA + Supabase Migration Tasks

## How to use this file
Work through tasks top to bottom within each phase. Check off `[ ]` → `[x]` as you go.
Each task lists the exact files to touch and the SQL/code changes needed.

---

## Phase A — PWA Setup

### A1. Install vite-plugin-pwa
- [ ] Run: `npm install -D vite-plugin-pwa`
- [ ] Confirm it appears in `package.json` devDependencies

---

### A2. Configure vite.config.ts with the PWA plugin
- [ ] Edit `vite.config.ts` — import `VitePWA` from `vite-plugin-pwa` and add to `plugins`:

```ts
import { VitePWA } from "vite-plugin-pwa";

// inside defineConfig plugins array:
VitePWA({
  registerType: "autoUpdate",
  includeAssets: ["favicon.ico", "icons/*.png"],
  manifest: {
    name: "My Wellness Compass",
    short_name: "Compass",
    description: "Personal wellness dashboard tuned to your cycle",
    start_url: "/",
    display: "standalone",
    orientation: "portrait",
    background_color: "#ffffff",
    theme_color: "#a78bfa",   // match --primary in index.css
    icons: [
      { src: "/icons/icon-192.png",  sizes: "192x192",  type: "image/png" },
      { src: "/icons/icon-512.png",  sizes: "512x512",  type: "image/png" },
      { src: "/icons/icon-512.png",  sizes: "512x512",  type: "image/png", purpose: "maskable" },
    ],
  },
  workbox: {
    globPatterns: ["**/*.{js,css,html,ico,png,svg,woff2}"],
    runtimeCaching: [
      {
        // cache Open-Meteo weather calls for 1 hour
        urlPattern: /^https:\/\/api\.open-meteo\.com\//,
        handler: "StaleWhileRevalidate",
        options: { cacheName: "weather-cache", expiration: { maxAgeSeconds: 3600 } },
      },
    ],
  },
})
```

---

### A3. Generate app icons
- [ ] Create a source icon (1024×1024 PNG with the compass design / logo)
- [ ] Generate the following sizes and place in `public/icons/`:
  - `icon-192.png` — 192×192
  - `icon-512.png` — 512×512
  - `apple-touch-icon.png` — 180×180 (no rounded corners — iOS applies them)
- [ ] Tools: use [Squoosh](https://squoosh.app), Figma export, or a favicon generator like `pwa-asset-generator`:
  ```bash
  npx pwa-asset-generator source-icon.png public/icons --index index.html --manifest public/manifest.json
  ```

---

### A4. Update index.html for iOS
- [ ] Replace the current `<title>` and placeholder metas:

```html
<title>My Wellness Compass</title>
<meta name="description" content="Personal wellness dashboard tuned to your cycle" />

<!-- PWA / iOS -->
<meta name="mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-status-bar-style" content="default" />
<meta name="apple-mobile-web-app-title" content="Compass" />
<meta name="theme-color" content="#a78bfa" />

<!-- Icons -->
<link rel="icon" type="image/png" sizes="192x192" href="/icons/icon-192.png" />
<link rel="apple-touch-icon" href="/icons/apple-touch-icon.png" />

<!-- Remove all the Lovable og:/twitter: tags or replace with your own -->
```

- [ ] Add iOS splash screen links for the iPhone sizes you care about (optional but polished).
  - `pwa-asset-generator` above can auto-generate and inject these.

---

### A5. Add an "Install" hint banner in the app
iOS Safari does not show an automatic install prompt — the user must find "Add to Home Screen" themselves. Add a one-time dismissable banner that explains this.

- [ ] Create `src/components/InstallBanner.tsx`:
  - Detect iOS: `navigator.userAgent` contains `iPhone` or `iPad`
  - Detect already installed: `window.navigator.standalone === true`
  - Show banner only when: iOS + not standalone + not previously dismissed
  - Dismiss stores `"install-banner:dismissed"` in localStorage (this one is fine to leave there — it's a one-time UI hint)
  - Text: *"Tap the Share button then 'Add to Home Screen' to install Compass as an app"*

- [ ] Mount `<InstallBanner />` in `src/App.tsx` above `<AppRoutes />`

---

### A6. Test PWA locally
- [ ] Run `npm run build && npm run preview`
- [ ] Open Chrome DevTools → Application → Service Workers — confirm registration
- [ ] Open Application → Manifest — confirm icons and display mode load correctly
- [ ] Check Lighthouse PWA audit (scores should all be green)

---

---

## Phase B — Supabase Migration (localStorage → cloud)

Each task follows this pattern:
1. Create the Supabase table (run SQL in Supabase dashboard → SQL Editor)
2. Update the frontend to read/write Supabase instead of localStorage

---

### B1. Migrate customizations (hide/rename overrides)

**What**: The `custom:skincare`, `custom:supplements`, `custom:todo`, `custom:rhythm` localStorage keys. These hold the user's Coach-applied and manual overrides.

**New table SQL** — run in Supabase SQL Editor:
```sql
create table user_customizations (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null,
  domain      text not null,   -- 'skincare' | 'supplements' | 'todo' | 'rhythm'
  item_id     text not null,
  hidden      boolean not null default false,
  label       text,
  detail      text,
  updated_at  timestamptz not null default now(),
  unique (user_id, domain, item_id)
);
```

**Files to update**:
- `src/lib/customizations.ts`
  - Replace `loadOverrides(domain)` → query `user_customizations` where `user_id = DEMO_USER_ID AND domain = domain`, build and return an `OverrideMap`
  - Replace `saveOverrides(domain, map)` → upsert all entries in the map; delete rows missing from the map
  - `setOverride` and `resetOverride` can call the new async versions
  - Make functions async — callers already handle async in `coachProposals.ts`
  - Keep the `custom:changed` CustomEvent dispatch so components re-render
- `src/hooks/useCustomizations.ts`
  - Switch initial load from localStorage to a `supabase.from("user_customizations")` query
- `src/lib/coachProposals.ts`
  - `applyProposal` already calls `setOverride` — no logic change needed once `customizations.ts` is updated

**Migration of existing data** (one-time, run in browser console after deploying):
```ts
// Paste in browser console to push existing localStorage overrides to Supabase
["skincare","supplements","todo","rhythm"].forEach(domain => {
  const raw = localStorage.getItem(`custom:${domain}`);
  if (!raw) return;
  const map = JSON.parse(raw);
  Object.entries(map).forEach(([item_id, override]) => {
    supabase.from("user_customizations").upsert({
      user_id: "00000000-0000-0000-0000-000000000001",
      domain, item_id, ...override
    }, { onConflict: "user_id,domain,item_id" });
  });
});
```

---

### B2. Migrate todo day state

**What**: The `todo:YYYY-MM-DD` keys. Each stores `{ completedIds: string[], customTasks: Task[], hiddenIds: string[] }` for one day.

**New table SQL**:
```sql
create table todo_day_states (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null,
  state_date    date not null,
  completed_ids jsonb not null default '[]',
  custom_tasks  jsonb not null default '[]',
  hidden_ids    jsonb not null default '[]',
  updated_at    timestamptz not null default now(),
  unique (user_id, state_date)
);
```

**Files to update**:
- `src/components/TodoList.tsx`
  - Replace `localStorage.getItem(`todo:${date}`)` with a `supabase.from("todo_day_states").select("*")` query on mount
  - Replace `localStorage.setItem(`todo:${date}`, ...)` with `.upsert({ user_id, state_date: date, ...state }, { onConflict: "user_id,state_date" })`
  - Add a loading state to avoid flicker on first paint
- `src/components/TodoDateStrip.tsx`
  - Currently scans all localStorage keys to find days with activity — replace with a Supabase query:
    ```ts
    supabase.from("todo_day_states")
      .select("state_date, completed_ids, custom_tasks")
      .eq("user_id", DEMO_USER_ID)
      .gte("state_date", format(subDays(new Date(), 30), "yyyy-MM-dd"))
    ```
- `src/lib/todoPlan.ts` and `src/hooks/useTodoPlan.ts`
  - These read the same localStorage keys to show today/tomorrow's plan on the Dashboard
  - Update to query `todo_day_states` instead
  - Note: `useTodoPlan` is called on Dashboard mount — make it async with a loading state

**Migration of existing data**:
```ts
// In browser console — push existing todo state to Supabase
for (let i = 0; i < localStorage.length; i++) {
  const key = localStorage.key(i);
  if (!key?.startsWith("todo:")) continue;
  const date = key.replace("todo:", "");
  const state = JSON.parse(localStorage.getItem(key));
  supabase.from("todo_day_states").upsert({
    user_id: "00000000-0000-0000-0000-000000000001",
    state_date: date,
    completed_ids: state.completedIds ?? [],
    custom_tasks: state.customTasks ?? [],
    hidden_ids: state.hiddenIds ?? [],
  }, { onConflict: "user_id,state_date" });
}
```

---

### B3. Migrate hidden reminder cards

**What**: The `reminder-cards:hidden` key — which dashboard cards the user has turned off.

**Approach**: Add a column to the existing `profiles` table rather than a new table (it's a single array per user).

**SQL**:
```sql
alter table profiles
  add column if not exists hidden_reminder_cards jsonb not null default '["salon"]';
```
(`"salon"` is the only card that's off-by-default, matching the current `defaultOn: false` logic.)

**Files to update**:
- `src/lib/reminderCards.ts`
  - `loadHiddenReminderCards()` → async, reads `profiles.hidden_reminder_cards` for `DEMO_USER_ID`
  - `saveHiddenReminderCards(hidden)` → async, updates `profiles.hidden_reminder_cards`
  - `toggleReminderCard` → calls the async save
- `src/hooks/useHiddenReminderCards.ts`
  - Change initial load to await the async version; keep the `reminder-cards:changed` event for same-tab reactivity

---

### B4. Migrate target completion state

**What**: The `targets:weekly:YYYY-MM-DD`, `targets:monthly:YYYY-MM`, `targets:quarterly:YYYY-QN` keys — which rhythm targets the user has ticked this period.

**New table SQL**:
```sql
create table target_states (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null,
  cadence     text not null,   -- 'weekly' | 'monthly' | 'quarterly'
  period_key  text not null,   -- e.g. '2026-04-20', '2026-04', '2026-Q2'
  completions jsonb not null default '{}',  -- { "w-work": true, "w-self": false }
  updated_at  timestamptz not null default now(),
  unique (user_id, cadence, period_key)
);
```

**Files to update**:
- `src/lib/targets.ts`
  - `loadTargetState(cadence)` → async, queries `target_states` where `user_id = DEMO_USER_ID AND cadence = cadence AND period_key = periodKey(cadence)`; returns `completions` object or `{}`
  - `saveTargetState(cadence, state)` → async, upserts the row
- `src/components/TargetsCard.tsx`
  - Await the async load on mount; add a brief loading skeleton

---

### B5. Migrate logoff time preference

**What**: The `logoff-time` key — the user's custom work end time (default `18:00:00`).

**Approach**: Add a column to `profiles` (it's a single user preference).

**SQL**:
```sql
alter table profiles
  add column if not exists logoff_time text not null default '18:00:00';
```

**Files to update**:
- `src/hooks/useLogoffCountdown.ts`
  - `getLogoffTime()` → async, reads `profiles.logoff_time` for `DEMO_USER_ID`; falls back to `'18:00:00'`
  - `setLogoffTime(time)` → async, updates `profiles.logoff_time`
- `src/pages/SettingsPage.tsx`
  - Add a "Work logoff time" `<Input type="time">` field alongside the existing bedtime field
  - Load and save via the updated hook

---

### B6. Update Supabase TypeScript types

After adding the new tables and columns:
- [ ] In the Supabase dashboard → Settings → API → copy the updated types
- [ ] Replace `src/integrations/supabase/types.ts` with the new generated file

Or run the Supabase CLI:
```bash
npx supabase gen types typescript --project-id mbaclsymrauogqnljfiu > src/integrations/supabase/types.ts
```

---

### B7. Smoke test on iPhone after migration
- [ ] Open the deployed URL in iPhone Safari
- [ ] Add to Home Screen
- [ ] Open as PWA — verify it loads in standalone mode (no Safari address bar)
- [ ] Complete the morning check-in, add a meal, tick a supplement — reload and confirm data persists
- [ ] Open Coach, send a message, apply a proposal — reload and confirm the override is still applied
- [ ] Tick a weekly target on the Rhythm tab — reload and confirm the tick survives
- [ ] Simulate the "7-day loss" scenario: go to Settings → Safari → Clear History and Website Data → reopen PWA — customizations, todos, and targets should all still be there (they're now in Supabase)

---

## What stays in localStorage (intentionally)

These are all ephemeral, date-scoped, or acceptable to lose on a device reset:

| Key | Why it's fine to leave |
|---|---|
| `checkin:YYYY-MM-DD` | Today's morning check-in; expires daily |
| `glasses:YYYY-MM-DD` | Today's glasses reminder dismissed; expires daily |
| `mindfulness:YYYY-MM-DD` | Today's mindfulness ticks; low stakes |
| `skincare:YYYY-MM-DD` | Today's skincare completions; low stakes |
| `supplements:YYYY-MM-DD` | Today's supplement ticks; low stakes |
| `overstim:*` | Active 2-hour freeze window; fine to lose on reload |
| `focus:session` | Active focus timer; fine to lose on reload |
| `period-confirm:snoozedUntil` | Snooze lasts until midnight at most |
| `weather:cache:*` | 1-hour weather cache; refetches automatically |
| `install-banner:dismissed` | One-time UI hint; fine to reset |
| `pause-reset-YYYY-MM-DD` | Scorecard pause; daily scope |
