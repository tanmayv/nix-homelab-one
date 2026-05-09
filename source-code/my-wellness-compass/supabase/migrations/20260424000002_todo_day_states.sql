create table if not exists todo_day_states (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null,
  state_date date not null,
  day_state  jsonb not null default '{}',
  updated_at timestamptz not null default now(),
  unique (user_id, state_date)
);
