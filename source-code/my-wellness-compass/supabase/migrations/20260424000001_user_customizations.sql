create table if not exists user_customizations (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null,
  domain     text not null,
  item_id    text not null,
  hidden     boolean not null default false,
  label      text,
  detail     text,
  updated_at timestamptz not null default now(),
  unique (user_id, domain, item_id)
);
