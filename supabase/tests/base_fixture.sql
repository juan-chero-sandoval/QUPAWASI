-- Synthetic prerequisite schema for local contract tests. This is not a
-- production export: the existing credit helper is intentionally minimal.
create role anon;
create role authenticated;
create schema auth;
create function auth.uid() returns uuid language sql stable as $$
select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid;
$$;
create function auth.jwt() returns jsonb language sql stable as $$
select jsonb_build_object('email',current_setting('request.jwt.claim.email',true));
$$;
grant usage on schema public,auth to authenticated,anon;
create type public.activity_source as enum('esp32','manual','system');
create table public.profiles(id uuid primary key,full_name text,faculty text,school text,points int not null default 0,
 lifetime_points int not null default 0,streak_days int not null default 0,totals jsonb not null default '{}',role text not null default 'student');
create table public.categories(id text primary key,name text not null);
create table public.recycle_points(id text primary key,name text not null,hours text,note text,lat double precision,lng double precision,
 capacity integer not null default 100,status text not null default 'ok',enabled boolean not null default true);
create table public.rewards(id text primary key,title text not null,detail text,partner text,cost int not null,
 stock integer,category_id text references public.categories(id),enabled boolean not null default true,icon text,updated_at timestamptz default now());
create table public.device_captures(id uuid primary key default gen_random_uuid(),point_id text references public.recycle_points(id),
 items jsonb not null,raw_label text,created_at timestamptz not null default now(),consumed boolean not null default false);
create table public.device_secrets(point_id text primary key references public.recycle_points(id),secret text not null);
create table public.activity(id uuid primary key default gen_random_uuid(),user_id uuid references public.profiles(id),type text not null,
 items jsonb,point_name text,source public.activity_source,points int not null,reward_id text references public.rewards(id),reward_title text,label text,created_at timestamptz not null default now());
create table public.redemptions(id uuid primary key default gen_random_uuid(),user_id uuid references public.profiles(id),reward_id text references public.rewards(id),
 reward_title text,cost int,code text,created_at timestamptz default now(),fulfilled boolean not null default false,fulfilled_at timestamptz);
create function public.is_admin() returns boolean language sql stable security definer as $$
select exists(select 1 from public.profiles where id=auth.uid() and role='admin');
$$;
create function public._setting_number(text,numeric) returns numeric language sql stable as $$ select $2; $$;
create function public._apply_recycling_credit(uuid,text,jsonb,public.activity_source,double precision,double precision)
returns public.activity language plpgsql security definer as $$
declare v_row public.activity;
begin
  insert into public.activity(user_id,type,items,point_name,source,points)
  select $1,'recycle',$3,name,$4,10 from public.recycle_points where id=$2 and enabled returning * into v_row;
  if not found then raise exception 'Tacho no disponible'; end if;
  update public.profiles set points=points+10,lifetime_points=lifetime_points+10 where id=$1;
  return v_row;
end;
$$;
create function public.consume_device_capture(uuid) returns void language sql security definer as $$
update public.device_captures set consumed=true where id=$1;
$$;
create function public.register_recycling(jsonb,text,public.activity_source,double precision,double precision)
returns public.activity language sql security definer as $$
select public._apply_recycling_credit(auth.uid(),$2,$1,$3,$4,$5);
$$;
create function public.redeem_reward(text) returns public.redemptions language plpgsql as $$
begin raise exception 'Old implementation'; end;
$$;

alter table public.profiles enable row level security;
alter table public.activity enable row level security;
alter table public.redemptions enable row level security;
alter table public.device_captures enable row level security;
alter table public.recycle_points enable row level security;
alter table public.rewards enable row level security;
create policy self_read on public.profiles for select to authenticated using(id=auth.uid());
create policy self_update on public.profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());
create policy self_read on public.activity for select to authenticated using(user_id=auth.uid());
create policy self_read on public.redemptions for select to authenticated using(user_id=auth.uid());
create policy "device_captures: select pending" on public.device_captures for select to authenticated using(not consumed);
create policy catalog_read on public.recycle_points for select using(enabled);
create policy catalog_read on public.rewards for select using(enabled);
grant select on public.profiles,public.activity,public.redemptions,public.device_captures,public.recycle_points,public.rewards,public.categories to authenticated;
grant update on public.profiles to authenticated;
grant execute on function public.register_recycling(jsonb,text,public.activity_source,double precision,double precision) to authenticated;

insert into public.profiles(id,role,points) values
 ('10000000-0000-4000-8000-000000000001','student',1000),
 ('10000000-0000-4000-8000-000000000002','student',1000),
 ('10000000-0000-4000-8000-000000000003','admin',1000);
insert into public.categories values('test-category','Categoría sintética');
insert into public.recycle_points(id,name) values('test-point','Tacho sintético');
insert into public.rewards(id,title,cost,stock) values('test-reward','Recompensa sintética',50,5);
insert into public.device_captures(id,point_id,items) values
 ('20000000-0000-4000-8000-000000000001','test-point','[{"material":"pet","qty":1}]');

create function public.test_assert(p_condition boolean,p_message text) returns void language plpgsql as $$
begin if p_condition is distinct from true then raise exception 'TEST FAILED: %',p_message; end if; end;
$$;
create function public.test_reject(p_sql text,p_state text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if sqlstate=p_state then return; end if; raise;
  end;
  raise exception 'TEST FAILED: expected SQLSTATE %',p_state;
end;
$$;
