CREATE TABLE public.overstim_events (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID NOT NULL,
  event_date DATE NOT NULL DEFAULT CURRENT_DATE,
  triggered_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  source TEXT NOT NULL,
  cycle_week INTEGER,
  cycle_day INTEGER,
  cycle_phase TEXT,
  is_office_day BOOLEAN,
  is_weekend BOOLEAN,
  morning_energy INTEGER,
  inferred_reason TEXT,
  inferred_tags JSONB DEFAULT '[]'::jsonb,
  context_snapshot JSONB,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now()
);

ALTER TABLE public.overstim_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Demo overstim events access"
ON public.overstim_events
FOR ALL
USING (true)
WITH CHECK (true);

CREATE INDEX idx_overstim_events_user_date ON public.overstim_events(user_id, event_date DESC);