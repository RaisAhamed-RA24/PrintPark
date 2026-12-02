-- PrintPark database, part 3: printers and everything they own
-- Safe to run more than once.

-- ============ PRINTERS ============
create table if not exists public.printers (
  id               uuid primary key default gen_random_uuid(),
  owner_id         uuid unique references public.profiles(id) on delete set null,
  created_by       uuid default auth.uid() references public.profiles(id) on delete set null,
  company_name     text not null,
  slug             text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  description      text,
  email            text,
  phone            text,
  address_line     text,
  district_id      bigint references public.districts(id) on delete restrict,
  postal_code      text,
  website          text,
  logo_path        text,
  cover_path       text,
  min_order_quantity int check (min_order_quantity is null or min_order_quantity >= 0),
  monthly_capacity   int check (monthly_capacity is null or monthly_capacity >= 0),
  capacity_unit    text not null default 'units',
  status           text not null default 'draft'
                   check (status in ('draft','submitted','under_review','approved','rejected','suspended')),
  is_published     boolean not null default false,
  rejection_reason text,
  submitted_at     timestamptz,
  reviewed_at      timestamptz,
  reviewed_by      uuid references public.profiles(id) on delete set null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (not is_published or status = 'approved')
);
create index if not exists printers_district_idx on public.printers(district_id);
create index if not exists printers_status_idx on public.printers(status);
create index if not exists printers_public_idx on public.printers(slug) where status = 'approved' and is_published;

drop trigger if exists printers_updated_at on public.printers;
create trigger printers_updated_at before update on public.printers
  for each row execute function public.set_updated_at();

-- ============ LINK TABLES (what a printer offers) ============
create table if not exists public.printer_categories (
  printer_id  uuid   not null references public.printers(id) on delete cascade,
  category_id bigint not null references public.categories(id) on delete restrict,
  primary key (printer_id, category_id)
);
create index if not exists printer_categories_cat_idx on public.printer_categories(category_id);

create table if not exists public.printer_technologies (
  printer_id    uuid   not null references public.printers(id) on delete cascade,
  technology_id bigint not null references public.technologies(id) on delete restrict,
  primary key (printer_id, technology_id)
);
create index if not exists printer_technologies_tech_idx on public.printer_technologies(technology_id);

create table if not exists public.printer_materials (
  printer_id  uuid   not null references public.printers(id) on delete cascade,
  material_id bigint not null references public.materials(id) on delete restrict,
  primary key (printer_id, material_id)
);
create index if not exists printer_materials_mat_idx on public.printer_materials(material_id);

create table if not exists public.printer_finishing_services (
  printer_id           uuid   not null references public.printers(id) on delete cascade,
  finishing_service_id bigint not null references public.finishing_services(id) on delete restrict,
  primary key (printer_id, finishing_service_id)
);
create index if not exists printer_finishing_fin_idx on public.printer_finishing_services(finishing_service_id);

create table if not exists public.printer_service_districts (
  printer_id  uuid   not null references public.printers(id) on delete cascade,
  district_id bigint not null references public.districts(id) on delete restrict,
  primary key (printer_id, district_id)
);
create index if not exists printer_service_districts_dist_idx on public.printer_service_districts(district_id);

-- ============ MACHINES, PORTFOLIO, DOCUMENTS ============
create table if not exists public.machines (
  id             uuid primary key default gen_random_uuid(),
  printer_id     uuid not null references public.printers(id) on delete cascade,
  name           text not null,
  technology_id  bigint references public.technologies(id) on delete set null,
  max_print_size text,
  specifications text,
  created_at     timestamptz not null default now()
);
create index if not exists machines_printer_idx on public.machines(printer_id);

