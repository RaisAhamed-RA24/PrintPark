-- PrintPark database, part 1: locations and master data
-- Safe to run more than once.

-- ============ LOCATIONS ============
create table if not exists public.countries (
  id        bigint generated always as identity primary key,
  name      text not null unique,
  iso_code  char(2) not null unique,
  is_active boolean not null default true
);

create table if not exists public.states (
  id         bigint generated always as identity primary key,
  country_id bigint not null references public.countries(id) on delete restrict,
  name       text not null,
  slug       text not null,
  is_active  boolean not null default true,
  unique (country_id, slug)
);

create table if not exists public.districts (
  id        bigint generated always as identity primary key,
  state_id  bigint not null references public.states(id) on delete restrict,
  name      text not null,
  slug      text not null,
  is_active boolean not null default true,
  unique (state_id, slug)
);
create index if not exists districts_state_id_idx on public.districts(state_id);

-- ============ MASTER DATA ============
create table if not exists public.categories (
  id            bigint generated always as identity primary key,
  name          text not null unique,
  slug          text not null unique,
  service_group text not null check (service_group in ('printing', 'packaging')),
  sort_order    int not null default 0,
  is_active     boolean not null default true
);

create table if not exists public.technologies (
  id         bigint generated always as identity primary key,
  name       text not null unique,
  slug       text not null unique,
  sort_order int not null default 0,
  is_active  boolean not null default true
);

create table if not exists public.materials (
  id         bigint generated always as identity primary key,
  name       text not null unique,
  slug       text not null unique,
  sort_order int not null default 0,
  is_active  boolean not null default true
);

create table if not exists public.finishing_services (
  id         bigint generated always as identity primary key,
  name       text not null unique,
  slug       text not null unique,
  sort_order int not null default 0,
  is_active  boolean not null default true
);

-- ============ SECURITY ============
alter table public.countries          enable row level security;
alter table public.states             enable row level security;
alter table public.districts          enable row level security;
alter table public.categories         enable row level security;
alter table public.technologies       enable row level security;
alter table public.materials          enable row level security;
alter table public.finishing_services enable row level security;

-- Everyone may read active rows. Nobody can write from the app yet.
drop policy if exists "Public read" on public.countries;
create policy "Public read" on public.countries for select to anon, authenticated using (is_active);
drop policy if exists "Public read" on public.states;
create policy "Public read" on public.states for select to anon, authenticated using (is_active);
drop policy if exists "Public read" on public.districts;
create policy "Public read" on public.districts for select to anon, authenticated using (is_active);
drop policy if exists "Public read" on public.categories;
create policy "Public read" on public.categories for select to anon, authenticated using (is_active);
drop policy if exists "Public read" on public.technologies;
create policy "Public read" on public.technologies for select to anon, authenticated using (is_active);
drop policy if exists "Public read" on public.materials;
create policy "Public read" on public.materials for select to anon, authenticated using (is_active);
drop policy if exists "Public read" on public.finishing_services;
create policy "Public read" on public.finishing_services for select to anon, authenticated using (is_active);

grant select on public.countries, public.states, public.districts,
  public.categories, public.technologies, public.materials,
  public.finishing_services to anon, authenticated;

-- ============ STARTER DATA ============
insert into public.countries (name, iso_code) values ('India', 'IN')
on conflict do nothing;

insert into public.states (country_id, name, slug)
select id, 'Tamil Nadu', 'tamil-nadu' from public.countries where iso_code = 'IN'
on conflict do nothing;

insert into public.districts (state_id, name, slug)
select s.id, d.name, lower(regexp_replace(d.name, '[^a-zA-Z0-9]+', '-', 'g'))
from public.states s,
(values
  ('Ariyalur'),('Chengalpattu'),('Chennai'),('Coimbatore'),('Cuddalore'),
  ('Dharmapuri'),('Dindigul'),('Erode'),('Kallakurichi'),('Kancheepuram'),
  ('Kanyakumari'),('Karur'),('Krishnagiri'),('Madurai'),('Mayiladuthurai'),
  ('Nagapattinam'),('Namakkal'),('Perambalur'),('Pudukkottai'),('Ramanathapuram'),
  ('Ranipet'),('Salem'),('Sivaganga'),('Tenkasi'),('Thanjavur'),
  ('The Nilgiris'),('Theni'),('Thoothukudi'),('Tiruchirappalli'),('Tirunelveli'),
  ('Tirupathur'),('Tiruppur'),('Tiruvallur'),('Tiruvannamalai'),('Tiruvarur'),
  ('Vellore'),('Viluppuram'),('Virudhunagar')
) as d(name)
where s.slug = 'tamil-nadu'
on conflict do nothing;

insert into public.categories (name, slug, service_group, sort_order) values
  ('Business cards', 'business-cards', 'printing', 1),
  ('Brochures', 'brochures', 'printing', 2),
  ('Flyers', 'flyers', 'printing', 3),
  ('Posters', 'posters', 'printing', 4),
  ('Magazines', 'magazines', 'printing', 5),
  ('Books', 'books', 'printing', 6),
  ('Labels', 'labels', 'printing', 7),
  ('Stickers', 'stickers', 'printing', 8),
  ('Paper bags', 'paper-bags', 'packaging', 9),
  ('Corrugated boxes', 'corrugated-boxes', 'packaging', 10),
  ('Cartons', 'cartons', 'packaging', 11),
  ('Product packaging', 'product-packaging', 'packaging', 12),
  ('Custom packaging', 'custom-packaging', 'packaging', 13)
on conflict do nothing;

insert into public.technologies (name, slug, sort_order) values
  ('Offset printing', 'offset', 1),
  ('Digital printing', 'digital', 2),
  ('Flexographic printing', 'flexographic', 3),
  ('Gravure printing', 'gravure', 4),
  ('Screen printing', 'screen', 5),
  ('Other', 'other', 6)
on conflict do nothing;

insert into public.materials (name, slug, sort_order) values
  ('Art paper', 'art-paper', 1),
  ('Art board', 'art-board', 2),
  ('Maplitho paper', 'maplitho-paper', 3),
  ('Duplex board', 'duplex-board', 4),
  ('Kraft paper', 'kraft-paper', 5),
  ('Corrugated board', 'corrugated-board', 6),
  ('Self-adhesive paper', 'self-adhesive-paper', 7),
  ('Plastic film', 'plastic-film', 8)
on conflict do nothing;

insert into public.finishing_services (name, slug, sort_order) values
  ('Lamination', 'lamination', 1),
  ('UV coating', 'uv-coating', 2),
  ('Embossing', 'embossing', 3),
  ('Foil stamping', 'foil-stamping', 4),
  ('Die cutting', 'die-cutting', 5),
  ('Binding', 'binding', 6)
on conflict do nothing;