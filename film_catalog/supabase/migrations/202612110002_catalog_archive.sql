alter table public.movies add column deleted_at timestamptz;
alter table public.directors add column deleted_at timestamptz;
alter table public.genres add column deleted_at timestamptz;
alter table public.studios add column deleted_at timestamptz;
alter table public.halls add column deleted_at timestamptz;
