# Parvaaz AI Incubator website and student portal

This folder is the whole website:

| File | What it is |
|---|---|
| `index.html` | The public program site (what anyone sees) |
| `portal.html` | The student portal: sign-in, courses, sessions, homework, feedback, office hours |
| `config.js` | Your two Supabase keys go here |
| `supabase/schema.sql` | Sets up the database, roles and security rules |

Until `config.js` has your keys, the portal opens in **preview mode** with example data and buttons to see each role. Nothing is saved in preview mode.

## Roles

| Role | Can do |
|---|---|
| Admin | Everything instructors can, plus create courses, approve sign-ups, assign roles and courses, and see all office hours |
| Instructor | Add sessions with a next-week preview, lesson plan and homework; read all submissions; give feedback; offer office hours |
| Mentor | Offer 30-minute office hours, see who booked them, and edit the profile students see |
| Student | See their course and progress, completed lesson plans and next week's preview; submit homework; read feedback; book office hours |
| Awaiting approval | Nothing yet: everyone starts here after their first sign-in |

These rules are enforced by the database itself, not only hidden on screen. One exception: a student's own course sessions are readable to them in full, and the portal shows lesson plans only after each session date and a preview the week before. That timing is a display rule, not a security rule.

## What students see
- **My course:** the course they're enrolled in (16-week course or 2-week crash course), its dates, place and instructors, which week they're in, a progress bar, and how much homework is open.
- **Coming up next week:** the preview for each session in the next 7 days.
- **Completed sessions:** the lesson plan, materials and homework for every session that has happened, with their submission and feedback.
- **Office hours:** the mentors and instructors, what they can help with, and their open 30-minute slots. Students book with an optional topic, see the meeting link, and can cancel. Each student can hold up to 3 upcoming bookings, and two students can never book the same slot.

## One-time setup (about 20 minutes)

### 1. Create the database (Supabase, free)
1. Sign up at <https://supabase.com> and click **New project**. Name it `parvaaz`, choose the **Mumbai** region, and set a database password (keep it safe).
2. When the project is ready, open **SQL Editor → New query**, paste everything from `supabase/schema.sql`, and click **Run**.
3. Open **Project Settings → API Keys** and copy the **Publishable key** (it starts with `sb_publishable_`). Then open **Project Settings → Data API** and copy the **Project URL**. Paste both into `config.js`. Never use a **Secret key** (starts with `sb_secret_`).

### 2. Put the site online (Vercel, free)
1. Create a GitHub repository (for example `parvaaz-incubator`) and upload every file in this folder, keeping the `supabase` folder.
2. At <https://vercel.com>, sign in with GitHub, click **Add New → Project**, pick the repository, leave Framework Preset as **Other**, and click **Deploy**.
3. Note your site address, for example `https://parvaaz-incubator.vercel.app`.

### 3. Connect sign-in to your site
In Supabase, open **Authentication → URL Configuration**:
- **Site URL**: your site address from step 2.
- **Redirect URLs**: add `https://YOUR-SITE.vercel.app/portal.html`.

### 4. Make yourself admin
1. Open `https://YOUR-SITE.vercel.app/portal.html`, enter your email, and click the login link that arrives.
2. Back in Supabase **SQL Editor**, run (with your email):
   ```sql
   update public.profiles set role = 'admin' where email = 'parvaazincubator@gmail.com';
   ```
3. Reload the portal. You now see **Overview**, **Courses**, **Homework and feedback**, **Sessions**, **My office hours**, **People and roles** and **My profile**.

### 5. Set up courses and sessions
1. In **Courses**, add each course: the 16-week course and the 2-week crash course, with cohort, dates and place.
2. In **Sessions**, add each session with its course, session date, a short next-week preview, the lesson plan, and any homework.

### 6. Add people
Ask instructors, mentors and students to open the portal and sign in with their email. They appear in **People and roles** as *Awaiting approval*. Set each person's role (and a course for students), then click **Save**. Mentors and instructors then fill in **My profile** and add their availability in **My office hours**.

## Good to know
- **Login emails:** Supabase's built-in email sender is limited to a few emails per hour, enough for testing only. Before inviting a full cohort, set up your own email sender under **Authentication → Emails → SMTP Settings** (for example a free Brevo or Resend account).
- **Files:** lesson materials and homework files are private. The portal opens them with links that expire after an hour. Each file can be up to 20 MB.
- **Office-hour times** are shown in each person's own time zone (India for everyone in Punjab).
- **Meeting links:** each mentor and instructor saves one standing link under **My profile → Office-hours meeting link**, and it fills in automatically whenever they add availability.
  - *Google Meet:* in Google Calendar, create a recurring event called "Office hours", turn on Google Meet, and copy its link.
  - *Zoom:* copy your Personal Meeting Room link and switch on the waiting room, so a student who joins early waits until the previous session ends. Free Zoom accounts work, since free meetings last up to 40 minutes and slots are 30.
  - The portal shows the link to a student once they book. It isn't secret at the database level, so use a link you're comfortable sharing with students.
- **Calendars:** after a booking, the student (under **Office hours → My bookings**) and the host (under **My office hours**) each get **Add to Google Calendar** and **Outlook / Apple (.ics)** buttons. These add the time, topic and meeting link to their calendar with a 15-minute reminder. The calendar entry isn't removed automatically if a booking is cancelled, so cancel it in your calendar too.
- **Updating the site:** replace a file in the GitHub repository and Vercel republishes automatically.
- **Personal data:** the portal stores students' names, emails and homework. Check this fits J-PAL's and GNDEC's data protection requirements before inviting students.
