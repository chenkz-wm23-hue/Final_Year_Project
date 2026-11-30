create function public.save_account_setup(
  p_month date, p_income numeric, p_budget numeric,
  p_goal_name text default null, p_goal_amount numeric default null
) returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  salary_id bigint;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  if p_month is null or not isfinite(p_month) or extract(day from p_month)<>1
    or p_income is null or p_income::text='NaN' or p_income<0
    or p_income>9999999999.99 or p_income<>round(p_income,2)
    or p_budget is null or p_budget::text='NaN' or p_budget<=0
    or p_budget>9999999999.99 or p_budget<>round(p_budget,2) then
    raise exception 'Invalid setup amounts';
  end if;
  if (p_goal_name is null) <> (p_goal_amount is null) then
    raise exception 'Enter both a goal name and amount';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(owner_id::text,0));
  insert into public.budgets(user_id,month,amount) values(owner_id,p_month,p_budget)
    on conflict(user_id,month) do update set amount=excluded.amount;

  if p_income=0 then
    delete from public.transactions where user_id=owner_id and setup_income;
  else
    select id into strict salary_id from public.categories where name='Salary' and transaction_type='income';
    insert into public.transactions(user_id,description,amount,transaction_date,transaction_type,category_id,setup_income)
      values(owner_id,'Monthly salary (account setup)',p_income,p_month,'income',salary_id,true)
      on conflict(user_id) where setup_income do update
      set amount=excluded.amount, transaction_date=excluded.transaction_date;
  end if;

  if p_goal_name is not null then
    -- Exact decimal arithmetic. A rejected goal rolls back the salary and budget.
    perform public.save_saving_goal(p_goal_name,p_goal_amount,p_income-p_budget);
  end if;
end;
$$;

revoke all on function public.save_account_setup(date,numeric,numeric,text,numeric) from public,anon;
grant execute on function public.save_account_setup(date,numeric,numeric,text,numeric) to authenticated;
