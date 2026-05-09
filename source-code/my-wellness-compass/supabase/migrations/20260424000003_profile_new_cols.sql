alter table profiles
  add column if not exists hidden_reminder_cards jsonb not null default '["salon"]',
  add column if not exists logoff_time text not null default '18:00:00';
