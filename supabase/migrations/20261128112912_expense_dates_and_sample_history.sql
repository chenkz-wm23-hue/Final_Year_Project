-- Expense dates use the same Malaysian calendar as the app and monthly jobs.
drop trigger transactions_require_income on public.transactions;
drop function public.require_income_for_expense();

create function public.validate_expense_date() returns trigger
language plpgsql security invoker set search_path='' as $$
begin
  if new.transaction_type = 'expense'
    and new.transaction_date > (now() at time zone 'Asia/Kuala_Lumpur')::date then
    raise exception 'Expense date cannot be in the future. Choose today or an earlier date.' using errcode='P0001';
  end if;
  return new;
end;
$$;
revoke all on function public.validate_expense_date() from public, anon;
grant execute on function public.validate_expense_date() to authenticated;
create trigger transactions_validate_expense_date before insert or update on public.transactions
for each row execute function public.validate_expense_date();

alter table public.transactions
  add column is_sample boolean not null default false,
  add constraint transactions_sample_expense
    check (not is_sample or (transaction_type='expense' and receipt_path is null));

create function public.generate_sample_expenses() returns setof public.transactions
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
  first_month date := (date_trunc('month', now() at time zone 'Asia/Kuala_Lumpur') - interval '9 months')::date;
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  -- Share the same account lock as the transaction insight triggers.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(owner_id::text,0));
  if not exists (select 1 from public.transactions where user_id=owner_id and is_sample) then
    if exists (select 1 from public.transactions where user_id=owner_id and transaction_type='expense') then
      raise exception 'Sample data is available for accounts with no expenses.' using errcode='P0001';
    end if;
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
    if not found or (select count(*) from public.transactions where user_id=owner_id and is_sample) <> 27 then
      raise exception 'Sample expense categories are unavailable';
    end if;
  end if;
  return query select t.* from public.transactions t where t.user_id=owner_id and t.is_sample order by t.transaction_date,t.id;
end;
$$;

create function public.clear_sample_expenses() returns void
language plpgsql security invoker set search_path='' as $$
declare
  owner_id uuid := auth.uid();
begin
  if owner_id is null then raise exception 'Sign in required' using errcode='42501'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(owner_id::text,0));
  delete from public.transactions where user_id=owner_id and is_sample;
end;
$$;

revoke all on function public.generate_sample_expenses(), public.clear_sample_expenses() from public, anon;
grant execute on function public.generate_sample_expenses(), public.clear_sample_expenses() to authenticated;
