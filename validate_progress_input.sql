begin;

create or replace function public.is_valid_study_progress(payload text)
returns boolean
language plpgsql
immutable
set search_path = pg_catalog
as $function$
declare
  data jsonb;
begin
  if payload is null or octet_length(payload) > 8192 then
    return false;
  end if;

  begin
    data := payload::jsonb;
  exception when others then
    return false;
  end;

  if jsonb_typeof(data) <> 'object' then
    return false;
  end if;

  return not exists (
    select 1
    from jsonb_each(data) as item(key, value)
    where item.key !~ '^(0|[1-9]|1[0-3])-[0-3]$'
       or jsonb_typeof(item.value) <> 'boolean'
  );
end;
$function$;

do $tests$
declare
  example record;
begin
  for example in
    select * from (values
      ('{}'::text, true),
      ('{"0-0":true,"13-3":false}', true),
      ('{"0-0":"hello"}', false),
      ('{"0-0":"true"}', false),
      ('{"0-0":"false"}', false),
      ('{"0-0":1}', false),
      ('{"0-0":null}', false),
      ('{"0-0":[]}', false),
      ('{"0-0":{}}', false),
      ('{"14-0":true}', false),
      ('{"0-4":true}', false),
      ('{"unknown":true}', false),
      ('[]', false),
      ('null', false),
      ('{broken', false),
      (null::text, false),
      (repeat(' ', 8193), false)
    ) as samples(payload, expected)
  loop
    if public.is_valid_study_progress(example.payload)
       is distinct from example.expected then
      raise exception 'Progress validator self-check failed';
    end if;
  end loop;
end;
$tests$;

alter table public.study_progress
  add constraint study_progress_boolean_map_check
  check (public.is_valid_study_progress(completed))
  not valid;

commit;

select user_id, completed, updated_at
from public.study_progress
where not public.is_valid_study_progress(completed)
order by user_id;
