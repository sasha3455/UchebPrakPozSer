create function public.save_catalog_movie(
  movie_id bigint,
  fields jsonb,
  directors bigint[],
  genres bigint[]
) returns public.movies
language plpgsql
security invoker
set search_path = ''
as $$
declare
  saved public.movies;
begin
  if (select public.catalog_role()) not in ('editor', 'admin')
      or (select public.catalog_role()) is null then
    raise insufficient_privilege using message = 'Недостаточно прав для изменения фильма.';
  end if;
  if coalesce(cardinality(directors), 0) = 0 or coalesce(cardinality(genres), 0) = 0 then
    raise sqlstate 'PT422' using
      message = 'Проверьте связи фильма.',
      detail = jsonb_strip_nulls(jsonb_build_object(
        'directors', case when coalesce(cardinality(directors), 0) = 0 then 'Выберите режиссёра.' end,
        'genres', case when coalesce(cardinality(genres), 0) = 0 then 'Выберите жанр.' end
      ))::text;
  end if;

  if movie_id is null then
    insert into public.movies (title, studio_id, year, duration_minutes, rating, description)
    values (fields->>'title', (fields->>'studio_id')::bigint, (fields->>'year')::integer,
      (fields->>'duration_minutes')::integer, (fields->>'rating')::numeric, fields->>'description')
    returning * into saved;
  else
    update public.movies m set
      title = fields->>'title',
      studio_id = (fields->>'studio_id')::bigint,
      year = (fields->>'year')::integer,
      duration_minutes = (fields->>'duration_minutes')::integer,
      rating = (fields->>'rating')::numeric,
      description = fields->>'description'
    where m.id = save_catalog_movie.movie_id
    returning * into saved;
    if not found then
      raise sqlstate 'PT404' using message = 'Фильм не найден.';
    end if;
    delete from public.movie_directors d where d.movie_id = saved.id;
    delete from public.movie_genres g where g.movie_id = saved.id;
  end if;

  insert into public.movie_directors (movie_id, director_id)
    select distinct saved.id, item from unnest(directors) as item;
  insert into public.movie_genres (movie_id, genre_id)
    select distinct saved.id, item from unnest(genres) as item;
  return saved;
end;
$$;

revoke all on function public.save_catalog_movie(bigint, jsonb, bigint[], bigint[]) from public;
grant execute on function public.save_catalog_movie(bigint, jsonb, bigint[], bigint[]) to authenticated;

create policy replace_movie_directors on public.movie_directors for delete to authenticated
using ((select public.catalog_role()) = 'editor');
create policy replace_movie_genres on public.movie_genres for delete to authenticated
using ((select public.catalog_role()) = 'editor');
