-- AHSAN SPORT: one-time setup for customer accounts, profile photos, feed videos,
-- customer orders, and real visitor counts.
-- Paste this entire file into Supabase SQL Editor and click Run once.
-- Requires the existing public.is_admin() function from the admin setup.

-- AHSAN SPORT customer accounts and profile photos
-- Run this once in Supabase SQL Editor.

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "Customers can read own profile" on public.profiles;
create policy "Customers can read own profile"
on public.profiles for select
to authenticated
using (auth.uid() = user_id);

drop policy if exists "Customers can insert own profile" on public.profiles;
create policy "Customers can insert own profile"
on public.profiles for insert
to authenticated
with check (auth.uid() = user_id);

drop policy if exists "Customers can update own profile" on public.profiles;
create policy "Customers can update own profile"
on public.profiles for update
to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

-- Create a profile automatically when a customer registers.
create or replace function public.handle_new_customer_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (user_id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
after insert on auth.users
for each row execute procedure public.handle_new_customer_profile();

-- Profile photo storage: public can view photos; each customer can manage only their own folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-avatars', 'profile-avatars', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = false, file_size_limit = 5242880, allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "Public can view profile avatars" on storage.objects;
drop policy if exists "Customers can view own avatar" on storage.objects;
create policy "Customers can view own avatar"
on storage.objects for select
to authenticated
using (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Customers can upload own avatar" on storage.objects;
create policy "Customers can upload own avatar"
on storage.objects for insert
to authenticated
with check (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Customers can update own avatar" on storage.objects;
create policy "Customers can update own avatar"
on storage.objects for update
to authenticated
using (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = auth.uid()::text)
with check (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Customers can delete own avatar" on storage.objects;
create policy "Customers can delete own avatar"
on storage.objects for delete
to authenticated
using (bucket_id = 'profile-avatars' and (storage.foldername(name))[1] = auth.uid()::text);


-- AHSAN SPORT mobile-app feed, orders, videos, and visitor statistics
-- Run once in Supabase SQL Editor after the existing products/admin setup.

alter table public.products add column if not exists images text[] not null default '{}';
alter table public.products add column if not exists video_url text;

create table if not exists public.store_order_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete cascade,
  product_name text not null,
  size text not null default '',
  price integer not null check (price >= 0),
  customer_name text not null default '',
  customer_email text not null default '',
  status text not null default 'pending' check (status in ('pending','confirmed','completed','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- This table may already exist from an earlier setup with a different shape.
-- Add missing storefront fields without deleting any existing rows.
alter table public.store_order_requests add column if not exists customer_id uuid references auth.users(id) on delete cascade;
alter table public.store_order_requests add column if not exists product_name text not null default '';
alter table public.store_order_requests add column if not exists size text not null default '';
alter table public.store_order_requests add column if not exists price integer not null default 0;
alter table public.store_order_requests add column if not exists customer_name text not null default '';
alter table public.store_order_requests add column if not exists customer_email text not null default '';
alter table public.store_order_requests add column if not exists status text not null default 'pending';
alter table public.store_order_requests add column if not exists created_at timestamptz not null default now();
alter table public.store_order_requests add column if not exists updated_at timestamptz not null default now();

-- Remove the legacy incompatible FK (products.id is bigint, not uuid).
-- This does not delete order rows or product rows.
alter table public.store_order_requests
  drop constraint if exists store_order_requests_product_id_fkey;

alter table public.store_order_requests enable row level security;

drop policy if exists "Customers can create own store order requests" on public.store_order_requests;
create policy "Customers can create own store order requests"
on public.store_order_requests for insert to authenticated
with check (auth.uid() = customer_id);

drop policy if exists "Customers can read own store order requests" on public.store_order_requests;
create policy "Customers can read own store order requests"
on public.store_order_requests for select to authenticated
using (auth.uid() = customer_id);

drop policy if exists "Admins can read all store order requests" on public.store_order_requests;
create policy "Admins can read all store order requests"
on public.store_order_requests for select to authenticated
using (public.is_admin());

drop policy if exists "Admins can update store order requests" on public.store_order_requests;
create policy "Admins can update store order requests"
on public.store_order_requests for update to authenticated
using (public.is_admin())
with check (public.is_admin());

create table if not exists public.site_visits (
  id bigint generated always as identity primary key,
  visitor_key text not null,
  visited_at timestamptz not null default now()
);
-- Support an older site_visits table without deleting existing visit records.
alter table public.site_visits add column if not exists visitor_key text;
alter table public.site_visits add column if not exists visited_at timestamptz not null default now();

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



-- Allow signed-in customers to read and manage only their own profile rows (RLS policies above still apply).
grant select, insert, update on table public.profiles to authenticated;
