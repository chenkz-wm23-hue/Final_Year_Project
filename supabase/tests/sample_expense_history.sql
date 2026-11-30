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
  food bigint := (select id from public.categories where name='Food' and transaction_type='expense');
begin
  select count(*) into sample_count from public.generate_sample_expenses();
  if sample_count<>27 then raise exception 'Expected 27 sample expenses'; end if;
  select count(*) into sample_count from public.generate_sample_expenses();
  if sample_count<>27 then raise exception 'Sample RPC duplicated records'; end if;
  if (select count(distinct date_trunc('month',transaction_date)) from public.transactions where is_sample)<>9
    or exists(select 1 from public.transactions where is_sample and
      (transaction_date<month_start-interval '9 months' or transaction_date>=month_start)) then
    raise exception 'Wrong completed months';
  end if;
  if (select count(distinct total) from (
    select sum(amount) total from public.transactions where is_sample group by date_trunc('month',transaction_date)
  ) totals)<8 then raise exception 'Expected varied monthly spending'; end if;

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
  if (select count(*) from public.transactions)<>1
    or not exists(select 1 from public.transactions where id=genuine_id and not is_sample) then
    raise exception 'Clearing sample data touched genuine expenses';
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
