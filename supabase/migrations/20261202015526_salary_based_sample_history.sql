alter table public.budgets add column is_sample boolean not null default false;

create function public.generate_sample_expenses(p_replace boolean) returns setof public.transactions
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  current_month date := date_trunc('month', now() at time zone 'Asia/Kuala_Lumpur')::date;
  latest_salary numeric;
  latest_budget numeric;
  salary_id bigint;
  sample_month record;
  month_salary numeric;
  month_budget numeric;
  total_spent numeric;
  food_spent numeric;
  transport_spent numeric;
  inserted_expenses integer;
  has_samples boolean;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,0));

  -- Repeated requests return the existing history rather than re-rolling it.
  select exists (select 1 from public.transactions where user_id=owner_id and is_sample)
    into has_samples;
  if has_samples and p_replace is not true then
    return query select t.* from public.transactions t
      where t.user_id=owner_id and t.is_sample order by t.transaction_date,t.id;
    return;
  end if;
  if not has_samples and exists (
    select 1 from public.transactions where user_id=owner_id and transaction_type='expense'
  ) then
    raise exception 'Sample data is available for accounts with no expenses.' using errcode='P0001';
  end if;

  select id into strict salary_id from public.categories where name='Salary' and transaction_type='income';
  select t.amount into latest_salary from public.transactions t
    where t.user_id=owner_id and t.category_id=salary_id and t.transaction_type='income'
      and not t.is_sample and t.transaction_date <= (now() at time zone 'Asia/Kuala_Lumpur')::date
    order by t.transaction_date desc,t.id desc limit 1;
  if latest_salary is null then
    raise exception 'Add your monthly salary before generating sample data.' using errcode='P0001';
  end if;
  if has_samples then
    perform public.clear_sample_expenses();
  end if;
  select b.amount into latest_budget from public.budgets b
    where b.user_id=owner_id and not b.is_sample and b.month<=current_month
    order by b.month desc limit 1;

  -- Randomly assign spending bands to the nine months, guaranteeing a mix
  -- of below-budget, above-budget and above-income months on every run.
  for sample_month in
    select (current_month - make_interval(months => n))::date as month,
      row_number() over (order by random()) as band
    from generate_series(1,9) as offsets(n)
  loop
    select sum(t.amount) into month_salary from public.transactions t
      where t.user_id=owner_id and t.category_id=salary_id and t.transaction_type='income'
        and not t.is_sample and t.transaction_date>=sample_month.month
        and t.transaction_date<sample_month.month+interval '1 month';
    if month_salary is null then
      month_salary := latest_salary;
      insert into public.transactions(user_id,description,amount,transaction_date,transaction_type,category_id,is_sample)
        values(owner_id,'Sample · Monthly salary',month_salary,sample_month.month,'income',salary_id,true);
    end if;

    insert into public.budgets(user_id,month,amount,is_sample)
      values(owner_id,sample_month.month,
        coalesce(latest_budget,greatest(.01,least(9999999999.99,round(month_salary*.8,2)))),true)
      on conflict(user_id,month) do nothing;
    select b.amount into strict month_budget from public.budgets b
      where b.user_id=owner_id and b.month=sample_month.month;

    total_spent := round(case
      when sample_month.band <= 3 then least(month_salary,month_budget)*(.40+random()::numeric*.25)
      when sample_month.band <= 6 then least(month_salary,month_budget)*(.72+random()::numeric*.24)
      when sample_month.band <= 8 then month_budget*(1.05+random()::numeric*.18)
      else greatest(month_salary,month_budget)*(1.10+random()::numeric*.22)
    end,2);
    -- Three positive amounts, each within the transaction column's precision.
    total_spent := greatest(.03,least(20000000000,total_spent));
    food_spent := greatest(.01,round(total_spent*(.32+random()::numeric*.13),2));
    transport_spent := greatest(.01,round(total_spent*(.20+random()::numeric*.12),2));
    insert into public.transactions(user_id,description,amount,transaction_date,transaction_type,category_id,is_sample)
    select owner_id,'Sample · ' || s.description,s.amount,
      sample_month.month+s.first_day+floor(random()*6)::int,'expense',c.id,true
    from (values
      ('Food','Meals and drinks',food_spent,2),
      ('Shopping','Groceries and essentials',total_spent-food_spent-transport_spent,10),
      ('Transport','Public transport and rides',transport_spent,18)
    ) as s(category_name,description,amount,first_day)
    join public.categories c on c.name=s.category_name and c.transaction_type='expense';
    get diagnostics inserted_expenses = row_count;
    if inserted_expenses <> 3 then raise exception 'Sample expense categories are unavailable'; end if;
  end loop;

  return query select t.* from public.transactions t
    where t.user_id=owner_id and t.is_sample order by t.transaction_date,t.id;
end;
$$;

create or replace function public.generate_sample_expenses() returns setof public.transactions
language sql security invoker set search_path='' as $$
  select * from public.generate_sample_expenses(false);
$$;

revoke all on function public.generate_sample_expenses(boolean) from public, anon;
grant execute on function public.generate_sample_expenses(boolean) to authenticated;

create or replace function public.clear_sample_expenses() returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(owner_id::text,0));
  delete from public.transactions where user_id=owner_id and is_sample;
  delete from public.budgets where user_id=owner_id and is_sample;
end;
$$;
