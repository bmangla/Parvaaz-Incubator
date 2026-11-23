# Parvaaz AI Training Programme website and student portal

This folder is the whole website:

| File | What it is |
|---|---|
| `index.html` | The public program site (what anyone sees) |
| `portal.html` | The student portal: sign-in, cohorts, sessions, homework, feedback, attrition, office hours |
| `config.js` | Your Supabase Project URL and publishable key go here |
| `supabase/schema.sql` | Sets up a new database, its roles and security rules |
| `supabase/update-1-cohorts.sql` | One-time update for a database set up before cohorts were added |

Until `config.js` has your keys, the portal opens in **preview mode** with example data and buttons to see each role. Nothing is saved in preview mode.

## How cohorts work
- A **cohort** is one group of students going through a course together: Cohort 1, Cohort 2, and so on.
- Each cohort follows a **course trajectory**: the 16-week course, the 2-week crash course, or another one you name.
- **Several cohorts can run at the same time**, including several on the same trajectory. For example, two 16-week cohorts can run at different colleges while two crash-course cohorts run in December.
- Each **student** belongs to one cohort.
- Each **instructor** can be assigned to one or more cohorts, and sees and manages only those.
- **Sessions, lesson plans and homework** belong to one cohort. To reuse a cohort's sessions for a new cohort, use **Sessions → Copy all sessions from one cohort to another**. Dates move to match the new cohort's start date.
- **Attrition** is recorded per cohort: in **Cohorts → Roster and attrition**, mark a student as Active, Dropped out, Deferred or Completed, with a date and a reason. The Overview shows each cohort's attrition rate. Students never see the reason.

## Roles

| Role | Can do |
|---|---|
| Admin | Everything, on every cohort: create cohorts, assign instructors and students, record attrition, approve sign-ups, assign roles, see all office hours |
| Instructor | On their assigned cohorts only: add sessions with a next-week preview, lesson plan and homework; read submissions; give feedback; record attrition. Also offers office hours |
| Mentor | Offer 30-minute office hours, see who booked them, and edit the profile students see |
| Student | In their own cohort: see the course and progress, completed lesson plans and next week's preview; submit homework; read feedback; book office hours |
| Awaiting approval | Nothing yet: everyone starts here after their first sign-in |

These rules are enforced by the database itself, not only hidden on screen. One exception: a student's own cohort's sessions are readable to them in full. The portal shows lesson plans only after each session date, and a preview the week before, but that timing is a display rule, not a security rule.

## What students see
- **My course:** their cohort and course, its dates, place and instructors, which week they're in, a progress bar, and how much homework is open.
- **Coming up next week:** the preview for each session in the next 7 days.
- **Completed sessions:** the lesson plan, materials and homework for every session that has happened, with their submission and feedback.
- **Office hours:** the mentors and instructors, what they can help with, and their open 30-minute slots. Students book with an optional topic, see the meeting link, and can cancel. Each student can hold up to 3 upcoming bookings, and two students can never book the same slot.

## If the portal says "permission denied" or nobody's role works
Newer Supabase projects don't let signed-in users reach the tables automatically. Run `supabase/update-2-permissions.sql` once in the **SQL Editor**. It's safe to run again, and the role rules still apply. (A `schema.sql` from after November 2026 already includes this.)

## If your database was set up before cohorts were added
Run `supabase/update-1-cohorts.sql` once: **SQL Editor → New query**, paste the file, then **Run**. It keeps all existing data and numbers your existing cohorts in start-date order. It's safe to run again by accident.

## One-time setup for a new database

### 1. Create the database (Supabase, free)
1. Sign up at <https://supabase.com> and click **New project**. Name it `parvaaz`, choose the **Mumbai** region, and set a database password (keep it safe).
2. Open **SQL Editor → New query**, paste everything from `supabase/schema.sql`, and click **Run**.
3. Open **Project Settings → API Keys** and copy the **Publishable key** (it starts with `sb_publishable_`). Your **Project URL** is `https://` + the code after `/project/` in the browser address bar + `.supabase.co`. Paste both into `config.js`. Never use a **Secret key** (starts with `sb_secret_`).

### 2. Put the site online (Netlify, free)
1. Go to <https://app.netlify.com/drop>, sign up, and drag this whole folder onto the page.
2. Note your site address, for example `https://parvaaz-incubator.netlify.app`.
3. **To update the site later:** open the site in Netlify, go to **Deploys**, and drag the folder onto the upload box at the bottom.

### 3. Connect sign-in to your site
In Supabase, open **Authentication → URL Configuration**:
- **Site URL:** your site address.
- **Redirect URLs:** add your site address followed by `/portal.html`.

### 4. Make yourself admin
1. Open your site's portal page, enter your email, and click the login link that arrives.
2. In Supabase **SQL Editor**, run this, using your email:
   ```sql
   update public.profiles set role = 'admin' where email = 'you@example.org';
   ```
3. Reload the portal. Make other people admins from **People and roles**.

### 5. Set up cohorts and sessions
1. Ask instructors to sign in once. In **People and roles**, give them the **Instructor** role.
2. In **Cohorts**, add each cohort: its number, course trajectory, dates, place and instructors.
3. In **Sessions**, add each cohort's sessions, or copy them from another cohort on the same course.

### 6. Add students and mentors
Ask students and mentors to sign in with their email. In **People and roles**, set each person's role, choose a cohort for each student, and click **Save**. Mentors and instructors then fill in **My profile** and add their availability in **My office hours**.

## Good to know
- **Login emails:** Supabase's built-in email sender is limited to a few emails per hour, enough for testing only. Before inviting a full cohort, set up your own email sender under **Authentication → Emails → SMTP Settings** (for example a free Brevo or Resend account).
- **Files:** lesson materials and homework files are private. The portal opens them with links that expire after an hour. Each file can be up to 20 MB.
- **Office-hour times** are shown in each person's own time zone (India for everyone in Punjab).
- **Meeting links:** each mentor and instructor saves one standing link under **My profile → Office-hours meeting link**, and it fills in automatically whenever they add availability.
  - *Google Meet:* in Google Calendar, create a recurring event called "Office hours", turn on Google Meet, and copy its link.
  - *Zoom:* copy your Personal Meeting Room link and switch on the waiting room. Free Zoom accounts work, since free meetings last up to 40 minutes and slots are 30.
  - The portal shows the link to a student once they book. It isn't secret at the database level, so use a link you're comfortable sharing with students.
- **Calendars:** after a booking, the student and the host each get **Add to Google Calendar** and **Outlook / Apple (.ics)** buttons, with a 15-minute reminder. The calendar entry isn't removed automatically if a booking is cancelled.
- **Personal data:** the portal stores students' names, emails, homework and attrition reasons. Check this fits J-PAL's and GNDEC's data protection requirements before inviting students.
