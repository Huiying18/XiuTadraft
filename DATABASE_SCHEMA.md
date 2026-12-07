# XiuTa databases

The Android demo keeps drafts in the app-private SQLite database `xiuta.db`. Its version 1 `report_drafts` table stores the demo owner, location fields, category, description, and last edit time. Flutter calls Android through the `xiuta/drafts` method channel. SQLite runs off the UI thread and each query, update and delete is scoped to the demo owner.

The first Supabase migration defines Auth-linked profiles, facilities, reports, report status history, notifications, and private photo storage. Only an active administrator can transition a report, with the status, history and notification changes committed together. Photo access follows the report's row-level policy. See the migration for the exact grants and policies.

The local demo and cloud database are currently independent. Cloud integration will need stable request UUIDs on drafts, authenticated owner IDs, per-account caches, and a queue before it can retry submissions.