create table if not exists public.portfolio_images (
  id         uuid primary key default gen_random_uuid(),
  printer_id uuid not null references public.printers(id) on delete cascade,
  file_path  text not null,
  caption    text,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists portfolio_printer_idx on public.portfolio_images(printer_id);

create table if not exists public.printer_documents (
  id            uuid primary key default gen_random_uuid(),
  printer_id    uuid not null references public.printers(id) on delete cascade,
  doc_type      text not null check (doc_type in ('gst_certificate','company_license','pan_card')),
  file_path     text not null,
  original_name text,
  mime_type     text,
  size_bytes    bigint check (size_bytes is null or size_bytes <= 10485760),
  uploaded_at   timestamptz not null default now(),
  unique (printer_id, doc_type)
);

-- ============ AUDIT TABLES ============
create table if not exists public.verification_logs (
  id          bigint generated always as identity primary key,
  printer_id  uuid not null references public.printers(id) on delete cascade,
  from_status text,
  to_status   text not null,
  actor_id    uuid references public.profiles(id) on delete set null,
  note        text,
  created_at  timestamptz not null default now()
);
create index if not exists verification_logs_printer_idx on public.verification_logs(printer_id);

create table if not exists public.admin_actions (
  id          bigint generated always as identity primary key,
  admin_id    uuid references public.profiles(id) on delete set null,
  action      text not null,
  target_type text not null,
  target_id   uuid,
  details     jsonb,
  created_at  timestamptz not null default now()
);

-- ============ HELPER FUNCTIONS ============
create or replace function public.owns_printer(pid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.printers
                 where id = pid and owner_id = (select auth.uid()));
$$;

create or replace function public.can_edit_printer(pid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.printers
                 where id = pid and owner_id = (select auth.uid())
                   and status in ('draft','rejected','approved'));
$$;

create or replace function public.can_upload_documents(pid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.printers
                 where id = pid and owner_id = (select auth.uid())
                   and status in ('draft','rejected'));
$$;

create or replace function public.is_public_printer(pid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.printers
                 where id = pid and status = 'approved' and is_published);
$$;

revoke all on function public.owns_printer(uuid), public.can_edit_printer(uuid),
  public.can_upload_documents(uuid), public.is_public_printer(uuid) from public, anon;
grant execute on function public.owns_printer(uuid), public.can_edit_printer(uuid),
  public.can_upload_documents(uuid) to authenticated;
grant execute on function public.is_public_printer(uuid) to anon, authenticated;

-- ============ STATUS FUNCTIONS (the only way status changes) ============
create or replace function public.submit_printer_application()
returns void language plpgsql security definer set search_path = '' as $$
declare p public.printers%rowtype; docs int; cats int;
begin
  select * into p from public.printers where owner_id = auth.uid();
  if not found then raise exception 'No printer profile found for this account'; end if;
  if p.status not in ('draft','rejected') then
    raise exception 'An application with status % cannot be submitted', p.status;
  end if;
  if coalesce(trim(p.company_name),'') = '' or coalesce(trim(p.email),'') = ''
     or coalesce(trim(p.phone),'') = '' or coalesce(trim(p.address_line),'') = ''
     or p.district_id is null then
    raise exception 'Complete company name, email, phone, address and district first';
  end if;
  select count(distinct doc_type) into docs from public.printer_documents
    where printer_id = p.id and doc_type in ('gst_certificate','company_license','pan_card');
  if docs < 3 then raise exception 'Upload GST Certificate, Company License and PAN Card first'; end if;
  select count(*) into cats from public.printer_categories where printer_id = p.id;
  if cats < 1 then raise exception 'Select at least one product category first'; end if;

  update public.printers
     set status = 'submitted', submitted_at = now(), rejection_reason = null
   where id = p.id;
  insert into public.verification_logs (printer_id, from_status, to_status, actor_id)
  values (p.id, p.status, 'submitted', auth.uid());
end;
$$;

create or replace function public.admin_set_printer_status(
  p_printer_id uuid, p_new_status text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare old_status text;
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
  if p_new_status not in ('under_review','approved','rejected','suspended') then
    raise exception 'Invalid status %', p_new_status;
  end if;
  if p_new_status in ('rejected','suspended') and coalesce(trim(p_note),'') = '' then
    raise exception 'A note is required to reject or suspend a printer';
  end if;
  select status into old_status from public.printers where id = p_printer_id for update;
  if not found then raise exception 'Printer not found'; end if;
  if old_status = p_new_status then raise exception 'Printer already has status %', p_new_status; end if;

  update public.printers
     set status = p_new_status,
         is_published = (p_new_status = 'approved'),
         reviewed_at = now(),
         reviewed_by = auth.uid(),
         rejection_reason = case when p_new_status in ('rejected','suspended') then p_note else null end
   where id = p_printer_id;

  insert into public.verification_logs (printer_id, from_status, to_status, actor_id, note)
  values (p_printer_id, old_status, p_new_status, auth.uid(), p_note);
  insert into public.admin_actions (admin_id, action, target_type, target_id, details)
  values (auth.uid(), 'printer_status_' || p_new_status, 'printer', p_printer_id,
          jsonb_build_object('from', old_status, 'to', p_new_status, 'note', p_note));
end;
$$;

revoke all on function public.submit_printer_application(),
  public.admin_set_printer_status(uuid, text, text) from public, anon;
grant execute on function public.submit_printer_application(),
  public.admin_set_printer_status(uuid, text, text) to authenticated;

-- ============ SECURITY: PRINTERS ============
alter table public.printers enable row level security;

revoke all on public.printers from anon, authenticated;
-- Public visitors only get public business fields.
grant select (id, company_name, slug, description, email, phone, address_line, district_id,
              postal_code, website, logo_path, cover_path, min_order_quantity,
              monthly_capacity, capacity_unit, status, is_published, created_at, updated_at)
  on public.printers to anon;
grant select on public.printers to authenticated;
-- Status, publishing, slug and review fields are NOT writable from the app.
grant insert (owner_id, company_name, slug, description, email, phone, address_line, district_id,
              postal_code, website, logo_path, cover_path, min_order_quantity,
              monthly_capacity, capacity_unit)
  on public.printers to authenticated;
grant update (company_name, description, email, phone, address_line, district_id,
              postal_code, website, logo_path, cover_path, min_order_quantity,
              monthly_capacity, capacity_unit)
  on public.printers to authenticated;

drop policy if exists "Public read approved" on public.printers;
create policy "Public read approved" on public.printers
  for select to anon, authenticated using (status = 'approved' and is_published);

drop policy if exists "Owner read own" on public.printers;
create policy "Owner read own" on public.printers
  for select to authenticated using (owner_id = (select auth.uid()));

drop policy if exists "Admin all" on public.printers;
create policy "Admin all" on public.printers
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "Owner insert" on public.printers;
create policy "Owner insert" on public.printers
  for insert to authenticated
  with check (
    owner_id = (select auth.uid())
    and exists (select 1 from public.profiles
                where id = (select auth.uid()) and role = 'printer')
  );

drop policy if exists "Owner update" on public.printers;
create policy "Owner update" on public.printers
  for update to authenticated
  using (owner_id = (select auth.uid()) and status in ('draft','rejected','approved'))
  with check (owner_id = (select auth.uid()));

-- ============ SECURITY: CHILD TABLES ============
do $$
declare t text;
begin
  foreach t in array array['printer_categories','printer_technologies','printer_materials',
      'printer_finishing_services','printer_service_districts','machines','portfolio_images']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('grant insert, update, delete on public.%I to authenticated', t);

    execute format('drop policy if exists "Public read" on public.%I', t);
    execute format('create policy "Public read" on public.%I for select to anon, authenticated
                    using (public.is_public_printer(printer_id))', t);
    execute format('drop policy if exists "Owner read" on public.%I', t);
    execute format('create policy "Owner read" on public.%I for select to authenticated
                    using (public.owns_printer(printer_id))', t);
    execute format('drop policy if exists "Admin all" on public.%I', t);
    execute format('create policy "Admin all" on public.%I for all to authenticated
                    using (public.is_admin()) with check (public.is_admin())', t);
    execute format('drop policy if exists "Owner insert" on public.%I', t);
    execute format('create policy "Owner insert" on public.%I for insert to authenticated
                    with check (public.can_edit_printer(printer_id))', t);
    execute format('drop policy if exists "Owner update" on public.%I', t);
    execute format('create policy "Owner update" on public.%I for update to authenticated
                    using (public.can_edit_printer(printer_id))
                    with check (public.can_edit_printer(printer_id))', t);
    execute format('drop policy if exists "Owner delete" on public.%I', t);
    execute format('create policy "Owner delete" on public.%I for delete to authenticated
                    using (public.can_edit_printer(printer_id))', t);
  end loop;
end $$;

-- ============ SECURITY: DOCUMENTS (private) ============
alter table public.printer_documents enable row level security;
revoke all on public.printer_documents from anon, authenticated;
grant select, insert, delete on public.printer_documents to authenticated;

drop policy if exists "Owner read documents" on public.printer_documents;
create policy "Owner read documents" on public.printer_documents
  for select to authenticated using (public.owns_printer(printer_id));
drop policy if exists "Admin read documents" on public.printer_documents;
create policy "Admin read documents" on public.printer_documents
  for select to authenticated using (public.is_admin());
drop policy if exists "Owner add documents" on public.printer_documents;
create policy "Owner add documents" on public.printer_documents
  for insert to authenticated with check (public.can_upload_documents(printer_id));
drop policy if exists "Owner delete documents" on public.printer_documents;
create policy "Owner delete documents" on public.printer_documents
  for delete to authenticated using (public.can_upload_documents(printer_id));

-- ============ SECURITY: AUDIT TABLES (read only) ============
alter table public.verification_logs enable row level security;
alter table public.admin_actions     enable row level security;
revoke all on public.verification_logs, public.admin_actions from anon, authenticated;
grant select on public.verification_logs, public.admin_actions to authenticated;

drop policy if exists "Owner or admin read logs" on public.verification_logs;
create policy "Owner or admin read logs" on public.verification_logs
  for select to authenticated using (public.owns_printer(printer_id) or public.is_admin());
drop policy if exists "Admin read actions" on public.admin_actions;
create policy "Admin read actions" on public.admin_actions
  for select to authenticated using (public.is_admin());