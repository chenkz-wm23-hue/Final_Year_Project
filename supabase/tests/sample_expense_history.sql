begin;
select set_config('sample_test.owner',gen_random_uuid()::text,true);
insert into auth.users(id,raw_user_meta_data)
values(current_setting('sample_test.owner')::uuid,'{"full_name":"Sample History Test"}');
insert into expense_private.salary_calendar(user_id,through_month)
values(current_setting('sample_test.owner')::uuid,
  (date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')-interval '1 month')::date);
select set_config('request.jwt.claim.sub',current_setting('sample_test.owner'),true);
set local role authenticated;

do $$
declare
  today date := (now() at time zone 'Asia/Kuala_Lumpur')::date;
  month_start date := date_trunc('month',today)::date;
  sample_count int;
  genuine_id bigint;
  genuine_income_id bigint;
  salary_entry_id bigint;
  sample_months_over int;
  sample_months_under int;
  food bigint := (select id from public.categories where name='Food' and transaction_type='expense');
  salary bigint := (select id from public.categories where name='Salary' and transaction_type='income');
begin
  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
  values('Historical salary',125,month_start-interval '9 months','income',salary)
  returning id into genuine_income_id;
  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
  values('Entered salary',2350.75,month_start,'income',salary)
  returning id into salary_entry_id;
  insert into public.budgets(user_id,month,amount)
  values (auth.uid(),month_start,1200.00),(auth.uid(),month_start-interval '2 months',975.00);

  select count(*) into sample_count from public.generate_sample_expenses();
  if sample_count<>35 or (select count(*) from public.transactions where is_sample and transaction_type='expense')<>27 then
    raise exception 'Expected 27 sample expenses and 8 sample salaries';
  end if;
  select count(*) into sample_count from public.generate_sample_expenses();
  if sample_count<>35 then raise exception 'Sample RPC duplicated records'; end if;
  if (select count(distinct date_trunc('month',transaction_date)) from public.transactions where is_sample)<>9
    or exists(select 1 from public.transactions where is_sample and
      (transaction_date<month_start-interval '9 months' or transaction_date>=month_start)) then
    raise exception 'Wrong completed months';
  end if;
  if (select count(distinct total) from (
    select sum(amount) total from public.transactions where is_sample and transaction_type='expense' group by date_trunc('month',transaction_date)
  ) totals)<8 then raise exception 'Expected varied monthly spending'; end if;

  if exists (
    select 1 from public.transactions e where e.is_sample and e.transaction_type='expense'
      and not exists (select 1 from public.transactions i where i.transaction_type='income'
        and i.transaction_date>=date_trunc('month',e.transaction_date)
        and i.transaction_date<date_trunc('month',e.transaction_date)+interval '1 month')
  ) then raise exception 'Sample expense month has no income'; end if;
  if exists (
    select 1 from public.transactions t join public.categories c on c.id=t.category_id
    where t.is_sample and t.transaction_type='income'
      and (t.transaction_date = month_start-interval '9 months' or c.name<>'Salary' or t.amount<>2350.75)
  ) then raise exception 'Incorrect sample salary or duplicate income'; end if;

  delete from public.transactions where is_sample and transaction_type='income'
    and transaction_date=month_start-interval '1 month';
  select count(*) into sample_count from public.generate_sample_expenses(true);
  if sample_count<>35 then raise exception 'Sample regeneration did not restore the missing salary'; end if;

  perform public.refresh_monthly_salary();
  if exists(select 1 from public.transactions where transaction_type='income' and not is_sample and id not in (genuine_income_id,salary_entry_id)) then
    raise exception 'Sample salaries copied into real income';
  end if;
  select count(*) filter (where spending>amount),count(*) filter (where spending<amount)
    into sample_months_over,sample_months_under
    from (
      select b.amount,sum(t.amount) as spending from public.budgets b join public.transactions t
        on t.user_id=b.user_id and date_trunc('month',t.transaction_date)=b.month
        where t.is_sample and t.transaction_type='expense' group by b.month,b.amount
    ) as usage;
  if sample_months_over<>3 or sample_months_under<>6
    or (select count(*) from public.budgets where is_sample and amount=1200)<>8
    or not exists(select 1 from public.budgets where not is_sample and month=month_start-interval '2 months' and amount=975) then
    raise exception 'Sample history did not respect budgets or vary spending';
  end if;

  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
  values('Genuine expense without income',5,today,'expense',food)
  returning id into genuine_id;
  begin
    insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
    values('Future expense',5,today+1,'expense',food);
    raise exception 'Future expense was inserted';
  exception when raise_exception then
    if sqlerrm not like 'Expense date cannot be in the future.%' then raise; end if;
  end;
  begin
    update public.transactions set transaction_date=today+1 where id=genuine_id;
    raise exception 'Future expense edit was saved';
  exception when raise_exception then
    if sqlerrm not like 'Expense date cannot be in the future.%' then raise; end if;
  end;

  perform public.clear_sample_expenses();
  if (select count(*) from public.transactions where id in (genuine_id,genuine_income_id,salary_entry_id) and not is_sample)<>3
    or (select count(*) from public.transactions)<>3
    or (select count(*) from public.budgets where not is_sample)<>2
    or exists(select 1 from public.budgets where is_sample) then
    raise exception 'Clearing sample data touched genuine transactions';
  end if;
  begin
    perform public.generate_sample_expenses();
    raise exception 'Sample history was added to an account with real expenses';
  exception when raise_exception then
    if sqlerrm <> 'Sample data is available for accounts with no expenses.' then raise; end if;
  end;
end;
$$;
rollback;
