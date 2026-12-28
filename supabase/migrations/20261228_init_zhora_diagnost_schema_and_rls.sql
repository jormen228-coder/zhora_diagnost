-- Жора Диагност — Базовая схема PostgreSQL и политики Row Level Security (Supabase).
-- Применено в проекте `zhora-diagnost` (eu-central-1).

create or replace function public.handle_updated_at()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table if not exists public.app_status (
  id integer primary key check (id = 1),
  min_version text not null default '1.0.0',
  maintenance_mode boolean not null default false,
  updated_at timestamptz not null default now()
);

insert into public.app_status (id, min_version, maintenance_mode)
values (1, '1.0.0', false)
on conflict (id) do nothing;

alter table public.app_status enable row level security;
alter table public.app_status force row level security;
revoke all on public.app_status from anon, authenticated;
grant select on public.app_status to anon, authenticated;

create policy app_status_read_all
  on public.app_status
  for select
  to anon, authenticated
  using (true);

create table if not exists public.vehicles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vin text not null check (char_length(vin) between 5 and 32),
  name text not null check (char_length(name) between 1 and 120),
  engine_code text not null default '',
  gearbox_code text not null default '',
  plate_number text not null default 'Не указан',
  last_oil_change_km integer not null default 0 check (last_oil_change_km >= 0),
  last_dsg_oil_change_km integer not null default 0 check (last_dsg_oil_change_km >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, vin)
);

create index if not exists vehicles_user_id_idx on public.vehicles (user_id);

drop trigger if exists vehicles_set_updated_at on public.vehicles;
create trigger vehicles_set_updated_at
  before update on public.vehicles
  for each row execute function public.handle_updated_at();

alter table public.vehicles enable row level security;
alter table public.vehicles force row level security;
revoke all on public.vehicles from anon;
grant select, insert, update, delete on public.vehicles to authenticated;

create policy vehicles_select_own on public.vehicles for select to authenticated using ((select auth.uid()) = user_id);
create policy vehicles_insert_own on public.vehicles for insert to authenticated with check ((select auth.uid()) = user_id);
create policy vehicles_update_own on public.vehicles for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy vehicles_delete_own on public.vehicles for delete to authenticated using ((select auth.uid()) = user_id);

create table if not exists public.service_logs (
  id uuid primary key default gen_random_uuid(),
  client_id text not null check (char_length(client_id) between 1 and 120),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vin text not null check (char_length(vin) between 5 and 32),
  service_date timestamptz not null,
  mileage_km integer not null check (mileage_km >= 0),
  title text not null check (char_length(title) between 1 and 200),
  cost_rub integer not null default 0 check (cost_rub >= 0),
  notes text,
  created_at timestamptz not null default now(),
  unique (user_id, client_id)
);

create index if not exists service_logs_user_vin_idx on public.service_logs (user_id, vin);

alter table public.service_logs enable row level security;
alter table public.service_logs force row level security;
revoke all on public.service_logs from anon;
grant select, insert, update, delete on public.service_logs to authenticated;

create policy service_logs_select_own on public.service_logs for select to authenticated using ((select auth.uid()) = user_id);
create policy service_logs_insert_own on public.service_logs for insert to authenticated with check ((select auth.uid()) = user_id);
create policy service_logs_update_own on public.service_logs for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy service_logs_delete_own on public.service_logs for delete to authenticated using ((select auth.uid()) = user_id);

create table if not exists public.diagnostic_snapshots (
  id uuid primary key default gen_random_uuid(),
  client_id text not null check (char_length(client_id) between 1 and 120),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vin text not null check (char_length(vin) between 5 and 32),
  vehicle_label text not null,
  adapter_name text not null,
  captured_at timestamptz not null,
  note text,
  dtc_count integer not null default 0 check (dtc_count >= 0),
  max_mileage_km integer not null default 0 check (max_mileage_km >= 0),
  coding_checksum text not null default '',
  payload jsonb not null,
  created_at timestamptz not null default now(),
  unique (user_id, client_id)
);

create index if not exists diagnostic_snapshots_user_vin_captured_idx
  on public.diagnostic_snapshots (user_id, vin, captured_at desc);

alter table public.diagnostic_snapshots enable row level security;
alter table public.diagnostic_snapshots force row level security;
revoke all on public.diagnostic_snapshots from anon;
grant select, insert, update, delete on public.diagnostic_snapshots to authenticated;

create policy diagnostic_snapshots_select_own on public.diagnostic_snapshots for select to authenticated using ((select auth.uid()) = user_id);
create policy diagnostic_snapshots_insert_own on public.diagnostic_snapshots for insert to authenticated with check ((select auth.uid()) = user_id);
create policy diagnostic_snapshots_update_own on public.diagnostic_snapshots for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy diagnostic_snapshots_delete_own on public.diagnostic_snapshots for delete to authenticated using ((select auth.uid()) = user_id);

create table if not exists public.crash_reports (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  app_version text not null default '1.0.0',
  platform text not null,
  error_message text not null,
  stack_trace text,
  context_info jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists crash_reports_user_created_idx
  on public.crash_reports (user_id, created_at desc);

alter table public.crash_reports enable row level security;
alter table public.crash_reports force row level security;
revoke all on public.crash_reports from anon;
grant select, insert on public.crash_reports to authenticated;

create policy crash_reports_select_own on public.crash_reports for select to authenticated using ((select auth.uid()) = user_id);
create policy crash_reports_insert_own on public.crash_reports for insert to authenticated with check ((select auth.uid()) = user_id);
