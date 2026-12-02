-- PrintPark database, part 4: enquiries, recipients, quotations, saved printers
-- Safe to run more than once.

-- ============ TABLES ============
create table if not exists public.enquiries (
  id                   uuid primary key default gen_random_uuid(),
  customer_id          uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  enquiry_type         text not null check (enquiry_type in ('direct','marketplace')),
  direct_printer_id    uuid references public.printers(id) on delete set null,
  category_id          bigint not null references public.categories(id) on delete restrict,
  title                text,
  quantity             int not null check (quantity > 0),
  delivery_district_id bigint not null references public.districts(id) on delete restrict,
  needed_by            date,
  material_id          bigint references public.materials(id) on delete set null,
  technology_id        bigint references public.technologies(id) on delete set null,
  details              jsonb not null default '{}'::jsonb,
  notes                text,
  status               text not null default 'open' check (status in ('open','closed')),
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  check ((enquiry_type = 'direct') = (direct_printer_id is not null))
);
create index if not exists enquiries_customer_idx on public.enquiries(customer_id);
create index if not exists enquiries_category_idx on public.enquiries(category_id);
create index if not exists enquiries_district_idx on public.enquiries(delivery_district_id);

create table if not exists public.enquiry_attachments (
  id            uuid primary key default gen_random_uuid(),
  enquiry_id    uuid not null references public.enquiries(id) on delete cascade,
  file_path     text not null,
  original_name text,
  mime_type     text,
  size_bytes    bigint check (size_bytes is null or size_bytes <= 10485760),
  created_at    timestamptz not null default now()
);
create index if not exists enquiry_attachments_enq_idx on public.enquiry_attachments(enquiry_id);

create table if not exists public.enquiry_recipients (
  enquiry_id uuid not null references public.enquiries(id) on delete cascade,
  printer_id uuid not null references public.printers(id) on delete cascade,
  status     text not null default 'received' check (status in ('received','viewed','quoted','declined')),
  created_at timestamptz not null default now(),
  primary key (enquiry_id, printer_id)
);
create index if not exists enquiry_recipients_printer_idx on public.enquiry_recipients(printer_id);

create table if not exists public.quotations (
  id                uuid primary key default gen_random_uuid(),
  enquiry_id        uuid not null,
  printer_id        uuid not null,
  total_price       numeric(12,2) not null check (total_price >= 0),
  price_per_unit    numeric(12,2) check (price_per_unit is null or price_per_unit >= 0),
  min_quantity      int check (min_quantity is null or min_quantity > 0),
  production_days   int check (production_days is null or production_days > 0),
  material_spec     text,
  valid_until       date,
  conditions        text,
  document_path     text,
  customer_response text not null default 'pending'
                    check (customer_response in ('pending','interested','not_interested')),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (enquiry_id, printer_id),
  -- A printer can only quote on an enquiry it was sent:
  foreign key (enquiry_id, printer_id)
    references public.enquiry_recipients(enquiry_id, printer_id) on delete cascade
);
create index if not exists quotations_printer_idx on public.quotations(printer_id);

