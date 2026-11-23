-- Parvaaz portal update 2: table permissions for signed-in users
-- Newer Supabase projects no longer let signed-in users reach tables automatically, so the
-- portal sees "permission denied" everywhere. Run this ONCE (Supabase -> SQL Editor -> New query
-- -> paste -> Run). It's safe to run again, and harmless on older projects.
--
-- This only opens the door: the row level security rules in schema.sql still decide exactly
-- which rows each role can see or change. Signed-out visitors ("anon") get no table access at all.

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant execute on all functions in schema public to authenticated;

-- People may change only their own name and mentor details; role and cohort go through set_user_access.
revoke update on public.profiles from authenticated;
grant update (full_name, headline, bio, meeting_link) on public.profiles to authenticated;

-- Signed-out visitors never touch the tables directly
revoke all on all tables in schema public from anon;
