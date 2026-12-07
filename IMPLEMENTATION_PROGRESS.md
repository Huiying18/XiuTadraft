# XiuTa implementation progress

## Lee Hui Ying account and profile modules

- [x] Add the supplied XiuTa hard-hat logo to the application sign-in and profile screens.
- [x] Launch email/password sign-in when a valid HTTPS Supabase project URL and public/anonymous key are configured. Refuse service-role keys and do not accept authentication deep links with access tokens.
- [x] Route authenticated, active accounts through their database role. Unknown and blocked accounts cannot reach the app home.
- [x] Implement non-enumerating email-code password recovery and secure invitation-code account setup.
- [x] Implement profile reading and own-profile editing while keeping institutional ID, email, and role read-only.
- [x] Require the current password again before password change and check both new-password fields.
- [x] Implement admin student/staff lookup with search, role filter, paging, invitation, profile editing, and server-validated block/unblock.
- [x] Implement the protected invitation function. The service-role key stays in Supabase server settings. The function verifies the caller token, verifies an active admin role and configured university email domains, rejects invalid and duplicate identities, and gives the recipient an emailed verification code.
- [x] Add database authorization rules for account field limits, safe own-profile edits, admin-only account edits and search, and active-account access.
- [x] Provide project configuration, deployment, first-admin setup, and acceptance instructions in README.md.

## Verification

Both versioned SQL migrations compiled and ran in isolated PostgreSQL-compatible PGlite. The database checks confirmed that profile reads are limited by RLS, students cannot promote roles or search accounts, admins can find/edit accounts, and disabled student accounts lose write access. Flutter analysis and account widget tests are running against Flutter 3.44.0 and Dart 3.12.0.

The Supabase client and transitive packages resolve offline after adding their pinned archives to the existing Pub cache. Windows then reported that plugin linking needs Developer Mode or an elevated build. No project credentials were available, so production email delivery and hosted function deployment remain unverified.

## App work outside Lee’s assignment

- [x] Pink branded XiuTa shell and Android SQLite draft CRUD from the starter slice.
- [ ] Live report submission, photos, history, and sync.
- [ ] Facility management screens and connected data.
- [ ] Live dashboard, report transition, and notification screens.