create table if not exists public.saved_printers (
  customer_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  printer_id  uuid not null references public.printers(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (customer_id, printer_id)
);
create index if not exists saved_printers_printer_idx on public.saved_printers(printer_id);

drop trigger if exists enquiries_updated_at on public.enquiries;
create trigger enquiries_updated_at before update on public.enquiries
  for each row execute function public.set_updated_at();
drop trigger if exists quotations_updated_at on public.quotations;
create trigger quotations_updated_at before update on public.quotations
  for each row execute function public.set_updated_at();

-- ============ HELPER FUNCTIONS ============
create or replace function public.owns_enquiry(eid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.enquiries
                 where id = eid and customer_id = (select auth.uid()));
$$;

create or replace function public.is_enquiry_recipient(eid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.enquiry_recipients r
                 join public.printers p on p.id = r.printer_id
                 where r.enquiry_id = eid and p.owner_id = (select auth.uid()));
$$;

create or replace function public.enquiry_is_open(eid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.enquiries where id = eid and status = 'open');
$$;

revoke all on function public.owns_enquiry(uuid), public.is_enquiry_recipient(uuid),
  public.enquiry_is_open(uuid) from public, anon;
grant execute on function public.owns_enquiry(uuid), public.is_enquiry_recipient(uuid),
  public.enquiry_is_open(uuid) to authenticated;

-- ============ TRIGGERS ============
-- Direct enquiries: add the chosen printer as the recipient (printer must be public).
create or replace function public.enquiries_after_insert()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.enquiry_type = 'direct' then
    if not public.is_public_printer(new.direct_printer_id) then
      raise exception 'That printer is not available for enquiries';
    end if;
    insert into public.enquiry_recipients (enquiry_id, printer_id)
    values (new.id, new.direct_printer_id);
  end if;
  return new;
end;
$$;
revoke all on function public.enquiries_after_insert() from public, anon, authenticated;
drop trigger if exists enquiries_after_insert on public.enquiries;
create trigger enquiries_after_insert after insert on public.enquiries
  for each row execute function public.enquiries_after_insert();

-- When a printer quotes, mark its recipient row as quoted.
create or replace function public.quotations_after_insert()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.enquiry_recipients set status = 'quoted'
   where enquiry_id = new.enquiry_id and printer_id = new.printer_id;
  return new;
end;
$$;
revoke all on function public.quotations_after_insert() from public, anon, authenticated;
drop trigger if exists quotations_after_insert on public.quotations;
create trigger quotations_after_insert after insert on public.quotations
  for each row execute function public.quotations_after_insert();

-- ============ CONTACT DETAILS (visible only after quoting) ============
create or replace function public.get_customer_contact(p_enquiry_id uuid)
returns table (full_name text, phone text, email text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not (
    public.is_admin()
    or exists (select 1 from public.quotations q
               join public.printers p on p.id = q.printer_id
               where q.enquiry_id = p_enquiry_id and p.owner_id = (select auth.uid()))
  ) then
    raise exception 'Contact details are available after you send a quotation';
  end if;
  return query
    select pr.full_name, pr.phone, pr.email
    from public.enquiries e join public.profiles pr on pr.id = e.customer_id
    where e.id = p_enquiry_id;
end;
$$;
revoke all on function public.get_customer_contact(uuid) from public, anon;
grant execute on function public.get_customer_contact(uuid) to authenticated;

-- ============ CUSTOMER RESPONSE TO A QUOTATION ============
create or replace function public.set_quotation_response(p_quotation_id uuid, p_response text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_response not in ('pending','interested','not_interested') then
    raise exception 'Invalid response';
  end if;
  update public.quotations q set customer_response = p_response
   where q.id = p_quotation_id and public.owns_enquiry(q.enquiry_id);
  if not found then raise exception 'Quotation not found'; end if;
end;
$$;
revoke all on function public.set_quotation_response(uuid, text) from public, anon;
grant execute on function public.set_quotation_response(uuid, text) to authenticated;

-- ============ SECURITY ============
alter table public.enquiries            enable row level security;
alter table public.enquiry_attachments  enable row level security;
alter table public.enquiry_recipients   enable row level security;
alter table public.quotations           enable row level security;
alter table public.saved_printers       enable row level security;

revoke all on public.enquiries, public.enquiry_attachments, public.enquiry_recipients,
  public.quotations, public.saved_printers from anon, authenticated;

-- Enquiries
grant select on public.enquiries to authenticated;
grant insert (customer_id, enquiry_type, direct_printer_id, category_id, title, quantity,
              delivery_district_id, needed_by, material_id, technology_id, details, notes)
  on public.enquiries to authenticated;
grant update (status) on public.enquiries to authenticated;

drop policy if exists "Customer read own" on public.enquiries;
create policy "Customer read own" on public.enquiries
  for select to authenticated using (customer_id = (select auth.uid()));
drop policy if exists "Recipient printer read" on public.enquiries;
create policy "Recipient printer read" on public.enquiries
  for select to authenticated using (public.is_enquiry_recipient(id));
drop policy if exists "Customer create" on public.enquiries;
create policy "Customer create" on public.enquiries
  for insert to authenticated
  with check (
    customer_id = (select auth.uid())
    and exists (select 1 from public.profiles
                where id = (select auth.uid()) and role = 'customer')
  );
drop policy if exists "Customer close or reopen" on public.enquiries;
create policy "Customer close or reopen" on public.enquiries
  for update to authenticated
  using (customer_id = (select auth.uid()))
  with check (customer_id = (select auth.uid()));
drop policy if exists "Admin all" on public.enquiries;
create policy "Admin all" on public.enquiries
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant insert, update, delete on public.enquiries to authenticated;
-- (column grants above still limit what non-admin roles may write)

-- Attachments
grant select, insert, delete on public.enquiry_attachments to authenticated;
drop policy if exists "Customer attachments" on public.enquiry_attachments;
create policy "Customer attachments" on public.enquiry_attachments
  for all to authenticated
  using (public.owns_enquiry(enquiry_id)) with check (public.owns_enquiry(enquiry_id));
drop policy if exists "Recipient read attachments" on public.enquiry_attachments;
create policy "Recipient read attachments" on public.enquiry_attachments
  for select to authenticated using (public.is_enquiry_recipient(enquiry_id));
drop policy if exists "Admin attachments" on public.enquiry_attachments;
create policy "Admin attachments" on public.enquiry_attachments
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Recipients (customers see who received it; printers see and update their own row)
grant select on public.enquiry_recipients to authenticated;
grant update (status) on public.enquiry_recipients to authenticated;
drop policy if exists "Customer read recipients" on public.enquiry_recipients;
create policy "Customer read recipients" on public.enquiry_recipients
  for select to authenticated using (public.owns_enquiry(enquiry_id));
drop policy if exists "Printer read own recipient" on public.enquiry_recipients;
create policy "Printer read own recipient" on public.enquiry_recipients
  for select to authenticated using (public.owns_printer(printer_id));
drop policy if exists "Printer mark viewed or declined" on public.enquiry_recipients;
create policy "Printer mark viewed or declined" on public.enquiry_recipients
  for update to authenticated
  using (public.owns_printer(printer_id) and status in ('received','viewed'))
  with check (public.owns_printer(printer_id) and status in ('viewed','declined'));
drop policy if exists "Admin recipients" on public.enquiry_recipients;
create policy "Admin recipients" on public.enquiry_recipients
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant insert, delete on public.enquiry_recipients to authenticated;
-- (only admins pass the policies for insert and delete)

-- Quotations
grant select on public.quotations to authenticated;
grant insert (enquiry_id, printer_id, total_price, price_per_unit, min_quantity,
              production_days, material_spec, valid_until, conditions, document_path)
  on public.quotations to authenticated;
grant update (total_price, price_per_unit, min_quantity, production_days,
              material_spec, valid_until, conditions, document_path)
  on public.quotations to authenticated;

drop policy if exists "Printer read own quotes" on public.quotations;
create policy "Printer read own quotes" on public.quotations
  for select to authenticated using (public.owns_printer(printer_id));
drop policy if exists "Customer read quotes" on public.quotations;
create policy "Customer read quotes" on public.quotations
  for select to authenticated using (public.owns_enquiry(enquiry_id));
drop policy if exists "Printer create quote" on public.quotations;
create policy "Printer create quote" on public.quotations
  for insert to authenticated
  with check (public.owns_printer(printer_id) and public.is_public_printer(printer_id)
              and public.enquiry_is_open(enquiry_id));
drop policy if exists "Printer revise quote" on public.quotations;
create policy "Printer revise quote" on public.quotations
  for update to authenticated
  using (public.owns_printer(printer_id) and customer_response = 'pending'
         and public.enquiry_is_open(enquiry_id))
  with check (public.owns_printer(printer_id));
drop policy if exists "Admin quotes" on public.quotations;
create policy "Admin quotes" on public.quotations
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant delete on public.quotations to authenticated;
-- (only admins pass the delete policy)

-- Saved printers
grant select, insert, delete on public.saved_printers to authenticated;
drop policy if exists "Customer own saved" on public.saved_printers;
create policy "Customer own saved" on public.saved_printers
  for select to authenticated using (customer_id = (select auth.uid()));
drop policy if exists "Customer save" on public.saved_printers;
create policy "Customer save" on public.saved_printers
  for insert to authenticated
  with check (customer_id = (select auth.uid()) and public.is_public_printer(printer_id));
drop policy if exists "Customer unsave" on public.saved_printers;
create policy "Customer unsave" on public.saved_printers
  for delete to authenticated using (customer_id = (select auth.uid()));