-- Baseline: the schema as it was first set up by hand in the SQL Editor (from supabase/schema.sql at commit 8191cbf).
-- Already applied to the live project; recorded in its migration history with `supabase migration repair`.

--   auth.users   accounts (Supabase manages these: email, sign-in)
--   profiles     one row per account, made automatically when someone signs up
--   decks        a profile's decks
--   cards        a deck's cards

-- ───────────── profiles (users) ─────────────
create table if not exists public.profiles (
  id           uuid primary key references auth.users on delete cascade,
  email        text,
  display_name text,
  created_at   timestamptz not null default now()
);

-- every new account gets a profile
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, email)
  values (new.id, new.email)
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- accounts that already existed before this script get a profile too
insert into public.profiles (id, email)
select id, email from auth.users
on conflict (id) do nothing;

-- ───────────── decks ─────────────
create table if not exists public.decks (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references public.profiles on delete cascade,
  name        text not null,
  description text not null default '',
  background  text not null default '',     -- '' or a painting: lilies, meadow, clouds, rose, damask, garden
  card_style  text not null default 'paper',
  font        text not null default 'besley',
  created_at  timestamptz not null default now()
);
create index if not exists decks_user_id_idx on public.decks (user_id);

-- ───────────── cards ─────────────
create table if not exists public.cards (
  id         uuid primary key default gen_random_uuid(),
  deck_id    uuid not null references public.decks on delete cascade,
  user_id    uuid not null default auth.uid() references public.profiles on delete cascade,
  front      text not null,
  back       text not null,
  known      boolean,                        -- knew it the last time it came up (empty: not practised yet)
  created_at timestamptz not null default now()
);
create index if not exists cards_deck_id_idx on public.cards (deck_id);
create index if not exists cards_user_id_idx on public.cards (user_id);

-- ───────────── who can see what ─────────────
-- Row Level Security: every account only ever sees and changes its own profile, decks and cards.
alter table public.profiles enable row level security;
alter table public.decks enable row level security;
alter table public.cards enable row level security;

drop policy if exists "own profile" on public.profiles;
create policy "own profile" on public.profiles for select to authenticated
  using (auth.uid() = id);

drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles for update to authenticated
  using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "own decks" on public.decks;
create policy "own decks" on public.decks for all to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "own cards" on public.cards;
create policy "own cards" on public.cards for all to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.decks, public.cards to authenticated;
