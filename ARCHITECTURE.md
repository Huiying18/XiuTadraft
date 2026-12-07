# XiuTa architecture

- `lib/src/app.dart` owns branding and routes authenticated, active accounts to their role's account features.
- `lib/src/accounts` contains sign-in, profile editing, password flows, and admin account management. `AccountService` is the Flutter boundary for Supabase Auth, database RPCs, and the invitation function.
- `lib/src/demo_shell.dart` contains earlier report UI work kept for the separate report module. The app entry point opens real sign-in.
- `lib/src/draft_editor.dart` handles draft editing, dependent room selection, and discard confirmation.
- `lib/src/drafts.dart` defines the Flutter draft model and storage adapter.
- Android bridges the Dart storage calls to SQLite. Widget tests substitute the channel so they can exercise the UI without an emulator.
- `supabase/migrations` defines the cloud schema and account RPCs. `supabase/functions/invite-account` validates the signed-in administrator before sending an invite and creating a reporting profile. The service-role key is only used in the function.
