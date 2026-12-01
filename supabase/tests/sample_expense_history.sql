begin;
select set_config('sample_test.owner',gen_random_uuid()::text,true);
insert into auth.users(id,raw_user_meta_data)
values(current_setting('sample_test.owner')::uuid,'{"full_name":"Sample History Test"}');
select set_config('request.jwt.claim.sub',current_setting('sample_test.owner'),true);
set local role authenticated;

do $$
declare
  today date := (now() at time zone 'Asia/Kuala_Lumpur')::date;
  month_start date := date_trunc('month',today)::date;
  sample_count int;
  genuine_id bigint;
  genuine_income_id bigint;
  food bigint := (select id from public.categories where name='Food' and transaction_type='expense');
  allowance bigint := (select id from public.categories where name='Allowance' and transaction_type='income');
begin
  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
  values('Genuine allowance',125,month_start-interval '9 months','income',allowance)
  returning id into genuine_income_id;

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
      and (t.transaction_date = month_start-interval '9 months' or c.name<>'Salary' or t.amount<>1500)
  ) then raise exception 'Incorrect sample salary or duplicate income'; end if;

  delete from public.transactions where is_sample and transaction_type='income'
    and transaction_date=month_start-interval '1 month';
  select count(*) into sample_count from public.generate_sample_expenses();
  if sample_count<>35 then raise exception 'Sample RPC did not repair a missing salary'; end if;

  perform public.refresh_monthly_salary();
  if exists(select 1 from public.transactions where transaction_type='income' and not is_sample and id<>genuine_income_id) then
    raise exception 'Sample salaries copied into real income';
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
  if (select count(*) from public.transactions where id in (genuine_id,genuine_income_id) and not is_sample)<>2
    or (select count(*) from public.transactions)<>2 then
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
