-- EXAMPLE migration showing the RLS pattern every table must follow.
-- Rename or delete this file when you start a real project.

create table if not exists public.notes (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now()
);

-- 1. RLS on. Without policies, nobody (except service_role) can read or write.
alter table public.notes enable row level security;

-- 2. Explicit policies: users only see and change their own rows.
create policy "notes: owner can read"
  on public.notes for select
  to authenticated
  using ((select auth.uid()) = owner_id);

create policy "notes: owner can insert"
  on public.notes for insert
  to authenticated
  with check ((select auth.uid()) = owner_id);

create policy "notes: owner can update"
  on public.notes for update
  to authenticated
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

create policy "notes: owner can delete"
  on public.notes for delete
  to authenticated
  using ((select auth.uid()) = owner_id);

create index if not exists notes_owner_id_idx on public.notes (owner_id);
