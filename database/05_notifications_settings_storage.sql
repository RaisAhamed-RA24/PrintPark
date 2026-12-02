-- PrintPark database, part 5: notifications, platform settings, file storage
-- Safe to run more than once.

-- ============ NOTIFICATIONS ============
create table if not exists public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  type       text not null,
  title      text not null,
  body       text,
  link       text,
  is_read    boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_idx
  on public.notifications(user_id, is_read, created_at desc);

alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;
grant select, delete on public.notifications to authenticated;
grant update (is_read) on public.notifications to authenticated;

drop policy if exists "Read own notifications" on public.notifications;
create policy "Read own notifications" on public.notifications
  for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "Mark own notifications read" on public.notifications;
create policy "Mark own notifications read" on public.notifications
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists "Delete own notifications" on public.notifications;
create policy "Delete own notifications" on public.notifications
  for delete to authenticated using (user_id = (select auth.uid()));

-- Internal helper: only triggers and admin functions can call it.
create or replace function public.create_notification(
  p_user uuid, p_type text, p_title text, p_body text default null, p_link text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user is null then return; end if;
  insert into public.notifications (user_id, type, title, body, link)
  values (p_user, p_type, p_title, p_body, p_link);
end;
$$;
revoke all on function public.create_notification(uuid, text, text, text, text)
  from public, anon, authenticated;

-- Welcome message
create or replace function public.profiles_notify_welcome()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.create_notification(new.id, 'welcome', 'Welcome to PrintPark',
    'Your account is ready.', '/');
  return new;
end;
$$;
revoke all on function public.profiles_notify_welcome() from public, anon, authenticated;
drop trigger if exists profiles_notify_welcome on public.profiles;
create trigger profiles_notify_welcome after insert on public.profiles
  for each row execute function public.profiles_notify_welcome();

-- Printer application status changes
create or replace function public.printers_status_notify()
returns trigger language plpgsql security definer set search_path = '' as $$
declare a record;
begin
  if new.status is not distinct from old.status then return new; end if;
  if new.status = 'submitted' then
    perform public.create_notification(new.owner_id, 'application_submitted',
      'Application submitted', 'Your application will be reviewed by PrintPark.', '/printer');
    for a in select id from public.profiles where role = 'admin' loop
      perform public.create_notification(a.id, 'application_to_review',
        'New printer application', new.company_name || ' submitted an application.', '/admin/printers');
    end loop;
  elsif new.status = 'approved' then
    perform public.create_notification(new.owner_id, 'application_approved',
      'You are approved', 'Your profile is now visible to customers.', '/printer');
  elsif new.status = 'rejected' then
    perform public.create_notification(new.owner_id, 'application_rejected',
      'Application needs changes', coalesce(new.rejection_reason, 'Please review your details.'), '/printer');
  elsif new.status = 'suspended' then
    perform public.create_notification(new.owner_id, 'application_suspended',
      'Profile suspended', coalesce(new.rejection_reason, 'Please contact PrintPark.'), '/printer');
  end if;
  return new;
end;
$$;
revoke all on function public.printers_status_notify() from public, anon, authenticated;
drop trigger if exists printers_status_notify on public.printers;
create trigger printers_status_notify after update of status on public.printers
  for each row execute function public.printers_status_notify();

-- New enquiry reaches a printer
create or replace function public.recipients_notify()
returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid; cust uuid; typ text;
begin
  select owner_id into owner from public.printers where id = new.printer_id;
  perform public.create_notification(owner, 'new_enquiry', 'New enquiry received',
    'A customer sent you an enquiry.', '/printer/enquiries');
  select customer_id, enquiry_type into cust, typ from public.enquiries where id = new.enquiry_id;
  if typ = 'direct' then
    perform public.create_notification(cust, 'enquiry_forwarded', 'Enquiry sent',
      'Your enquiry was sent to the printer you selected.', '/customer/enquiries');
  end if;
  return new;
end;
$$;
revoke all on function public.recipients_notify() from public, anon, authenticated;
drop trigger if exists recipients_notify on public.enquiry_recipients;
create trigger recipients_notify after insert on public.enquiry_recipients
  for each row execute function public.recipients_notify();

-- New quotation reaches the customer
create or replace function public.quotations_notify_customer()
returns trigger language plpgsql security definer set search_path = '' as $$
declare cust uuid;
begin
  select customer_id into cust from public.enquiries where id = new.enquiry_id;
  perform public.create_notification(cust, 'new_quotation', 'New quotation received',
    'A printer sent you a quotation.', '/customer/enquiries');
  return new;
end;
$$;
revoke all on function public.quotations_notify_customer() from public, anon, authenticated;
drop trigger if exists quotations_notify_customer on public.quotations;
create trigger quotations_notify_customer after insert on public.quotations
  for each row execute function public.quotations_notify_customer();

-- Customer response reaches the printer
create or replace function public.quotations_notify_printer()
returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid;
begin
  if new.customer_response is not distinct from old.customer_response
     or new.customer_response = 'pending' then
    return new;
  end if;
  select owner_id into owner from public.printers where id = new.printer_id;
  perform public.create_notification(owner, 'quotation_response', 'Quotation update',
    case new.customer_response
      when 'interested' then 'The customer is interested in your quotation.'
      else 'The customer is not interested in your quotation.' end,
    '/printer/enquiries');
  return new;
end;
$$;
revoke all on function public.quotations_notify_printer() from public, anon, authenticated;
drop trigger if exists quotations_notify_printer on public.quotations;
create trigger quotations_notify_printer after update of customer_response on public.quotations
  for each row execute function public.quotations_notify_printer();

-- Admin announcements
create or replace function public.admin_send_announcement(
  p_title text, p_body text, p_audience text default 'all')
returns int language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  if p_audience not in ('all','customers','printers') then raise exception 'Invalid audience'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'A title is required'; end if;
  insert into public.notifications (user_id, type, title, body)
  select id, 'announcement', p_title, p_body from public.profiles
  where (p_audience = 'all' and role in ('customer','printer'))
     or (p_audience = 'customers' and role = 'customer')
     or (p_audience = 'printers' and role = 'printer');
  get diagnostics n = row_count;
  insert into public.admin_actions (admin_id, action, target_type, details)
  values (auth.uid(), 'announcement_sent', 'notification',
          jsonb_build_object('audience', p_audience, 'title', p_title, 'recipients', n));
  return n;
end;
$$;
revoke all on function public.admin_send_announcement(text, text, text) from public, anon;
grant execute on function public.admin_send_announcement(text, text, text) to authenticated;

-- ============ PLATFORM SETTINGS ============
create table if not exists public.platform_settings (
  key        text primary key,
  value      jsonb not null,
  is_public  boolean not null default false,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
drop trigger if exists platform_settings_updated_at on public.platform_settings;
create trigger platform_settings_updated_at before update on public.platform_settings
  for each row execute function public.set_updated_at();

alter table public.platform_settings enable row level security;
revoke all on public.platform_settings from anon, authenticated;
grant select on public.platform_settings to anon, authenticated;
grant insert, update, delete on public.platform_settings to authenticated;

drop policy if exists "Public settings read" on public.platform_settings;
create policy "Public settings read" on public.platform_settings
  for select to anon, authenticated using (is_public);
drop policy if exists "Admin settings all" on public.platform_settings;
create policy "Admin settings all" on public.platform_settings
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

insert into public.platform_settings (key, value, is_public)
values ('site_name', '"PrintPark"'::jsonb, true)
on conflict (key) do nothing;

-- ============ FILE STORAGE ============
create or replace function public.try_uuid(t text)
returns uuid language plpgsql immutable set search_path = '' as $$
begin
  return t::uuid;
exception when others then
  return null;
end;
$$;
grant execute on function public.try_uuid(text) to anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('printer-public',    'printer-public',    true,  5242880,  array['image/jpeg','image/png','image/webp']),
  ('printer-documents', 'printer-documents', false, 10485760, array['application/pdf','image/jpeg','image/png']),
  ('enquiry-files',     'enquiry-files',     false, 10485760, array['application/pdf','image/jpeg','image/png']),
  ('quotation-files',   'quotation-files',   false, 10485760, array['application/pdf','image/jpeg','image/png'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- printer-public: logos, covers, portfolio. Folder = printer id.
drop policy if exists "printer-public insert" on storage.objects;
create policy "printer-public insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'printer-public'
              and public.can_edit_printer(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "printer-public update" on storage.objects;
create policy "printer-public update" on storage.objects for update to authenticated
  using (bucket_id = 'printer-public'
         and public.can_edit_printer(public.try_uuid((storage.foldername(name))[1])))
  with check (bucket_id = 'printer-public'
              and public.can_edit_printer(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "printer-public delete" on storage.objects;
create policy "printer-public delete" on storage.objects for delete to authenticated
  using (bucket_id = 'printer-public'
         and public.can_edit_printer(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "printer-public admin" on storage.objects;
create policy "printer-public admin" on storage.objects for all to authenticated
  using (bucket_id = 'printer-public' and public.is_admin())
  with check (bucket_id = 'printer-public' and public.is_admin());

-- printer-documents: private. Folder = printer id.
drop policy if exists "printer-documents read" on storage.objects;
create policy "printer-documents read" on storage.objects for select to authenticated
  using (bucket_id = 'printer-documents'
         and (public.owns_printer(public.try_uuid((storage.foldername(name))[1])) or public.is_admin()));
drop policy if exists "printer-documents insert" on storage.objects;
create policy "printer-documents insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'printer-documents'
              and public.can_upload_documents(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "printer-documents delete" on storage.objects;
create policy "printer-documents delete" on storage.objects for delete to authenticated
  using (bucket_id = 'printer-documents'
         and public.can_upload_documents(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "printer-documents admin delete" on storage.objects;
create policy "printer-documents admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'printer-documents' and public.is_admin());

-- enquiry-files: private. Folder = enquiry id.
drop policy if exists "enquiry-files read" on storage.objects;
create policy "enquiry-files read" on storage.objects for select to authenticated
  using (bucket_id = 'enquiry-files'
         and (public.owns_enquiry(public.try_uuid((storage.foldername(name))[1]))
              or public.is_enquiry_recipient(public.try_uuid((storage.foldername(name))[1]))
              or public.is_admin()));
drop policy if exists "enquiry-files insert" on storage.objects;
create policy "enquiry-files insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'enquiry-files'
              and public.owns_enquiry(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "enquiry-files delete" on storage.objects;
create policy "enquiry-files delete" on storage.objects for delete to authenticated
  using (bucket_id = 'enquiry-files'
         and public.owns_enquiry(public.try_uuid((storage.foldername(name))[1])));

-- quotation-files: private. Folder = enquiry id / printer id.
drop policy if exists "quotation-files read" on storage.objects;
create policy "quotation-files read" on storage.objects for select to authenticated
  using (bucket_id = 'quotation-files'
         and (public.owns_printer(public.try_uuid((storage.foldername(name))[2]))
              or public.owns_enquiry(public.try_uuid((storage.foldername(name))[1]))
              or public.is_admin()));
drop policy if exists "quotation-files insert" on storage.objects;
create policy "quotation-files insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'quotation-files'
              and public.owns_printer(public.try_uuid((storage.foldername(name))[2]))
              and public.is_enquiry_recipient(public.try_uuid((storage.foldername(name))[1])));
drop policy if exists "quotation-files delete" on storage.objects;
create policy "quotation-files delete" on storage.objects for delete to authenticated
  using (bucket_id = 'quotation-files'
         and public.owns_printer(public.try_uuid((storage.foldername(name))[2])));