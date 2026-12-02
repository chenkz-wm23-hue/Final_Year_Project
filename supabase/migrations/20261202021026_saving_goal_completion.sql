alter table public.saving_goals
  add column id uuid not null default gen_random_uuid(),
  add column completed_at timestamptz,
  add column replaces_goal_id uuid;

create table public.saving_goal_completions (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  target numeric(12,2) not null check (target > 0),
  completed_at timestamptz not null,
  allocations jsonb not null check (jsonb_typeof(allocations) = 'array')
);
create index saving_goal_completions_user_idx on public.saving_goal_completions (user_id);
alter table public.saving_goal_completions enable row level security;
revoke all on public.saving_goal_completions from public, anon, authenticated;
grant select, insert on public.saving_goal_completions to authenticated;
create policy saving_goal_completions_read_own on public.saving_goal_completions
  for select to authenticated using (user_id = (select auth.uid()));
create policy saving_goal_completions_insert_own on public.saving_goal_completions
  for insert to authenticated with check (user_id = (select auth.uid()));

create or replace function public.refresh_saving_goal() returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  goal public.saving_goals;
  allocation_month date;
  total numeric;
  allocation numeric;
  current_month date := date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,731));
  select * into goal from public.saving_goals where user_id=owner_id for update;
  if not found or goal.completed_at is not null then return; end if;
  select coalesce(sum(amount),0), coalesce((max(month)+interval '1 month')::date,goal.start_month)
    into total,allocation_month from public.saving_allocations where user_id=owner_id;
  while allocation_month<=current_month and total<goal.target loop
    allocation := least(goal.monthly_amount,goal.target-total);
    insert into public.saving_allocations values(owner_id,allocation_month,allocation);
    total := total+allocation;
    allocation_month := (allocation_month+interval '1 month')::date;
  end loop;
end;
$$;

create or replace function public.save_saving_goal(p_name text,p_target numeric,p_monthly numeric) returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  current_month date := date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')::date;
  goal public.saving_goals;
  previous_total numeric;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 150
    or p_target is null or p_monthly is null
    or p_target not between .01 and 9999999999.99 or p_monthly not between .01 and 9999999999.99
    or p_target<>round(p_target,2) or p_monthly<>round(p_monthly,2) then
    raise exception 'Invalid savings goal';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,731));
  select * into goal from public.saving_goals where user_id=owner_id for update;
  if goal.completed_at is not null then
    raise exception 'Start next month’s goal to set a new target.' using errcode='P0001';
  end if;
  perform public.refresh_saving_goal();
  insert into public.saving_goals(user_id,name,target,monthly_amount,start_month)
    values(owner_id,btrim(p_name),p_target,p_monthly,current_month)
    on conflict(user_id) do update set name=excluded.name,target=excluded.target,
      monthly_amount=excluded.monthly_amount,id=gen_random_uuid();
  if goal.start_month>current_month then return; end if;
  select coalesce(sum(amount),0) into previous_total from public.saving_allocations
    where user_id=owner_id and month<current_month;
  delete from public.saving_allocations where user_id=owner_id and month=current_month;
  if p_target>previous_total then
    insert into public.saving_allocations values(owner_id,current_month,least(p_monthly,p_target-previous_total));
  end if;
end;
$$;

create function public.confirm_saving_goal(p_goal_id uuid) returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  current_month date := date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')::date;
  goal public.saving_goals;
  first_allocation date;
  confirmed_total numeric;
  confirmed_allocations jsonb;
  confirmed_at timestamptz := now();
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  -- Use the same lock order as account setup and transaction/budget writes.
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,0));
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,731));
  select * into goal from public.saving_goals where user_id=owner_id for update;
  if goal.id is distinct from p_goal_id or goal.id is null then
    raise exception 'This saving goal changed. Refresh and try again.' using errcode='P0001';
  end if;
  if goal.completed_at is not null then return; end if;

  perform public.refresh_saving_goal();
  select min(month) into first_allocation from public.saving_allocations where user_id=owner_id;
  -- Match the app's balance cap, overspend deduction and sample preview.
  with monthly as (
    select date_trunc('month',t.transaction_date)::date as month,
      coalesce(sum(t.amount) filter(where t.transaction_type='income'),0) as income,
      coalesce(sum(t.amount) filter(where t.transaction_type='expense'),0) as spent,
      bool_or(t.is_sample) as has_samples
    from public.transactions t
    where t.user_id=owner_id and t.transaction_date<current_month+interval '1 month'
      and (goal.replaces_goal_id is null or t.transaction_date>=goal.start_month)
    group by 1
  ), available as (
    select m.month,m.has_samples,greatest(0,least(m.income-m.spent,
      coalesce(a.amount,case when m.has_samples or m.month>first_allocation then goal.monthly_amount else 0 end)
      - case when b.amount>0 then greatest(0,m.spent-b.amount) else 0 end
    )) as amount
    from monthly m
    left join public.budgets b on b.user_id=owner_id and b.month=m.month
    left join public.saving_allocations a on a.user_id=owner_id and a.month=m.month
  ), capped as (
    select month,has_samples,least(amount,greatest(0,goal.target-coalesce(
      sum(amount) over (order by month rows between unbounded preceding and 1 preceding),0
    ))) as amount
    from available
  )
  select coalesce(sum(amount),0),
    jsonb_agg(jsonb_build_object('month',month,'amount',amount,'has_samples',has_samples) order by month)
    into confirmed_total,confirmed_allocations from capped where amount>0;
  if confirmed_total<goal.target then
    raise exception 'The saving goal has not been reached yet.' using errcode='P0001';
  end if;
  insert into public.saving_goal_completions(id,user_id,name,target,completed_at,allocations)
    values(goal.id,owner_id,goal.name,goal.target,confirmed_at,confirmed_allocations);
  update public.saving_goals set completed_at=confirmed_at where user_id=owner_id;
end;
$$;

create function public.start_next_saving_goal(
  p_completed_goal_id uuid,p_name text,p_target numeric,p_monthly numeric
) returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  next_month date := (date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')+interval '1 month')::date;
  goal public.saving_goals;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,731));
  select * into goal from public.saving_goals where user_id=owner_id for update;
  if goal.completed_at is null and goal.replaces_goal_id=p_completed_goal_id
    and goal.name=btrim(p_name) and goal.target=p_target and goal.monthly_amount=p_monthly then
    return;
  end if;
  if goal.completed_at is null or goal.id is distinct from p_completed_goal_id then
    raise exception 'Confirm the current saving goal before starting the next one.' using errcode='P0001';
  end if;
  delete from public.saving_allocations where user_id=owner_id;
  update public.saving_goals set start_month=next_month,completed_at=null,replaces_goal_id=goal.id
    where user_id=owner_id;
  -- Reuse goal validation and keep the new plan's future start date.
  perform public.save_saving_goal(p_name,p_target,p_monthly);
end;
$$;

revoke all on function public.confirm_saving_goal(uuid),
  public.start_next_saving_goal(uuid,text,numeric,numeric) from public,anon;
grant execute on function public.confirm_saving_goal(uuid),
  public.start_next_saving_goal(uuid,text,numeric,numeric) to authenticated;
