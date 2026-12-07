-- Galaxy Drill leaderboard. Run once in a dedicated Supabase project's SQL Editor.
-- Public client scores are UNVERIFIED. Auth, bounds and server timestamps are not anti-cheat proof.
begin;
create table if not exists public.galaxy_players (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (name ~ '^[A-Za-z0-9_]{3,20}$'),
  scores jsonb not null,
  updated_at timestamptz not null default now()
);
create unique index if not exists galaxy_unique_name on public.galaxy_players(lower(name));
create table if not exists public.galaxy_weeks (
  player_id uuid not null references public.galaxy_players(id) on delete cascade,
  week date not null, baseline jsonb not null, peak jsonb not null,
  primary key(player_id,week)
);
alter table public.galaxy_players enable row level security;
alter table public.galaxy_weeks enable row level security;
revoke all on public.galaxy_players,public.galaxy_weeks from public,anon,authenticated;

create or replace function public.galaxy_submit(p_name text,p_scores jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  k text; v numeric; cap numeric;
  oldrow public.galaxy_players%rowtype;
  clean jsonb := '{}'::jsonb;
  merged jsonb := '{}'::jsonb;
  wk date := date_trunc('week', now() at time zone 'UTC')::date;
  prior public.galaxy_weeks%rowtype;
  weekly_peak jsonb := '{}'::jsonb;
begin
  if uid is null then raise exception 'Authentication required'; end if;
  if p_name is null or p_name !~ '^[A-Za-z0-9_]{3,20}$' then raise exception 'Invalid username'; end if;
  if p_scores is null or jsonb_typeof(p_scores) <> 'object' or length(p_scores::text)>2048 then raise exception 'Invalid scores'; end if;
  -- Serialize writes per player, including the first submission.
  perform pg_advisory_xact_lock(hashtextextended(uid::text,0));
  select * into oldrow from public.galaxy_players where id=uid;
  if found and oldrow.updated_at > now()-interval '30 seconds' then raise exception 'Please wait 30 seconds between submissions'; end if;
  foreach k in array array['planets','systems','anomalies','rebirths','blocks','dps','wealth','achievements','skills'] loop
    if jsonb_typeof(p_scores->k) is distinct from 'number' then raise exception 'Invalid score'; end if;
    v := (p_scores->>k)::numeric;
    cap := case k when 'planets' then 5000000 when 'systems' then 500000 when 'anomalies' then 5000000 when 'rebirths' then 500000 when 'blocks' then 1e15 when 'dps' then 1e30 when 'wealth' then 1e30 when 'achievements' then 200 when 'skills' then 25260 end;
    if v<0 or v>cap or v<>trunc(v) then raise exception 'Score out of range'; end if;
    clean := clean || jsonb_build_object(k,v);
    merged := merged || jsonb_build_object(k,greatest(v,coalesce((oldrow.scores->>k)::numeric,0)));
  end loop;
  if (clean->>'systems')::numeric*10 > (clean->>'planets')::numeric then raise exception 'Inconsistent planet/system progress'; end if;
  insert into public.galaxy_players(id,name,scores,updated_at) values(uid,p_name,merged,now())
    on conflict(id) do update set name=excluded.name,scores=excluded.scores,updated_at=excluded.updated_at;
  select * into prior from public.galaxy_weeks where player_id=uid and week=wk;
  if not found then
    insert into public.galaxy_weeks(player_id,week,baseline,peak) values(uid,wk,merged,merged);
  else
    foreach k in array array['planets','systems','anomalies','rebirths','blocks'] loop
      weekly_peak := weekly_peak || jsonb_build_object(k,greatest((merged->>k)::numeric,(prior.peak->>k)::numeric));
    end loop;
    update public.galaxy_weeks set peak=weekly_peak where player_id=uid and week=wk;
  end if;
exception when unique_violation then raise exception 'Username is already taken';
end $$;

create or replace function public.galaxy_rankings(p_category text,p_period text)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare result jsonb; wk date := date_trunc('week',now() at time zone 'UTC')::date;
begin
  if p_category is null or p_category not in ('planets','systems','anomalies','rebirths','blocks','dps','wealth','achievements','skills') or p_period is null or p_period not in ('all','weekly') then raise exception 'Invalid ranking category'; end if;
  if p_period='weekly' and p_category not in ('planets','systems','anomalies','rebirths','blocks') then raise exception 'Invalid weekly category'; end if;
  with scored as (
    select p.id,p.name,
      case when p_period='weekly' then greatest(0,(w.peak->>p_category)::numeric-(w.baseline->>p_category)::numeric)
           else (p.scores->>p_category)::numeric end as score
    from public.galaxy_players p left join public.galaxy_weeks w on w.player_id=p.id and w.week=wk
    where p_period='all' or w.player_id is not null
  ), ranked as (
    select id,name,score,row_number() over(order by score desc, lower(name),id) as rank from scored
  )
  select jsonb_build_object('rows',coalesce((select jsonb_agg(jsonb_build_object('name',name,'score',score,'rank',rank) order by rank) from (select * from ranked order by rank limit 50) t),'[]'::jsonb),
    'my_rank',(select rank from ranked where id=auth.uid())) into result;
  return result;
end $$;

create or replace function public.galaxy_remove()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  delete from public.galaxy_players where id=auth.uid();
end $$;
revoke all on function public.galaxy_submit(text,jsonb),public.galaxy_rankings(text,text),public.galaxy_remove() from public,anon,authenticated;
grant execute on function public.galaxy_submit(text,jsonb),public.galaxy_remove() to authenticated;
grant execute on function public.galaxy_rankings(text,text) to anon,authenticated;
commit;
