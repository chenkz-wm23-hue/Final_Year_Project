alter table public.profiles add column receipt_uploads_paused_until timestamptz;

-- Serialize uploads with the profile write that pauses them. Requiring the
-- profile also blocks writes from older access tokens after account deletion.
alter policy receipt_owner_insert on storage.objects with check (
  bucket_id = 'expense-receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and exists (
    select 1 from public.profiles p where p.id = (select auth.uid())
      and (p.receipt_uploads_paused_until is null or p.receipt_uploads_paused_until <= statement_timestamp())
    for share
  )
);

alter policy receipt_owner_update on storage.objects with check (
  bucket_id = 'expense-receipts'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and exists (
    select 1 from public.profiles p where p.id = (select auth.uid())
      and (p.receipt_uploads_paused_until is null or p.receipt_uploads_paused_until <= statement_timestamp())
    for share
  )
);
