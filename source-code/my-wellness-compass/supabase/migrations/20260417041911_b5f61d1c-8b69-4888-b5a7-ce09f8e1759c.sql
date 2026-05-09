ALTER TABLE public.cycle_entries DROP CONSTRAINT IF EXISTS cycle_entries_user_id_fkey;
ALTER TABLE public.daily_logs DROP CONSTRAINT IF EXISTS daily_logs_user_id_fkey;
ALTER TABLE public.meals DROP CONSTRAINT IF EXISTS meals_user_id_fkey;
ALTER TABLE public.salon_visits DROP CONSTRAINT IF EXISTS salon_visits_user_id_fkey;
ALTER TABLE public.seed_logs DROP CONSTRAINT IF EXISTS seed_logs_user_id_fkey;

-- RLS policies use auth.uid() but app is auth-less; make tables openly accessible to the demo user.
DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can insert own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
CREATE POLICY "Demo profile access" ON public.profiles FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Users can view own cycles" ON public.cycle_entries;
DROP POLICY IF EXISTS "Users can insert own cycles" ON public.cycle_entries;
DROP POLICY IF EXISTS "Users can update own cycles" ON public.cycle_entries;
DROP POLICY IF EXISTS "Users can delete own cycles" ON public.cycle_entries;
CREATE POLICY "Demo cycle access" ON public.cycle_entries FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Users can view own logs" ON public.daily_logs;
DROP POLICY IF EXISTS "Users can insert own logs" ON public.daily_logs;
DROP POLICY IF EXISTS "Users can update own logs" ON public.daily_logs;
DROP POLICY IF EXISTS "Users can delete own logs" ON public.daily_logs;
CREATE POLICY "Demo daily_logs access" ON public.daily_logs FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Users can view own meals" ON public.meals;
DROP POLICY IF EXISTS "Users can insert own meals" ON public.meals;
DROP POLICY IF EXISTS "Users can update own meals" ON public.meals;
DROP POLICY IF EXISTS "Users can delete own meals" ON public.meals;
CREATE POLICY "Demo meals access" ON public.meals FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Users can view own salon visits" ON public.salon_visits;
DROP POLICY IF EXISTS "Users can insert own salon visits" ON public.salon_visits;
DROP POLICY IF EXISTS "Users can delete own salon visits" ON public.salon_visits;
CREATE POLICY "Demo salon access" ON public.salon_visits FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Users can view own seed logs" ON public.seed_logs;
DROP POLICY IF EXISTS "Users can insert own seed logs" ON public.seed_logs;
DROP POLICY IF EXISTS "Users can update own seed logs" ON public.seed_logs;
CREATE POLICY "Demo seeds access" ON public.seed_logs FOR ALL USING (true) WITH CHECK (true);