grant select on table public.profiles, public.posts, public.comments, public.likes, public.follows to anon, authenticated;
grant update on table public.profiles to authenticated;
grant insert, update, delete on table public.posts to authenticated;
grant insert, delete on table public.comments to authenticated;
grant insert, delete on table public.likes to authenticated;
grant insert, delete on table public.follows to authenticated;