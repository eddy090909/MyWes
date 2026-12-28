-- Student ratings and photos for dishes on the dining menus.
--
-- Bon Appétit item ids aren't guaranteed to stay the same between days, so a
-- dish is identified by its location plus a normalized name (see DishKey in the
-- app). Individual ratings are private: students only ever see averages and
-- their own stars. Photos are real pictures taken by students, never stock.

create table public.dish_ratings (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  location_id uuid not null references public.dining_locations(id) on delete cascade,
  dish_key text not null check (char_length(dish_key) <= 120 and dish_key ~ '^[a-z0-9]+( [a-z0-9]+)*$'),
  stars smallint not null check (stars between 1 and 5),
  updated_at timestamptz not null default now(),
  primary key (user_id, location_id, dish_key)
);
create index dish_ratings_dish_idx on public.dish_ratings(location_id, dish_key);

-- One photo per student per dish. `path` is the object name in the
-- dish-photos bucket and always starts with the owner's user id.
create table public.dish_photos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  location_id uuid not null references public.dining_locations(id) on delete cascade,
  dish_key text not null check (char_length(dish_key) <= 120 and dish_key ~ '^[a-z0-9]+( [a-z0-9]+)*$'),
  path text not null unique check (path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$'),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  unique (user_id, location_id, dish_key)
);
create index dish_photos_dish_idx on public.dish_photos(location_id, dish_key, created_at desc);

create table public.dish_photo_reports (
  photo_id uuid not null references public.dish_photos(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (photo_id, user_id)
);

alter table public.dish_ratings enable row level security;
alter table public.dish_photos enable row level security;
alter table public.dish_photo_reports enable row level security;
revoke all on public.dish_ratings, public.dish_photos, public.dish_photo_reports from public, anon, authenticated;

-- Ratings have no direct table access; use rate_dish and dish_summaries below.
grant select, delete on public.dish_photos to authenticated;
grant insert(location_id, dish_key, path) on public.dish_photos to authenticated;
grant select on public.dish_photo_reports to authenticated;
grant insert(photo_id) on public.dish_photo_reports to authenticated;

create policy dish_photo_reports_read_own on public.dish_photo_reports for select to authenticated
  using (user_id = (select auth.uid()));
create policy dish_photo_reports_create on public.dish_photo_reports for insert to authenticated
  with check (user_id = (select auth.uid()));

-- A photo disappears for a student as soon as they report it.
create policy dish_photos_read on public.dish_photos for select to authenticated
  using (user_id = (select auth.uid()) or (not hidden and not exists (
    select 1 from public.dish_photo_reports r where r.photo_id = id and r.user_id = (select auth.uid()))));
create policy dish_photos_create on public.dish_photos for insert to authenticated
  with check (user_id = (select auth.uid()) and split_part(path, '/', 1) = (select auth.uid())::text);
create policy dish_photos_delete on public.dish_photos for delete to authenticated
  using (user_id = (select auth.uid()));

-- Three different students reporting a photo hides it from everyone else
-- until a maintainer looks at it (set hidden = false, or delete it).
create function public.hide_reported_dish_photo() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.dish_photo_reports where photo_id = new.photo_id) >= 3 then
    update public.dish_photos set hidden = true where id = new.photo_id;
  end if;
  return new;
end $$;
revoke all on function public.hide_reported_dish_photo() from public, anon, authenticated;
create trigger dish_photo_reported after insert on public.dish_photo_reports
  for each row execute function public.hide_reported_dish_photo();

-- Sets the caller's stars for a dish; null removes the rating.
create function public.rate_dish(p_location_id uuid, p_dish_key text, p_stars int) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then raise exception 'Sign in to rate' using errcode = '42501'; end if;
  if p_stars is null then
    delete from public.dish_ratings
    where user_id = me and location_id = p_location_id and dish_key = p_dish_key;
  else
    insert into public.dish_ratings(user_id, location_id, dish_key, stars)
    values (me, p_location_id, p_dish_key, p_stars)
    on conflict (user_id, location_id, dish_key)
      do update set stars = excluded.stars, updated_at = now();
  end if;
end $$;

-- Averages, the caller's own stars, and the newest visible photo per dish.
-- Dishes with no ratings and no photos are left out.
create function public.dish_summaries(p_location_id uuid, p_dish_keys text[])
returns table (dish_key text, average float8, rating_count int, my_stars int, photo_path text, photo_count int)
language sql stable security definer set search_path = '' as $$
  with me as (select auth.uid() as id),
  keys as (select distinct k from unnest(p_dish_keys[1:600]) k),
  ratings as (
    select r.dish_key, avg(r.stars)::float8 as average, count(*)::int as n,
           max(r.stars) filter (where r.user_id = (select id from me))::int as mine
    from public.dish_ratings r
    where r.location_id = p_location_id and r.dish_key in (select k from keys)
    group by r.dish_key),
  photos as (
    select p.dish_key, (array_agg(p.path order by p.created_at desc))[1] as path, count(*)::int as n
    from public.dish_photos p
    where p.location_id = p_location_id and p.dish_key in (select k from keys)
      and (p.user_id = (select id from me) or (not p.hidden and not exists (
        select 1 from public.dish_photo_reports x
        where x.photo_id = p.id and x.user_id = (select id from me))))
    group by p.dish_key)
  select k, r.average, coalesce(r.n, 0), r.mine, p.path, coalesce(p.n, 0)
  from keys
  left join ratings r on r.dish_key = k
  left join photos p on p.dish_key = k
  where (select id from me) is not null and (r.n is not null or p.n is not null)
$$;
revoke all on function public.rate_dish(uuid, text, int), public.dish_summaries(uuid, text[]) from public, anon;
grant execute on function public.rate_dish(uuid, text, int), public.dish_summaries(uuid, text[]) to authenticated;

-- Private bucket: files are readable only by signed-in students, and only
-- while the photo's row is visible to them.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('dish-photos', 'dish-photos', false, 2097152, array['image/jpeg']);
create policy dish_photo_files_read on storage.objects for select to authenticated
  using (bucket_id = 'dish-photos' and ((storage.foldername(name))[1] = (select auth.uid())::text
    or exists (select 1 from public.dish_photos p where p.path = name)));
create policy dish_photo_files_create on storage.objects for insert to authenticated
  with check (bucket_id = 'dish-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy dish_photo_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'dish-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
