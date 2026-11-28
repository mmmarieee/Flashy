-- every deck is drawn in Besley; the per-deck font (from the web app) was never read
alter table public.decks drop column if exists font;
