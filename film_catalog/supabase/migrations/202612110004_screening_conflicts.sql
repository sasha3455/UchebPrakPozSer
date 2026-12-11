create function public.save_catalog_screening(
  screening_id bigint,
  fields jsonb
) returns public.screenings
language plpgsql security invoker set search_path = ''
as $$
declare
  saved public.screenings;
begin
  if coalesce((select public.catalog_role()), '') not in ('editor', 'admin') then
    raise insufficient_privilege using message = 'Недостаточно прав для изменения расписания.';
  end if;
  if (fields->>'starts_at')::timestamptz >= (fields->>'ends_at')::timestamptz then
    raise sqlstate 'PT422' using message = 'Проверьте время сеанса.',
      detail = '{"ends_at":"Окончание должно быть позже начала."}';
  end if;

  if screening_id is null then
    insert into public.screenings (movie_id, hall_id, starts_at, ends_at)
    values ((fields->>'movie_id')::bigint, (fields->>'hall_id')::bigint,
      (fields->>'starts_at')::timestamptz, (fields->>'ends_at')::timestamptz)
    returning * into saved;
  else
    update public.screenings s set
      movie_id = (fields->>'movie_id')::bigint,
      hall_id = (fields->>'hall_id')::bigint,
      starts_at = (fields->>'starts_at')::timestamptz,
      ends_at = (fields->>'ends_at')::timestamptz
    where s.id = screening_id
    returning * into saved;
    if not found then
      raise sqlstate 'PT404' using message = 'Сеанс не найден.';
    end if;
  end if;
  return saved;
exception when exclusion_violation then
  raise sqlstate 'PT409' using message = 'В этом зале уже запланирован сеанс на указанное время.';
end;
$$;

revoke all on function public.save_catalog_screening(bigint, jsonb) from public;
grant execute on function public.save_catalog_screening(bigint, jsonb) to authenticated;
