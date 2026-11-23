-- Parvaaz AI Incubator: student portal database
-- Run this once in Supabase: Dashboard -> SQL Editor -> New query -> paste -> Run.
--
-- Roles
--   admin       the Parvaaz team: everything, plus courses, approving people and assigning roles
--   instructor  adds sessions and homework, reads all submissions, gives feedback, offers office hours
--   mentor      offers office hours and sees who booked them
--   student     sees their course, completed sessions and next week's preview, submits homework,
--               reads their own feedback, books office hours
--   pending     signed up but not yet approved: sees nothing
--
-- Every rule below is enforced by the database (row level security), not only by the portal page.

-- ---------------------------------------------------------------------------
-- Cohorts: one row per cohort. Several cohorts can run at once, each on its own
-- course trajectory (16-week course, 2-week crash course, or another one).
-- Students, sessions and homework all belong to one cohort.
-- (The table keeps the name "courses" so the rest of the setup stays simple.)
-- ---------------------------------------------------------------------------
create table public.courses (
  id             uuid primary key default gen_random_uuid(),
  cohort_number  integer unique,                    -- Cohort 1, Cohort 2, ...
  name           text not null,                     -- the course trajectory, e.g. "16-week course"
  weeks          integer not null default 16 check (weeks between 1 and 104),
  cohort         text not null default '',          -- details, e.g. "GNDEC, Aug 2026"
  location     text not null default '',
  start_date   date,
  end_date     date,
  description  text not null default '',
  created_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- People
-- ---------------------------------------------------------------------------
create type public.app_role as enum ('pending', 'student', 'mentor', 'instructor', 'admin');

create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  email       text not null,
  full_name   text not null default '',
  headline    text not null default '',
  bio         text not null default '',
  meeting_link text not null default '',  -- a host's standing Google Meet or Zoom link for office hours
  role        public.app_role not null default 'pending',
  course_id   uuid references public.courses (id) on delete set null,
  created_at  timestamptz not null default now()
);

-- A profile is created automatically the first time someone signs in.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, email) values (new.id, new.email);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- The signed-in person's role and course, used by the policies below.
create function public.my_role()
returns public.app_role
language sql stable
security definer set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

create function public.my_course()
returns uuid
language sql stable
security definer set search_path = public
as $$
  select course_id from public.profiles where id = auth.uid();
$$;

create function public.is_staff()
returns boolean
language sql stable
security definer set search_path = public
as $$
  select coalesce(public.my_role() in ('instructor', 'admin'), false);
$$;

create function public.is_approved()
returns boolean
language sql stable
security definer set search_path = public
as $$
  select coalesce(public.my_role() <> 'pending', false);
$$;

