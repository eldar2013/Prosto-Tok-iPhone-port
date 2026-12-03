create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique not null check (char_length(username) between 3 and 24),
 display_name text not null default '', bio text not null default '', avatar_url text,
 created_at timestamptz not null default now()
);
create table if not exists public.posts (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references public.profiles(id) on delete cascade,
 caption text not null default '' check (char_length(caption) <= 2200),
 media_url text not null, media_type text not null check (media_type in ('video','photo')),
 created_at timestamptz not null default now()
);
create index if not exists posts_created_at_idx on public.posts(created_at desc);
create table if not exists public.comments (
 id uuid primary key default gen_random_uuid(), post_id uuid not null references public.posts(id) on delete cascade,
 author_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check (char_length(body) between 1 and 1000), created_at timestamptz not null default now()
);
create table if not exists public.likes (
 post_id uuid not null references public.posts(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(post_id,user_id)
);
create table if not exists public.follows (
 follower_id uuid not null references public.profiles(id) on delete cascade,
 followed_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(follower_id,followed_id),
 check(follower_id <> followed_id)
);
create or replace function public.create_profile_for_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare requested_username text;
begin
 requested_username := coalesce(nullif(new.raw_user_meta_data ->> 'username',''),'user_' || substr(new.id::text,1,8));
 insert into public.profiles(id,username,display_name)
 values(new.id,requested_username,coalesce(new.raw_user_meta_data ->> 'display_name',''));
 return new;
end; $$;
drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile after insert on auth.users
 for each row execute procedure public.create_profile_for_new_user();

alter table public.profiles enable row level security;
alter table public.posts enable row level security;
alter table public.comments enable row level security;
alter table public.likes enable row level security;
alter table public.follows enable row level security;
create policy "Profiles readable" on public.profiles for select using(true);
create policy "Own profile update" on public.profiles for update using(auth.uid()=id) with check(auth.uid()=id);
create policy "Posts readable" on public.posts for select using(true);
create policy "Own post insert" on public.posts for insert with check(auth.uid()=author_id);
create policy "Own post update" on public.posts for update using(auth.uid()=author_id) with check(auth.uid()=author_id);
create policy "Own post delete" on public.posts for delete using(auth.uid()=author_id);
create policy "Comments readable" on public.comments for select using(true);
create policy "Own comment insert" on public.comments for insert with check(auth.uid()=author_id);
create policy "Own comment delete" on public.comments for delete using(auth.uid()=author_id);
create policy "Likes readable" on public.likes for select using(true);
create policy "Own like insert" on public.likes for insert with check(auth.uid()=user_id);
create policy "Own like delete" on public.likes for delete using(auth.uid()=user_id);
create policy "Follows readable" on public.follows for select using(true);
create policy "Own follow insert" on public.follows for insert with check(auth.uid()=follower_id);
create policy "Own follow delete" on public.follows for delete using(auth.uid()=follower_id);

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('post-media','post-media',true,104857600,array['video/mp4','video/quicktime','image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
create policy "Post media public read" on storage.objects for select using(bucket_id='post-media');
create policy "User uploads own folder" on storage.objects for insert to authenticated
 with check(bucket_id='post-media' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "User deletes own media" on storage.objects for delete to authenticated
 using(bucket_id='post-media' and owner_id=auth.uid()::text);
