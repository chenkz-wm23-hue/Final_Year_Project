-- Confirmation uses the same actual deposits and drawdowns as the savings UI.
create or replace function public.confirm_saving_goal(p_goal_id uuid) returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  current_month date := date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')::date;
  goal public.saving_goals;
  last_scheduled date;
  movement numeric;
  saved numeric := 0;
  entry record;
  confirmed_allocations jsonb := '[]'::jsonb;
  confirmed_at timestamptz := now();
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,0));
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,731));
  select * into goal from public.saving_goals where user_id=owner_id for update;
  if goal.id is distinct from p_goal_id or goal.id is null then
    raise exception 'This saving goal changed. Refresh and try again.' using errcode='P0001';
  end if;
  if goal.completed_at is not null then return; end if;

  perform public.refresh_saving_goal();
  select max(month) into last_scheduled from public.saving_allocations where user_id=owner_id;
  for entry in
    with totals as (
      select date_trunc('month',t.transaction_date)::date as month,
        sum(t.amount) filter(where t.transaction_type='income') as income,
        sum(t.amount) filter(where t.transaction_type='expense') as spent
      from public.transactions t
      where t.user_id=owner_id and not t.is_sample and t.transaction_date>=goal.start_month
        and t.transaction_date<current_month+interval '1 month'
      group by 1
    ), months as (
      select m::date as month from generate_series(goal.start_month::timestamp,current_month::timestamp,interval '1 month') as months(m)
    )
    select m.month,coalesce(t.income,0) as income,coalesce(t.spent,0) as spent,
      coalesce(b.amount,0) as budget,
      coalesce(a.amount,case when last_scheduled is null or m.month>last_scheduled then goal.monthly_amount else 0 end) as scheduled
    from months m
    left join totals t using (month)
    left join public.budgets b on b.user_id=owner_id and b.month=m.month and not b.is_sample
    left join public.saving_allocations a on a.user_id=owner_id and a.month=m.month
    order by m.month
  loop
    if entry.budget>0 and entry.spent>=entry.budget then
      movement := -least(saved, entry.spent-entry.budget);
    else
      movement := least(entry.scheduled, greatest(0,entry.income-entry.spent), greatest(0,goal.target-saved));
    end if;
    if movement<>0 then
      saved := saved+movement;
      confirmed_allocations := confirmed_allocations || jsonb_build_array(
        jsonb_build_object('month',entry.month,'amount',movement,'has_samples',false));
    end if;
  end loop;
  if saved<goal.target then
    raise exception 'The saving goal has not been reached yet.' using errcode='P0001';
  end if;
  insert into public.saving_goal_completions(id,user_id,name,target,completed_at,allocations)
    values(goal.id,owner_id,goal.name,goal.target,confirmed_at,confirmed_allocations);
  update public.saving_goals set completed_at=confirmed_at where user_id=owner_id;
end;
$$;
