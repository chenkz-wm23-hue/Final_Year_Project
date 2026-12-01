-- Both kinds of demo transactions use the same cleanup marker.
alter table public.transactions
  drop constraint transactions_sample_expense,
  add constraint transactions_sample_no_receipt
    check (not is_sample or receipt_path is null);

-- Demo salaries are historical fixtures, not recurring income.
create or replace function expense_private.roll_salary(p_user uuid, p_current date)
returns void language plpgsql security definer set search_path = '' as $$
declare
  m date; salary_id bigint; src record; target bigint;
begin
  if p_user is null or (auth.uid() is not null and auth.uid() <> p_user) then
    raise exception 'Account mismatch' using errcode='42501';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user::text,0));
  select id into strict salary_id from public.categories where name='Salary' and transaction_type='income';
  select least(p_current, (through_month + interval '1 month')::date)
    into m from expense_private.salary_calendar where user_id=p_user;
  if m is null then
    select month into strict m from expense_private.salary_feature_start;
  end if;
  while m <= p_current loop
    for src in
      select t.id,t.description,t.amount from public.transactions t
      where t.user_id=p_user and t.category_id=salary_id and t.transaction_type='income'
        and not t.is_sample
        and t.transaction_date >= m - interval '1 month' and t.transaction_date < m
        and not exists (select 1 from expense_private.salary_occurrences o
          where o.user_id=p_user and o.month=m and o.source_id=t.id)
      order by t.id
    loop
      -- Reuse a real salary already entered for this month, including a revised amount.
      select t.id into target from public.transactions t
        where t.user_id=p_user and t.category_id=salary_id and t.transaction_type='income'
          and not t.is_sample
          and t.transaction_date >= m and t.transaction_date < m + interval '1 month'
          and lower(btrim(t.description))=lower(btrim(src.description))
          and not exists(select 1 from expense_private.salary_occurrences o
            where o.user_id=p_user and o.month=m and o.target_id=t.id)
        order by (t.amount=src.amount) desc,t.id limit 1;
      if target is null then
        insert into public.transactions(user_id,category_id,transaction_type,description,amount,transaction_date)
        values(p_user,salary_id,'income',src.description,src.amount,m) returning id into target;
      end if;
      insert into expense_private.salary_occurrences(user_id,month,source_id,target_id)
        values(p_user,m,src.id,target);
    end loop;
    m := (m + interval '1 month')::date;
  end loop;
  insert into expense_private.salary_calendar values(p_user,p_current)
    on conflict(user_id) do update set through_month=excluded.through_month
    where expense_private.salary_calendar.through_month < excluded.through_month;
end;
$$;

create or replace function public.generate_sample_expenses() returns setof public.transactions
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  first_month date := (date_trunc('month', now() at time zone 'Asia/Kuala_Lumpur') - interval '9 months')::date;
  has_samples boolean;
  salary_id bigint;
  expense_count integer;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(owner_id::text,0));
  select exists (select 1 from public.transactions where user_id=owner_id and is_sample)
    into has_samples;
  if not has_samples and exists (select 1 from public.transactions where user_id=owner_id and transaction_type='expense') then
    raise exception 'Sample data is available for accounts with no expenses.' using errcode='P0001';
  end if;

  select id into strict salary_id from public.categories where name='Salary' and transaction_type='income';
  insert into public.transactions(user_id,description,amount,transaction_date,transaction_type,category_id,is_sample)
  select owner_id, 'Sample · Monthly salary', 1500.00, months.month, 'income', salary_id, true
  from (
    select (first_month + make_interval(months => m.n))::date as month
    from generate_series(0,8) as m(n) where not has_samples
    union
    select date_trunc('month',t.transaction_date)::date from public.transactions t
    where has_samples and t.user_id=owner_id and t.is_sample and t.transaction_type='expense'
  ) months
  where not exists (
    select 1 from public.transactions i where i.user_id=owner_id and i.transaction_type='income'
      and i.transaction_date>=months.month and i.transaction_date<months.month+interval '1 month'
  );

  if not has_samples then
    insert into public.transactions(user_id,description,amount,transaction_date,transaction_type,category_id,is_sample)
    select owner_id, 'Sample · ' || sample.description, sample.amounts[m.n + 1],
      (first_month + make_interval(months => m.n, days => sample.day_offset))::date,
      'expense', c.id, true
    from generate_series(0,8) as m(n)
    cross join (values
      ('Food', 'Meals and drinks', 3, array[156,238,170,312,205,267,183,294,229]),
      ('Shopping', 'Groceries and essentials', 11, array[129,205,298,166,244,190,328,214,267]),
      ('Transport', 'Public transport and rides', 20, array[58,85,74,126,92,64,73,98,108])
    ) as sample(category_name,description,day_offset,amounts)
    join public.categories c on c.name=sample.category_name and c.transaction_type='expense';
    get diagnostics expense_count = row_count;
    if expense_count <> 27 then raise exception 'Sample expense categories are unavailable'; end if;
  end if;
  return query select t.* from public.transactions t where t.user_id=owner_id and t.is_sample order by t.transaction_date,t.id;
end;
$$;

-- Repair existing demo histories without changing any expense or real income.
insert into public.transactions(user_id,description,amount,transaction_date,transaction_type,category_id,is_sample)
select months.user_id, 'Sample · Monthly salary', 1500.00, months.month, 'income', c.id, true
from (
  select distinct t.user_id,date_trunc('month',t.transaction_date)::date as month
  from public.transactions t where t.is_sample and t.transaction_type='expense'
) months
join public.categories c on c.name='Salary' and c.transaction_type='income'
where not exists (
  select 1 from public.transactions i where i.user_id=months.user_id and i.transaction_type='income'
    and i.transaction_date>=months.month and i.transaction_date<months.month+interval '1 month'
)
order by months.user_id,months.month;
