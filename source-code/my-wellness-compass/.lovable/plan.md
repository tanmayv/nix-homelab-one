
## Delete the "Last 14 days" heatmap

Remove the unhelpful 14-day energy grid from the Rhythm page's Daily tab.

### Changes to `src/pages/Rhythm.tsx`
- Remove the `recentEnergy` state and the `useEffect` that fetches from `energy_logs`.
- Remove the entire `<Card>` block rendering "Last 14 days" inside the Daily tab.
- Remove now-unused imports: `useEffect`, `useState`, `supabase`, `DEMO_USER_ID`, `Card`, `CardContent`.

### Result
Daily tab becomes: morning logger → evening logger → daily reflection. Cleaner, more focused. Pattern visualization stays where it belongs (Insights page) once there's enough data to be meaningful.

No new files, no schema changes, no impact on other pages.
