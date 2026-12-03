# Supabase backend setup

The iOS client uses Supabase Auth and PostgREST over URLSession. It does not call private TikTok endpoints.

## Create and configure a project

1. Create a Supabase project at https://supabase.com/dashboard.
2. Open Project Settings → API and copy the Project URL and publishable/anon key.
3. Run the SQL file at supabase/migrations/202612030001_initial_social_schema.sql in the Supabase SQL Editor.
4. Enable email authentication in Authentication → Providers.
5. Supply the Project URL and anon key to the Xcode app build configuration as SUPABASE_URL and SUPABASE_ANON_KEY. These are public client values. Never put a service-role key in the iOS app or Git.

## Schema

- profiles: public user profiles, automatically created for new Auth users
- posts: video/photo posts and captions
- comments, likes, follows
- post-media Storage bucket: public playback, uploads restricted to the authenticated user's UUID folder

Row Level Security is enabled for every public table. Public reads are intentional for public social content; writes are owner-scoped.

## Client status

ProstoTokBackend currently supports email sign-up, password sign-in, and fetching the latest posts. Session persistence in Keychain, refresh/sign-out, uploads, pagination, profile editing, likes/follows/comments mutations, and integration tests remain to be implemented before release.

## Boundary

This backend powers Prosto Tok's own users and content. It does not import TikTok's private For You feed, TikTok accounts, or private messages. TikTok does not expose those private surfaces through a public third-party API.
