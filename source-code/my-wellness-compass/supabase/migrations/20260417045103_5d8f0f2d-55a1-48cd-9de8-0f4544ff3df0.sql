ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS office_days jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS city text DEFAULT 'Bengaluru',
  ADD COLUMN IF NOT EXISTS latitude numeric,
  ADD COLUMN IF NOT EXISTS longitude numeric;