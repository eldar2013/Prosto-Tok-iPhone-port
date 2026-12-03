revoke execute on function public.create_profile_for_new_user() from public, anon, authenticated;

drop policy if exists "Own profile update" on public.profiles;
create policy "Own profile update" on public.profiles for update
using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

drop policy if exists "Own post insert" on public.posts;
create policy "Own post insert" on public.posts for insert
with check ((select auth.uid()) = author_id);
drop policy if exists "Own post update" on public.posts;
create policy "Own post update" on public.posts for update
using ((select auth.uid()) = author_id) with check ((select auth.uid()) = author_id);
drop policy if exists "Own post delete" on public.posts;
create policy "Own post delete" on public.posts for delete
using ((select auth.uid()) = author_id);

drop policy if exists "Own comment insert" on public.comments;
create policy "Own comment insert" on public.comments for insert
with check ((select auth.uid()) = author_id);
drop policy if exists "Own comment delete" on public.comments;
create policy "Own comment delete" on public.comments for delete
using ((select auth.uid()) = author_id);

drop policy if exists "Own like insert" on public.likes;
create policy "Own like insert" on public.likes for insert
with check ((select auth.uid()) = user_id);
drop policy if exists "Own like delete" on public.likes;
create policy "Own like delete" on public.likes for delete
using ((select auth.uid()) = user_id);

drop policy if exists "Own follow insert" on public.follows;
create policy "Own follow insert" on public.follows for insert
with check ((select auth.uid()) = follower_id);
drop policy if exists "Own follow delete" on public.follows;
create policy "Own follow delete" on public.follows for delete
using ((select auth.uid()) = follower_id);