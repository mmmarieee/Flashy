-- practice rounds finished, and stars: whole-deck rounds with every card in Got it
alter table public.decks add column if not exists practice_count integer not null default 0;
alter table public.decks add column if not exists stars          integer not null default 0;
-- when the fifth star came: the deck is mastered for 30 days from then, then the stars start again
alter table public.decks add column if not exists mastered_at    timestamptz;
