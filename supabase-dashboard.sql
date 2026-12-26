-- AHSAN SPORT: social-style feed, media and private visitor dashboard
-- Run this once in Supabase SQL Editor after the existing store setup.

alter table public.products
  add column if not exists images text[] not null default '{}',
  add column if not exists video_url text;

create table if not exists public.site_visits (
  id uuid primary key default gen_random_uuid(),
  visitor_key uuid not null,
  visited_at timestamptz not null default now()
);

alter table public.site_visits enable row level security;

drop policy if exists "Anyone can record a visit" on public.site_visits;
create policy "Anyone can record a visit"
on public.site_visits for insert
to anon, authenticated
with check (true);

drop policy if exists "Admins can read visits" on public.site_visits;
create policy "Admins can read visits"
on public.site_visits for select
to authenticated
using (public.is_admin());

-- Allow image and video uploads; keep the bucket public for storefront media.
update storage.buckets
set public = true,
    file_size_limit = 52428800,
    allowed_mime_types = array[
      'image/jpeg','image/png','image/webp',
      'video/mp4','video/webm','video/quicktime'
    ]
where id = 'product-images';