-- Only admins change roles and courses, through this function.
create function public.set_user_access(target uuid, new_role public.app_role, new_course uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  if public.my_role() is distinct from 'admin' then
    raise exception 'Only admins can change roles';
  end if;
  if target = auth.uid() and new_role <> 'admin' then
    raise exception 'Admins cannot remove their own admin role';
  end if;
  update public.profiles set role = new_role, course_id = new_course where id = target;
end;
$$;

alter table public.profiles enable row level security;

create policy "people read their own profile"
  on public.profiles for select
  using (id = auth.uid());

create policy "staff read every profile"
  on public.profiles for select
  using (public.is_staff());

create policy "approved people read mentor and instructor profiles"
  on public.profiles for select
  using (public.is_approved() and role in ('mentor', 'instructor', 'admin'));

-- People may change only their own name and mentor details; role and course go through set_user_access.
revoke update on public.profiles from authenticated;
grant update (full_name, headline, bio, meeting_link) on public.profiles to authenticated;

create policy "people update their own profile"
  on public.profiles for update
  using (id = auth.uid())
  with check (id = auth.uid());

alter table public.courses enable row level security;

create policy "approved people read courses"
  on public.courses for select
  using (public.is_approved());

create policy "admins manage courses"
  on public.courses for all
  using (public.my_role() = 'admin')
  with check (public.my_role() = 'admin');

-- ---------------------------------------------------------------------------
-- Instructors assigned to cohorts (an instructor can teach several cohorts)
-- ---------------------------------------------------------------------------
create table if not exists public.cohort_instructors (
  course_id      uuid not null references public.courses (id) on delete cascade,
  instructor_id  uuid not null references public.profiles (id) on delete cascade,
  primary key (course_id, instructor_id)
);

alter table public.cohort_instructors enable row level security;

drop policy if exists "approved people read instructor assignments" on public.cohort_instructors;
create policy "approved people read instructor assignments"
  on public.cohort_instructors for select using (public.is_approved());
drop policy if exists "admins assign instructors" on public.cohort_instructors;
create policy "admins assign instructors"
  on public.cohort_instructors for all
  using (public.my_role() = 'admin') with check (public.my_role() = 'admin');

-- Admins work on every cohort; instructors only on the cohorts they're assigned to.
create or replace function public.teaches(cohort uuid)
returns boolean
language sql stable
security definer set search_path = public
as $$
  select public.my_role() = 'admin'
      or (public.my_role() = 'instructor' and exists (
            select 1 from public.cohort_instructors ci
             where ci.course_id = cohort and ci.instructor_id = auth.uid()));
$$;

create or replace function public.teaches_lesson(lesson uuid)
returns boolean
language plpgsql stable
security definer set search_path = public
as $$
begin
  return public.teaches((select course_id from public.lessons where id = lesson));
end;
$$;

create or replace function public.teaches_submission(sub uuid)
returns boolean
language plpgsql stable
security definer set search_path = public
as $$
begin
  return public.teaches_lesson((select lesson_id from public.submissions where id = sub));
end;
$$;

-- ---------------------------------------------------------------------------
-- Sessions (lesson plans) and homework
-- ---------------------------------------------------------------------------
create table public.lessons (
  id               uuid primary key default gen_random_uuid(),
  course_id        uuid references public.courses (id) on delete cascade,  -- empty = every course
  position         integer not null default 1,
  title            text not null,
  session_date     date,
  preview          text not null default '',   -- shown to students the week before the session
  plan             text not null default '',   -- shown once the session has happened
  homework         text not null default '',
  due_date         date,
  attachment_path  text,
  attachment_name  text,
  created_by       uuid references public.profiles (id) default auth.uid(),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

alter table public.lessons enable row level security;

create policy "students read their own course's sessions"
  on public.lessons for select
  using (public.my_role() = 'student' and (course_id is null or course_id = public.my_course()));

create policy "staff and mentors read all sessions"
  on public.lessons for select
  using (public.my_role() in ('mentor', 'instructor', 'admin'));

create policy "staff add sessions"
  on public.lessons for insert
  with check (public.teaches(course_id));

create policy "staff edit sessions"
  on public.lessons for update
  using (public.teaches(course_id))
  with check (public.teaches(course_id));

create policy "staff delete sessions"
  on public.lessons for delete
  using (public.teaches(course_id));

-- ---------------------------------------------------------------------------
-- Homework submissions: one per student per session
-- ---------------------------------------------------------------------------
create table public.submissions (
  id            uuid primary key default gen_random_uuid(),
  lesson_id     uuid not null references public.lessons (id) on delete cascade,
  student_id    uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  answer        text not null default '',
  link          text not null default '',
  file_path     text,
  file_name     text,
  submitted_at  timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (lesson_id, student_id)
);

alter table public.submissions enable row level security;

create policy "students read their own submissions"
  on public.submissions for select
  using (student_id = auth.uid());

create policy "staff read every submission"
  on public.submissions for select
  using (public.teaches_lesson(lesson_id));

create policy "students submit their own homework"
  on public.submissions for insert
  with check (student_id = auth.uid() and public.my_role() = 'student');

create policy "students update their own homework"
  on public.submissions for update
  using (student_id = auth.uid() and public.my_role() = 'student')
  with check (student_id = auth.uid() and public.my_role() = 'student');

-- ---------------------------------------------------------------------------
-- Instructor feedback: one per submission
-- ---------------------------------------------------------------------------
create table public.feedback (
  id             uuid primary key default gen_random_uuid(),
  submission_id  uuid not null unique references public.submissions (id) on delete cascade,
  instructor_id  uuid references public.profiles (id) default auth.uid(),
  comment        text not null default '',
  grade          text not null default '',
  updated_at     timestamptz not null default now()
);

alter table public.feedback enable row level security;

create policy "students read feedback on their own work"
  on public.feedback for select
  using (exists (
    select 1 from public.submissions s
     where s.id = submission_id and s.student_id = auth.uid()
  ));

create policy "staff read all feedback"
  on public.feedback for select
  using (public.teaches_submission(submission_id));

create policy "staff give feedback"
  on public.feedback for insert
  with check (public.teaches_submission(submission_id));

create policy "staff edit feedback"
  on public.feedback for update
  using (public.teaches_submission(submission_id))
  with check (public.teaches_submission(submission_id));

-- ---------------------------------------------------------------------------
-- Attrition: each student's status in their cohort, recorded by staff
-- ---------------------------------------------------------------------------
create table public.enrollment_status (
  student_id   uuid not null references public.profiles (id) on delete cascade,
  course_id    uuid not null references public.courses (id) on delete cascade,
  status       text not null default 'active' check (status in ('active', 'dropped', 'deferred', 'completed')),
  changed_on   date,
  reason       text not null default '',
  recorded_by  uuid references public.profiles (id) default auth.uid(),
  updated_at   timestamptz not null default now(),
  primary key (student_id, course_id)
);

alter table public.enrollment_status enable row level security;

-- Only staff see and record attrition; students never see the reason recorded about them.
create policy "staff read attrition" on public.enrollment_status for select using (public.teaches(course_id));
create policy "staff record attrition" on public.enrollment_status for insert with check (public.teaches(course_id));
create policy "staff update attrition" on public.enrollment_status for update using (public.teaches(course_id)) with check (public.teaches(course_id));
create policy "staff delete attrition" on public.enrollment_status for delete using (public.teaches(course_id));

-- ---------------------------------------------------------------------------
-- Office hours: 30-minute slots offered by mentors and instructors
-- ---------------------------------------------------------------------------
create table public.office_hours (
  id            uuid primary key default gen_random_uuid(),
  host_id       uuid not null references public.profiles (id) on delete cascade default auth.uid(),
  starts_at     timestamptz not null,
  minutes       integer not null default 30 check (minutes between 10 and 120),
  meeting_link  text not null default '',
  booked_by     uuid references public.profiles (id) on delete set null,
  booked_at     timestamptz,
  topic         text not null default '',
  created_at    timestamptz not null default now(),
  unique (host_id, starts_at)
);

alter table public.office_hours enable row level security;

create policy "students see open slots and their own bookings"
  on public.office_hours for select
  using (public.my_role() = 'student' and ((booked_by is null and starts_at > now()) or booked_by = auth.uid()));

create policy "hosts see their own slots"
  on public.office_hours for select
  using (host_id = auth.uid());

create policy "staff see all slots"
  on public.office_hours for select
  using (public.is_staff());

create policy "mentors and staff add their own slots"
  on public.office_hours for insert
  with check (host_id = auth.uid() and public.my_role() in ('mentor', 'instructor', 'admin') and booked_by is null);

create policy "hosts delete their own slots, admins any"
  on public.office_hours for delete
  using (host_id = auth.uid() or public.my_role() = 'admin');

-- Hosts read the profile of whoever booked them.
create policy "hosts read the people who booked them"
  on public.profiles for select
  using (exists (select 1 from public.office_hours o where o.host_id = auth.uid() and o.booked_by = profiles.id));

-- Students book and cancel only through these functions, so two students can never take the same slot.
create function public.book_office_hour(slot uuid, booking_topic text)
returns void
language plpgsql
security definer set search_path = public
as $$
declare
  upcoming integer;
begin
  if public.my_role() is distinct from 'student' then
    raise exception 'Only students can book office hours';
  end if;
  select count(*) into upcoming from public.office_hours
   where booked_by = auth.uid() and starts_at > now();
  if upcoming >= 3 then
    raise exception 'You already have 3 upcoming bookings. Cancel one to book another.';
  end if;
  update public.office_hours
     set booked_by = auth.uid(), booked_at = now(), topic = left(coalesce(booking_topic, ''), 500)
   where id = slot and booked_by is null and starts_at > now();
  if not found then
    raise exception 'Sorry, that slot was just taken. Pick another time.';
  end if;
end;
$$;

create function public.cancel_office_hour(slot uuid)
returns void
language plpgsql
security definer set search_path = public
as $$
begin
  update public.office_hours
     set booked_by = null, booked_at = null, topic = ''
   where id = slot and booked_by = auth.uid() and starts_at > now();
  if not found then
    raise exception 'This booking can no longer be cancelled.';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- File storage (private buckets; files are opened through short-lived links)
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit)
values ('lesson-files', 'lesson-files', false, 20971520),
       ('homework-files', 'homework-files', false, 20971520);

create policy "approved people read lesson files"
  on storage.objects for select
  using (bucket_id = 'lesson-files' and public.my_role() in ('student', 'mentor', 'instructor', 'admin'));

create policy "staff upload lesson files"
  on storage.objects for insert
  with check (bucket_id = 'lesson-files' and public.is_staff());

create policy "staff delete lesson files"
  on storage.objects for delete
  using (bucket_id = 'lesson-files' and public.is_staff());

-- Homework files: each student uses their own folder (named with their user id).
create policy "students read their own homework files"
  on storage.objects for select
  using (bucket_id = 'homework-files' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "staff read all homework files"
  on storage.objects for select
  using (bucket_id = 'homework-files' and public.is_staff());

create policy "students upload into their own folder"
  on storage.objects for insert
  with check (
    bucket_id = 'homework-files'
    and (storage.foldername(name))[1] = auth.uid()::text
    and public.my_role() = 'student'
  );

create policy "students replace their own homework files"
  on storage.objects for update
  using (bucket_id = 'homework-files' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------------------
-- Table permissions for signed-in users
-- (Newer Supabase projects don't grant these automatically. Row level security above still
-- decides which rows each role sees. Signed-out visitors get no table access at all.)
-- ---------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant execute on all functions in schema public to authenticated;
revoke update on public.profiles from authenticated;
grant update (full_name, headline, bio, meeting_link) on public.profiles to authenticated;
revoke all on all tables in schema public from anon;

-- ---------------------------------------------------------------------------
-- Make yourself the first admin
-- ---------------------------------------------------------------------------
-- 1. Open the portal and sign in once with your email (this creates your profile).
-- 2. Then run this line here, with your own email:
--
--    update public.profiles set role = 'admin' where email = 'parvaazincubator@gmail.com';
--
-- After that, create courses in the portal's Courses tab and approve everyone else from People and roles.
