# XiuTa

XiuTa is an Android-first campus maintenance app. The account and profile module uses Supabase Auth, Postgres and protected Edge Functions. Login accepts an institutional ID or university email.

## Set up Supabase

1. Apply pending files in `supabase/migrations` in filename order. Existing installations should apply the new migration `20261208000300_rename_profile_display_name_to_full_name.sql`. Optionally run `supabase/seed.sql` for facility reference data.
2. In **Authentication → Providers**, disable public signups and configure the email password minimum to at least 10 characters. Set up production SMTP for the university recipients. In **Authentication → Email Templates**, update **Invite user** and **Reset password** to include the code as `{{ .Token }}`. Example body for each template:

   ```html
   <p>Your XiuTa verification code is <strong>{{ .Token }}</strong>.</p>
   <p>Enter it in XiuTa. If you did not expect this email, you can ignore it.</p>
   ```

   Users enter the invite code on **I have an invitation code**. Password recovery starts from **Forgot password?**. Both codes are verified directly by Supabase.
3. From the project folder, deploy both functions to your Supabase project. The ID sign-in function must have JWT verification disabled because it is called before a user has a session; it only returns a Supabase session after the supplied ID and password are verified. The invitation function performs its own access-token and active-admin checks. Set the allowed email domains to your institution's actual domains, comma-separated.

   ```sh
   supabase login
   supabase secrets set XIU_TA_EMAIL_DOMAINS=students.example.edu,staff.example.edu --project-ref YOUR_PROJECT_REF
   supabase functions deploy sign-in-with-id --no-verify-jwt --project-ref YOUR_PROJECT_REF
   supabase functions deploy invite-account --no-verify-jwt --project-ref YOUR_PROJECT_REF
   ```

4. From the Supabase dashboard, create the first administrator in **Authentication → Users**, with a verified email and chosen password. In the SQL Editor, assign the matching administrator profile with the correct Auth user UUID:

   ```sql
   insert into public.profiles (id, institutional_id, full_name, email, role)
   select id, 'ADMIN001', 'XiuTa Administrator', email, 'admin'
   from auth.users
   where id = 'REPLACE_WITH_AUTH_UUID'::uuid;
   ```

   Further student/staff accounts are invited through XiuTa. Use their real assigned institutional ID.
5. The production project URL and publishable key can both go in Android Studio's Flutter run configuration.

   ```sh
   flutter pub get
   flutter analyze
   flutter test
   flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=sb_publishable_YOUR_PUBLIC_KEY
   ```

   In Android Studio, edit the selected `main.dart` Flutter run configuration and add both `--dart-define=...` arguments under **Additional run args**. Save them locally in Android Studio. Do not commit them or enter the Supabase service-role key.

## Account acceptance check

1. Sign in as the admin. Open **User management**, invite a student, and search for them by email or assigned ID. Open the account and edit their faculty or programme.
2. Sign out. Open **I have an invitation code**, verify the emailed code, and set a password. Confirm that the student sees **My profile** and has no admin navigation.
3. Edit phone or date of birth, then re-open the profile and confirm the edit persisted. Change the password using the current password and verify that the new password signs in.
4. Sign back in as the admin. Block the student and verify the student is denied in XiuTa. Unblock and confirm their access returns. Use **Forgot password?** to verify the separate recovery flow.

If an invitation was delivered but its profile could not be written, review the corresponding Auth identity and the function logs in Supabase before retrying. An identity without a profile is denied entry.

The account module is wired to the production entry point. The report, dashboard and facility modules have their own implementation scope. See [Implementation progress](IMPLEMENTATION_PROGRESS.md).
