-- Parvaaz portal update 1: cohorts and attrition
-- Run this ONCE on a database that was set up with an earlier schema.sql
-- (Supabase -> SQL Editor -> New query -> paste -> Run). New setups don't need it.
--
-- Adds a cohort number and a number of weeks to each cohort, and lets a cohort follow any
-- course trajectory instead of only "16-week" or "2-week". Existing data is kept.

alter table public.courses add column if not exists cohort_number integer;
alter table public.courses add column if not exists weeks integer not null default 16;

-- Carry over what the old format column said, then retire it (skipped if already done)
do $$
begin
  if exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'courses' and column_name = 'format') then
    update public.courses set weeks = 2 where format = '2-week';
    alter table public.courses drop column format;
  end if;
end;
$$;

alter table public.courses drop constraint if exists courses_weeks_check;
alter table public.courses add constraint courses_weeks_check check (weeks between 1 and 104);
create unique index if not exists courses_cohort_number_key on public.courses (cohort_number);

-- Number any existing cohorts in the order they start, so every cohort has a number
with numbered as (
  select id, row_number() over (order by start_date nulls last, created_at) as n
    from public.courses where cohort_number is null
)
update public.courses c
   set cohort_number = numbered.n + coalesce((select max(cohort_number) from public.courses), 0)
  from numbered where c.id = numbered.id;

-- ---------------------------------------------------------------------------
-- Attrition: each student's status in their cohort, recorded by staff
-- ---------------------------------------------------------------------------
create table if not exists public.enrollment_status (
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

-- Instructors now work only on their own cohorts (admins on all)
drop policy if exists "staff add sessions" on public.lessons;
create policy "staff add sessions"
  on public.lessons for insert
  with check (public.teaches(course_id));
drop policy if exists "staff edit sessions" on public.lessons;
create policy "staff edit sessions"
  on public.lessons for update
  using (public.teaches(course_id))
  with check (public.teaches(course_id));
drop policy if exists "staff delete sessions" on public.lessons;
create policy "staff delete sessions"
  on public.lessons for delete
  using (public.teaches(course_id));
drop policy if exists "staff read every submission" on public.submissions;
create policy "staff read every submission"
  on public.submissions for select
  using (public.teaches_lesson(lesson_id));
drop policy if exists "staff read all feedback" on public.feedback;
create policy "staff read all feedback"
  on public.feedback for select
  using (public.teaches_submission(submission_id));
drop policy if exists "staff give feedback" on public.feedback;
create policy "staff give feedback"
  on public.feedback for insert
  with check (public.teaches_submission(submission_id));
drop policy if exists "staff edit feedback" on public.feedback;
create policy "staff edit feedback"
  on public.feedback for update
  using (public.teaches_submission(submission_id))
  with check (public.teaches_submission(submission_id));

-- Attrition: only admins and the cohort's instructors see and record it; students never see the reason recorded about them.
drop policy if exists "staff read attrition" on public.enrollment_status;
create policy "staff read attrition" on public.enrollment_status for select using (public.teaches(course_id));
drop policy if exists "staff record attrition" on public.enrollment_status;
create policy "staff record attrition" on public.enrollment_status for insert with check (public.teaches(course_id));
drop policy if exists "staff update attrition" on public.enrollment_status;
create policy "staff update attrition" on public.enrollment_status for update using (public.teaches(course_id)) with check (public.teaches(course_id));
drop policy if exists "staff delete attrition" on public.enrollment_status;
create policy "staff delete attrition" on public.enrollment_status for delete using (public.teaches(course_id));
