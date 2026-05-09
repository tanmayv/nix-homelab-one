create table if not exists target_states (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null,
  cadence    text not null,
  period_key text not null,
  completions jsonb not null default '{}',
  updated_at  timestamptz not null default now(),
  unique (user_id, cadence, period_key)
);
