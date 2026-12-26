-- AHSAN SPORT mobile-app feed, orders, videos, and visitor statistics
-- Run once in Supabase SQL Editor after the existing products/admin setup.

alter table public.products add column if not exists images text[] not null default '{}';
alter table public.products add column if not exists video_url text;

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  price integer not null check (price >= 0),
  customer_name text not null default '',
  customer_email text not null default '',
  status text not null default 'pending' check (status in ('pending','confirmed','completed','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.orders enable row level security;

drop policy if exists "Customers can create own orders" on public.orders;
create policy "Customers can create own orders"
on public.orders for insert to authenticated
with check (auth.uid() = customer_id);

drop policy if exists "Customers can read own orders" on public.orders;
create policy "Customers can read own orders"
on public.orders for select to authenticated
using (auth.uid() = customer_id);

drop policy if exists "Admins can read all orders" on public.orders;
create policy "Admins can read all orders"
on public.orders for select to authenticated
using (public.is_admin());

drop policy if exists "Admins can update orders" on public.orders;
create policy "Admins can update orders"
on public.orders for update to authenticated
using (public.is_admin())
with check (public.is_admin());

create table if not exists public.site_visits (
  id bigint generated always as identity primary key,
  visitor_key text not null,
  visited_at timestamptz not null default now()
);
alter table public.site_visits enable row level security;

drop policy if exists "Visitors can record a visit" on public.site_visits;
create policy "Visitors can record a visit"
on public.site_visits for insert to anon, authenticated
with check (length(visitor_key) between 16 and 80);

drop policy if exists "Admins can read visit totals" on public.site_visits;
create policy "Admins can read visit totals"
on public.site_visits for select to authenticated
using (public.is_admin());

-- Store product videos separately from product images.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-videos', 'product-videos', true, 52428800, array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do update
set public = true, file_size_limit = 52428800, allowed_mime_types = array['video/mp4','video/webm','video/quicktime'];

drop policy if exists "Public can view product videos" on storage.objects;
create policy "Public can view product videos"
on storage.objects for select
using (bucket_id = 'product-videos');

drop policy if exists "Admins can upload product videos" on storage.objects;
create policy "Admins can upload product videos"
on storage.objects for insert to authenticated
with check (bucket_id = 'product-videos' and public.is_admin());

drop policy if exists "Admins can update product videos" on storage.objects;
create policy "Admins can update product videos"
on storage.objects for update to authenticated
using (bucket_id = 'product-videos' and public.is_admin())
with check (bucket_id = 'product-videos' and public.is_admin());

drop policy if exists "Admins can delete product videos" on storage.objects;
create policy "Admins can delete product videos"
on storage.objects for delete to authenticated
using (bucket_id = 'product-videos' and public.is_admin());
