begin;
select set_config('setup_test.owner',gen_random_uuid()::text,true);
insert into auth.users(id,raw_user_meta_data)
values(current_setting('setup_test.owner')::uuid,'{"full_name":"Account Setup Test"}');
select set_config('request.jwt.claim.sub',current_setting('setup_test.owner'),true);
set local role authenticated;
do $$
declare
  m date := date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')::date;
begin
  begin
    perform public.save_account_setup(m,1000.10,800.08,'Laptop',-1);
    raise exception 'Invalid target was accepted';
  exception when raise_exception then
    if sqlerrm <> 'Invalid savings goal' then raise; end if;
  end;
  if exists(select 1 from public.budgets) or exists(select 1 from public.transactions)
    or exists(select 1 from public.saving_goals) then
    raise exception 'Account setup left partial records';
  end if;

  perform public.save_account_setup(m,1000.10,800.08,'Laptop',600);
  if (select monthly_amount from public.saving_goals) is distinct from 200.02::numeric
    or (select amount from public.budgets) is distinct from 800.08::numeric
    or (select amount from public.transactions where setup_income) is distinct from 1000.10::numeric then
    raise exception 'Account setup lost decimal precision';
  end if;
  perform public.save_account_setup(m,1200,960,'Laptop',600);
  if (select count(*) from public.transactions where setup_income)<>1
    or (select amount from public.transactions where setup_income) is distinct from 1200::numeric
    or (select amount from public.budgets) is distinct from 960::numeric
    or (select amount from public.saving_allocations where month=m) is distinct from 240::numeric then
    raise exception 'Account setup retry did not replace the previous values';
  end if;
end;
$$;
rollback;
