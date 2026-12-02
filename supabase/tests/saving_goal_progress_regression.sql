begin;
select set_config('savings_test.owner',gen_random_uuid()::text,true);
insert into auth.users(id,raw_user_meta_data)
values(current_setting('savings_test.owner')::uuid,'{"full_name":"Savings Progress Test"}');
select set_config('request.jwt.claim.sub',current_setting('savings_test.owner'),true);
set local role authenticated;

do $$
declare
  current_month date := date_trunc('month',now() at time zone 'Asia/Kuala_Lumpur')::date;
  first_month date := (current_month-interval '2 months')::date;
  goal_id uuid;
  expense_id bigint;
  food bigint := (select id from public.categories where name='Food' and transaction_type='expense');
  salary bigint := (select id from public.categories where name='Salary' and transaction_type='income');
begin
  insert into public.saving_goals(user_id,name,target,monthly_amount,start_month)
  values(auth.uid(),'Laptop',600,300,first_month) returning id into goal_id;
  insert into public.budgets(user_id,month,amount)
  select auth.uid(), month::date,1000
    from generate_series(first_month::timestamp,current_month::timestamp,interval '1 month') as month;
  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
  select 'Real salary',1300,month::date,'income',salary
    from generate_series(first_month::timestamp,current_month::timestamp,interval '1 month') as month;
  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id)
  values('Current over budget',1150,current_month,'expense',food) returning id into expense_id;

  begin
    perform public.confirm_saving_goal(goal_id);
    raise exception 'Goal confirmed despite drawdown';
  exception when raise_exception then
    if sqlerrm <> 'The saving goal has not been reached yet.' then raise; end if;
  end;

  update public.transactions set amount=1000 where id=expense_id;
  insert into public.transactions(description,amount,transaction_date,transaction_type,category_id,is_sample)
  values('Demo expense',5000,current_month,'expense',food,true);
  perform public.confirm_saving_goal(goal_id);
  perform public.confirm_saving_goal(goal_id);
  if (select count(*) from public.saving_goal_completions where id=goal_id)<>1
    or (select sum((entry->>'amount')::numeric) from public.saving_goal_completions c
      cross join lateral jsonb_array_elements(c.allocations) as entry where c.id=goal_id)<>600 then
    raise exception 'Completed goal did not archive the actual saved balance';
  end if;
end;
$$;
rollback;
