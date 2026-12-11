create extension if not exists btree_gist with schema extensions;
set search_path = public, extensions;

create table public.members (
  id uuid primary key references auth.users on delete cascade,
  name text not null check (char_length(btrim(name)) between 2 and 120),
  role text not null default 'viewer' check (role in ('viewer','editor','admin'))
);
create table public.profiles (
  id bigint generated always as identity primary key,
  member_id uuid not null unique references public.members on delete cascade,
  biography text not null default '' check (char_length(biography) <= 1000)
);
create table public.studios (
  id bigint generated always as identity primary key,
  name text not null unique check (char_length(btrim(name)) between 2 and 120)
);
create table public.genres (
  id bigint generated always as identity primary key,
  name text not null unique check (char_length(btrim(name)) between 2 and 80)
);
create table public.directors (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 2 and 120),
  country text not null check (char_length(btrim(country)) between 2 and 80),
  birth_year integer not null check (birth_year between 1800 and 2100)
);
create table public.movies (
  id bigint generated always as identity primary key,
  title text not null check (char_length(btrim(title)) between 2 and 200),
  studio_id bigint not null references public.studios,
  year integer not null check (year between 1888 and 2100),
  duration_minutes integer not null check (duration_minutes between 1 and 1440),
  rating numeric(3,1) not null check (rating between 0 and 10),
  description text not null check (char_length(btrim(description)) between 10 and 1000)
);
create table public.movie_directors (
  movie_id bigint not null references public.movies on delete cascade,
  director_id bigint not null references public.directors,
  primary key (movie_id, director_id)
);
create table public.movie_genres (
  movie_id bigint not null references public.movies on delete cascade,
  genre_id bigint not null references public.genres,
  primary key (movie_id, genre_id)
);
create table public.halls (
  id bigint generated always as identity primary key,
  name text not null unique check (char_length(btrim(name)) between 2 and 100),
  capacity integer not null check (capacity between 1 and 10000)
);
create table public.screenings (
  id bigint generated always as identity primary key,
  movie_id bigint not null references public.movies,
  hall_id bigint not null references public.halls,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  deleted_at timestamptz,
  check (ends_at > starts_at),
  exclude using gist (hall_id with =, tstzrange(starts_at, ends_at, '[)') with &&)
    where (deleted_at is null)
);
create table public.watchlist (
  member_id uuid not null references public.members on delete cascade,
  movie_id bigint not null references public.movies on delete cascade,
  note text not null default '' check (char_length(note) <= 300),
  primary key (member_id, movie_id)
);

create function public.catalog_role() returns text
language sql stable security definer set search_path = ''
as $$ select role from public.members where id = (select auth.uid()) $$;
revoke all on function public.catalog_role() from public;
grant execute on function public.catalog_role() to authenticated;

create function public.create_catalog_member() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.members (id, name)
  values (new.id, case when char_length(btrim(new.raw_user_meta_data->>'name')) >= 2
    then left(btrim(new.raw_user_meta_data->>'name'), 120) else 'Зритель' end);
  return new;
end;
$$;
create trigger catalog_member_after_signup after insert on auth.users
for each row execute function public.create_catalog_member();

do $$
declare entity text;
begin
  foreach entity in array array['studios','genres','directors','movies','movie_directors','movie_genres','halls','screenings'] loop
    execute format('alter table public.%I enable row level security', entity);
    execute format('grant select, insert, update, delete on public.%I to authenticated', entity);
    execute format('create policy read_catalog on public.%I for select to authenticated using (true)', entity);
    execute format('create policy create_catalog on public.%I for insert to authenticated with check ((select public.catalog_role()) in (''editor'',''admin''))', entity);
    execute format('create policy edit_catalog on public.%I for update to authenticated using ((select public.catalog_role()) in (''editor'',''admin'')) with check ((select public.catalog_role()) in (''editor'',''admin''))', entity);
    execute format('create policy purge_catalog on public.%I for delete to authenticated using ((select public.catalog_role()) = ''admin'')', entity);
  end loop;
end
$$;

alter table public.members enable row level security;
alter table public.profiles enable row level security;
alter table public.watchlist enable row level security;
grant select, update on public.members to authenticated;
grant select, insert, update, delete on public.profiles, public.watchlist to authenticated;
create policy read_members on public.members for select to authenticated
using (id = (select auth.uid()) or (select public.catalog_role()) = 'admin');
create policy edit_members on public.members for update to authenticated
using ((select public.catalog_role()) = 'admin') with check ((select public.catalog_role()) = 'admin');
create policy own_profile on public.profiles for all to authenticated
using (member_id = (select auth.uid())) with check (member_id = (select auth.uid()));
create policy own_watchlist on public.watchlist for all to authenticated
using (member_id = (select auth.uid())) with check (member_id = (select auth.uid()));
