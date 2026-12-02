-- PrintPark database, part 2: profiles, roles, admin rules
-- Safe to run more than once.

-- ============ PROFILES ============
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  role       text not null default 'customer'
             check (role in ('customer', 'printer', 'admin')),
  full_name  text,
  phone      text,
  email      text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.customer_profiles (
  user_id       uuid primary key references public.profiles(id) on delete cascade,
  customer_type text not null default 'individual'
                check (customer_type in ('individual', 'business')),
  company_name  text,
  gst_number    text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

-- ============ HELPER FUNCTIONS ============
create or replace function public.set_updated_at()
returns trigger language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

drop trigger if exists customer_profiles_updated_at on public.customer_profiles;
create trigger customer_profiles_updated_at before update on public.customer_profiles
  for each row execute function public.set_updated_at();

-- True only when the logged-in user is an admin.
create or replace function public.is_admin()
returns boolean language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- Creates a profile whenever someone signs up.
-- Only 'customer' or 'printer' can ever be chosen. 'admin' is never accepted here.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, role, full_name, phone, email)
  values (
    new.id,
    case when new.raw_user_meta_data->>'role' = 'printer' then 'printer' else 'customer' end,
    nullif(new.raw_user_meta_data->>'full_name', ''),
    nullif(new.raw_user_meta_data->>'phone', ''),
    new.email
  );
  return new;
end;
$$;
revoke all on function public.handle_new_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============ SECURITY: PROFILES ============
alter table public.profiles          enable row level security;
alter table public.customer_profiles enable row level security;

-- Column-level limits: users can change only their name and phone.
-- Role and email can never be changed from the app.
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, phone) on public.profiles to authenticated;

drop policy if exists "Read own profile or admin" on public.profiles;
create policy "Read own profile or admin" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or public.is_admin());

drop policy if exists "Update own profile" on public.profiles;
create policy "Update own profile" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Customer profiles: own row only, admins can read all.
revoke all on public.customer_profiles from anon, authenticated;
grant select, insert, update on public.customer_profiles to authenticated;

drop policy if exists "Read own customer profile or admin" on public.customer_profiles;
create policy "Read own customer profile or admin" on public.customer_profiles
  for select to authenticated
  using (user_id = (select auth.uid()) or public.is_admin());

drop policy if exists "Create own customer profile" on public.customer_profiles;
create policy "Create own customer profile" on public.customer_profiles
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.profiles
                where id = (select auth.uid()) and role = 'customer')
  );

drop policy if exists "Update own customer profile" on public.customer_profiles;
create policy "Update own customer profile" on public.customer_profiles
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- ============ SECURITY: ADMINS MANAGE LOCATIONS AND MASTER DATA ============
do $$
declare t text;
begin
  foreach t in array array['countries','states','districts','categories',
                           'technologies','materials','finishing_services']
  loop
    execute format('drop policy if exists "Admin read all" on public.%I', t);
    execute format('create policy "Admin read all" on public.%I
                    for select to authenticated using (public.is_admin())', t);
    execute format('drop policy if exists "Admin write" on public.%I', t);
    execute format('create policy "Admin write" on public.%I
                    for all to authenticated
                    using (public.is_admin()) with check (public.is_admin())', t);
    execute format('grant insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;