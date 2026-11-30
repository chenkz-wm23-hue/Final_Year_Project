create or replace function expense_private.refresh_insights(p_user uuid, p_month date)
returns void language plpgsql security definer set search_path = '' as $$
declare
  m date := date_trunc('month', p_month)::date;
  inc numeric; exp numeric; lim numeric; c record;
begin
  -- Only internal triggers/maintenance can invoke this function. Authenticated
  -- writes are additionally restricted to their owner by source-table RLS.
  if auth.uid() is not null and auth.uid() <> p_user then
    raise exception 'Account mismatch' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles where id = p_user) then return; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user::text, 0));
  select coalesce(sum(amount) filter (where transaction_type = 'income'),0),
         coalesce(sum(amount) filter (where transaction_type = 'expense'),0)
    into inc, exp from public.transactions
    where user_id = p_user and transaction_date >= m and transaction_date < m + interval '1 month';
  select (select amount from public.budgets where user_id = p_user and month = m) into lim;

  delete from public.recommendations where user_id = p_user and month = m;
  delete from public.risk_alerts where user_id = p_user and month = m and source = 'rule_based';

  for c in
    select cat.name, sum(t.amount) as amount
    from public.transactions t join public.categories cat on cat.id = t.category_id
    where t.user_id = p_user and t.transaction_type = 'expense'
      and t.transaction_date >= m and t.transaction_date < m + interval '1 month'
    group by cat.name order by cat.name
  loop
    if (c.name = 'Food' and c.amount >= exp * .4) or (c.name = 'Shopping' and c.amount >= exp * .3) then
      insert into public.recommendations(user_id,month,rule_code,title,description,label)
      values(p_user,m,'category_' || c.name,'Review your ' || lower(c.name) || ' spending',
        c.name || ' accounts for ' || round(c.amount / exp * 100)::text || '% of expenses. Consider setting a limit for this category.',c.name);
    end if;
    if lim > 0 and c.amount >= lim * .5 then
      insert into public.risk_alerts(user_id,month,rule_code,title,description,label,severity)
      values(p_user,m,'category_' || c.name,'High spending in ' || c.name,
        'RM ' || to_char(c.amount,'FM999999999999999990.00') || ' uses ' || round(c.amount / lim * 100)::text || '% of your monthly budget.',
        'Category alert','warning');
    end if;
  end loop;
  if lim > 0 and exp >= lim * .8 then
    insert into public.recommendations(user_id,month,rule_code,title,description,label)
    values(p_user,m,'budget',
      case when exp >= lim then 'Revisit your monthly plan' else 'Plan your remaining expenses' end,
      case when exp > lim then 'Expenses exceed your budget by RM ' || to_char(exp-lim,'FM999999999999999990.00') || '. Review upcoming purchases.'
      else 'You have RM ' || to_char(lim-exp,'FM999999999999999990.00') || ' left in your monthly budget.' end,'Budget');
    insert into public.risk_alerts(user_id,month,rule_code,title,description,label,severity)
    values(p_user,m,'budget',
      case when exp > lim then 'Monthly budget exceeded' when exp = lim then 'Monthly budget fully used' else 'Approaching budget limit' end,
      'You have spent RM ' || to_char(exp,'FM999999999999999990.00') || ' of RM ' || to_char(lim,'FM999999999999999990.00') || '.',
      round(exp/lim*100)::text || '% used',case when exp > lim then 'high' else 'warning' end);
  end if;
  if inc > exp then
    insert into public.recommendations(user_id,month,rule_code,title,description,label)
    values(p_user,m,'balance','Consider setting some money aside',
      'Income exceeds expenses by RM ' || to_char(inc-exp,'FM999999999999999990.00') || '. Account for upcoming bills before choosing an amount to save.','Monthly balance');
  elsif exp > inc then
    insert into public.risk_alerts(user_id,month,rule_code,title,description,label,severity)
    values(p_user,m,'cash_flow','Expenses exceed income',
      'Recorded expenses are RM ' || to_char(exp-inc,'FM999999999999999990.00') || ' above income this month.','Cash flow alert','high');
  end if;
end;
$$;

create or replace function public.expense_tracker_month_summary(p_month date)
returns table (total_income numeric, total_expense numeric, balance numeric, budget_amount numeric, remaining numeric)
language sql stable security invoker set search_path = '' as $$
  with bounds as (
    select date_trunc('month', p_month)::date as start_date,
           (date_trunc('month', p_month) + interval '1 month')::date as end_date
  ), totals as (
    select coalesce(sum(t.amount) filter (where t.transaction_type = 'income'), 0) as income,
           coalesce(sum(t.amount) filter (where t.transaction_type = 'expense'), 0) as expense
    from public.transactions t cross join bounds b
    where t.user_id = (select auth.uid()) and t.transaction_date >= b.start_date and t.transaction_date < b.end_date
  ), budget as (
    select coalesce((select amount from public.budgets where user_id = (select auth.uid()) and month = (select start_date from bounds)), 0) as amount
  )
  select t.income, t.expense, t.income - t.expense, b.amount, b.amount - t.expense from totals t cross join budget b;
$$;

create or replace function public.require_income_for_expense() returns trigger
language plpgsql security invoker set search_path='' as $$
declare owner_id uuid; m date;
begin
  owner_id := case when tg_op='DELETE' then old.user_id else new.user_id end;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,732));
  if tg_op='DELETE' then return old; end if;
  if new.transaction_type='expense' then
    m:=date_trunc('month',new.transaction_date)::date;
    -- Allow corrections to existing expenses that stay in their original month.
    if tg_op='UPDATE' then
      if old.transaction_type='expense' and old.user_id=new.user_id
        and date_trunc('month',old.transaction_date)::date=m then
        return new;
      end if;
    end if;
    if not exists(select 1 from public.transactions t
      where t.user_id=new.user_id and t.transaction_type='income' and t.amount>0
      and t.transaction_date>=m and t.transaction_date<m+interval '1 month'
      and (tg_op='INSERT' or t.id<>new.id)) then
      raise exception 'Add income for this month before saving an expense.' using errcode='P0001';
    end if;
  end if;
  return new;
end;
$$;

-- Recalculate existing rule-based alerts using the corrected budget boundaries.
do $$
declare r record;
begin
  for r in
    select user_id, month from public.risk_alerts where source='rule_based'
    union select user_id, month from public.recommendations where rule_code='budget'
  loop
    perform expense_private.refresh_insights(r.user_id,r.month);
  end loop;
end;
$$;
