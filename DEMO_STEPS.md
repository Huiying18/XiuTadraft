# Demo steps

These notes describe the earlier report prototype. The production entry point now uses Supabase sign-in. Use [the README acceptance check](README.md#account-acceptance-check) for the account and profile module.

1. Launch XiuTa on an Android emulator.
2. Open the student demo and choose Add Report. Select Block A and A101, add a description, then save the draft.
3. Close and reopen the app. Open the student demo and check the Draft tab. Edit the saved description, save again, then confirm deletion.
4. Exit to the demo entry screen and open the admin demo. Open a sample report and browse the facilities and users tabs.

The Android restart check needs a running device or emulator. The widget test exercises the same draft interactions through a mocked storage channel.
