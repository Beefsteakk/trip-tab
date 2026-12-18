-- Trip tab: shared trip ledgers reachable only by their secret trip code.
create table if not exists public.trips (
  code text primary key check (length(code) between 16 and 64),
  name text not null default 'Trip',
  rate numeric not null default 0.0379 check (rate > 0),
  people jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.items (
  trip_code text not null references public.trips(code) on delete cascade,
  id text not null check (length(id) <= 64),
  data jsonb not null check (pg_column_size(data) < 4000),
  updated_at timestamptz not null default now(),
  primary key (trip_code, id)
);
alter table public.trips enable row level security;
alter table public.items enable row level security;
-- No policies: the browser can't read or write tables directly, only through the functions below.
revoke all on public.trips, public.items from anon, authenticated;

create or replace function public.create_trip(p_name text, p_people jsonb, p_rate numeric)
returns text language plpgsql security definer set search_path = public as $$
declare c text := translate(encode(extensions.gen_random_bytes(18), 'base64'), '+/=', '-_');
begin
  if jsonb_typeof(p_people) <> 'array' or jsonb_array_length(p_people) > 20 then raise exception 'bad people'; end if;
  insert into trips(code, name, rate, people) values (c, left(coalesce(nullif(trim(p_name), ''), 'Trip'), 80), coalesce(p_rate, 0.0379), p_people);
  return c;
end $$;

create or replace function public.get_trip(p_code text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('name', t.name, 'rate', t.rate, 'people', t.people,
    'items', coalesce((select jsonb_agg(i.data order by i.updated_at) from items i where i.trip_code = t.code), '[]'::jsonb))
  from trips t where t.code = p_code;
$$;

create or replace function public.save_trip(p_code text, p_name text, p_people jsonb, p_rate numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  if jsonb_typeof(p_people) <> 'array' or jsonb_array_length(p_people) > 20 then raise exception 'bad people'; end if;
  update trips set name = left(coalesce(nullif(trim(p_name), ''), 'Trip'), 80), people = p_people, rate = p_rate, updated_at = now() where code = p_code;
  if not found then raise exception 'no trip'; end if;
end $$;

create or replace function public.put_item(p_code text, p_id text, p_data jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from trips where code = p_code) then raise exception 'no trip'; end if;
  if (select count(*) from items where trip_code = p_code) >= 2000 then raise exception 'trip full'; end if;
  insert into items(trip_code, id, data) values (p_code, p_id, p_data)
  on conflict (trip_code, id) do update set data = excluded.data, updated_at = now();
end $$;

create or replace function public.del_item(p_code text, p_id text)
returns void language sql security definer set search_path = public as $$
  delete from items where trip_code = p_code and id = p_id;
$$;

revoke all on function public.create_trip(text, jsonb, numeric), public.get_trip(text), public.save_trip(text, text, jsonb, numeric), public.put_item(text, text, jsonb), public.del_item(text, text) from public;
grant execute on function public.create_trip(text, jsonb, numeric), public.get_trip(text), public.save_trip(text, text, jsonb, numeric), public.put_item(text, text, jsonb), public.del_item(text, text) to anon, authenticated;
