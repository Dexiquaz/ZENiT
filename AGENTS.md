# AGENTS.md — ZENiT

## 1. Tech Stack & Architecture

- **App:** ZENiT (`zenit`, `version: 1.3.0+6`) — privacy-first, offline-first personal life dashboard.
- **SDK Constraints (`pubspec.yaml`):** Dart `^3.10.0`, Flutter `>=3.38.0` (`uses-material-design: true`).
  - **Local SDK note:** `flutter` on Windows `PATH` resolves to `D:\flutter\bin` (Flutter 3.35.6 / Dart 3.9.2), which fails this repo's Dart 3.10 requirement. Run analysis/tests with `D:\flutter-3.38.9-zenit\bin\flutter.bat` (Flutter 3.38.9 / Dart 3.10.8). If `flutter test` hits loopback WebSocket HTTP 403 due to `http_proxy`/`https_proxy`, set `NO_PROXY=127.0.0.1,localhost` and `no_proxy=127.0.0.1,localhost` for the test command. If `pub add` hits `CERTIFICATE_VERIFY_FAILED` under the managed proxy, invoke `D:\flutter-3.38.9-zenit\bin\cache\dart-sdk\bin\dartaotruntime.exe "--root-certs-file=$($env:SSL_CERT_FILE)" D:\flutter-3.38.9-zenit\bin\cache\dart-sdk\bin\snapshots\dartdev_aot.dart.snapshot pub add <pkg>` with `FLUTTER_ROOT=D:\flutter-3.38.9-zenit` followed by `flutter.bat pub get --offline`.
- **Fonts & Assets:** Bundled `Inter` and `Outfit` fonts (400/500/600/700) with OFL licenses registered in `LicenseRegistry`. Launcher icons via `flutter_launcher_icons: ^0.14.2` (`assets/icon/`).
- **State Management:** `flutter_riverpod: ^3.2.1` using `AsyncNotifierProvider`, `NotifierProvider`, `Provider`, and `FutureProvider` (including `.family`). App root wrapped in `ProviderScope`.
- **Routing:** `go_router: ^17.1.0` via `routerProvider` with onboarding redirect logic and `StatefulShellRoute.indexedStack`:
  - Shell branches: `/` (Today / Dashboard), `/tasks` (Tasks), `/focus` (Zen Mode), `/habits` (Habits), `/calendar` (Calendar & Journal)
  - Standalone routes: `/onboarding`, `/more`, `/settings`, `/pro`, `/upgrade`
  - Also handles `home_widget` deep-link URIs in `ZenitApp._handleWidgetUri`.
- **Persistence & Security:**
  - Encrypted local SQLite via `sqflite_sqlcipher: ^3.1.0` (`personal_organizer_secure.db`, current `DatabaseHelper.schemaVersion = 10`).
  - Desktop FFI fallback (`sqflite_common_ffi: ^2.3.7+1`, `sqlite3_flutter_libs: ^0.5.41`) on Windows/Linux.
  - Database encryption key and user preferences stored in `flutter_secure_storage: ^9.2.2` (`SecureStorageHelper`, Android `encryptedSharedPreferences: true`, iOS `KeychainAccessibility.first_unlock`).
  - Fail-safe open path: missing key on an existing DB throws `StateError` without overwriting/deleting the DB file.
  - Tables: `habits`, `habit_schedule_history`, `projects`, `tasks`, `focus_sessions`, `journal_entries` (with unique partial index on non-null `reflection_date`), `journal_drafts` (finance tables dropped in schema v9).
- **Key Packages:**
  - Notifications & Timezones: `flutter_local_notifications: ^19.4.2`, `timezone: ^0.10.1`, `flutter_timezone: ^4.1.1`
  - Monetization & Platform: `in_app_purchase: ^3.3.0`, `in_app_purchase_android: ^0.5.0`, `local_auth: ^3.0.2` (Android `MainActivity` extends `FlutterFragmentActivity` with `USE_BIOMETRIC`; iOS `NSFaceIDUsageDescription`), `home_widget: ^0.8.0`, `package_info_plus: ^9.0.0`, `wakelock_plus: ^1.4.0`, `back_button_interceptor: ^8.0.4`
  - Export/Formatting/UI: `file_picker: ^10.2.0`, `path_provider: ^2.1.5`, `path: ^1.9.1`, `intl: ^0.20.2`, `flutter_markdown: ^0.7.7+1`, `encrypt: ^5.0.3`, `cupertino_icons: ^1.0.8`
  - Testing/Linting: `flutter_test`, `flutter_lints: ^5.0.0` (`analysis_options.yaml` includes `package:flutter_lints/flutter.yaml`).
- **Monetization Model:** Single paid plan `zenit_pro_monthly` (product order currently still contains legacy `zenit_pro_yearly` and `zenit_pro_lifetime` references in `pro_access_provider.dart` pending Phase 6 cleanup). Free limits currently in code: `zenitFreeHabitLimit = 5`, `zenitFreeActiveTaskLimit = 10` (planned to rise to `15` in Phase 6).
- **Folder Structure (`lib/`):**
  ```text
  lib/
  ├── main.dart                                  # Entry point, LicenseRegistry, routerProvider, ZenitApp lifecycle/widget sync
  ├── core/
  │   ├── providers/
  │   │   ├── pro_access_provider.dart           # IAP, entitlement gates, debug-only overrides
  │   │   └── settings_provider.dart             # UserSettings & SecureStorage persistence + backup map
  │   ├── services/
  │   │   ├── data_export_service.dart           # JSON 1.0–1.3 backup/restore (exports 1.3) & CSV export
  │   │   ├── notification_service.dart          # Task/habit/journal/focus channels & scheduling
  │   │   └── widget_bridge_service.dart         # Home widget snapshot sync
  │   ├── theme/
  │   │   ├── app_colors.dart
  │   │   └── app_theme.dart                     # premiumLight & premiumDark (note: main.dart currently sets ThemeMode.dark; UserSettings.themeMode ready to wire)
  │   └── utils/
  │       ├── database_helper.dart               # SQLCipher schema v10, migrations, CRUD, resetUserData
  │       ├── provider_helpers.dart              # invalidateAllProviders
  │       └── secure_storage_helper.dart
  ├── features/
  │   ├── calendar_journal/ (models, providers, services: lock/prompts/insights, views, widgets: editor/reader/insights/lock_gate)
  │   ├── dashboard/        (services/daily_review_service.dart, views, widgets/daily_review_dialog.dart)
  │   ├── habit_tracker/    (models, providers, views, widgets)
  │   ├── more/             (views/more_view.dart)
  │   ├── onboarding/       (views/onboarding_view.dart)
  │   ├── pro/              (views/pro_view.dart)
  │   ├── settings/         (views/settings_view.dart)
  │   ├── todo/             (models, providers, views, widgets)
  │   └── zen_mode/         (models, providers, views)
  └── shared/
      ├── utils/            (date_utils.dart, time_picker_helper.dart, ui_helpers.dart)
      └── widgets/          (app_shell.dart, editor_sheet.dart, item_actions.dart,
                             module_bottom_action.dart, module_state_view.dart,
                             preference_row.dart, zenit_app_bar.dart)
  ```
- **Tests (`test/`):** `build6_upgrade_test.dart`, `dashboard_view_test.dart`, `database_recovery_test.dart`, `data_restore_test.dart`, `everyday_screens_test.dart`, `journal_migration_test.dart`, `offline_theme_test.dart`, `phase_four_journal_review_test.dart`, `phase_one_widgets_test.dart`, `phase_three_data_test.dart`, `pro_access_test.dart`, `pro_catalog_test.dart`, `widget_bridge_service_test.dart`, `widget_test.dart`, and fixture `test/fixtures/build6_v9.sql`.
- **Android Widgets:** Native Kotlin widget providers under `android/app/src/main/kotlin/.../zenit/app/widgets/` (`ZenitFocusWidgetProvider.kt`, `ZenitTasksWidgetProvider.kt`).

## 2. Coding & Verification Rules

- **Up-to-date package docs:** Use the **Context7 MCP** server whenever checking APIs, migrations, or behavior for packages (especially `flutter_riverpod` v3, `go_router` v17, `sqflite_sqlcipher`, `flutter_local_notifications` v19, `in_app_purchase`, `home_widget`, `file_picker` v10).
- **Modular widgets & reuse:** Keep widgets small, focused, and modular. Reuse shared components (`EditorSheet`, `ItemActionSurface`, `showItemActions`, `SectionHeading`, `PreferenceRow`, `ModuleErrorState`, `ModuleCardListSkeleton`) rather than duplicating UI or form layouts.
- **Design & product guardrails:**
  - Preserve the existing palette, typography (`Inter`/`Outfit`), rounded surfaces, and light/dark themes. Avoid nested cards, redundant labels, and decorative clutter.
  - Keep core functionality offline-first. Compute insights locally from recorded data; never invent historical values or treat missing history as zero.
  - Respect accessibility (clear `Semantics`, button/header roles, alternatives to long press, text scaling), keyboard safety (`EditorSheet` / scrollable bodies / safe-area footers), and reduced motion preferences when wired.
  - Never expose debug/testing Pro overrides outside `kDebugMode`.
- **Data safety:**
  - Preserve existing user data, DB encryption key, and legacy backup compatibility (JSON `1.0`, `1.1`, `1.2`, `1.3`).
  - Schema migrations must be additive/idempotent, guarded against missing/existing columns, and tested against `test/fixtures/build6_v9.sql` and legacy v5/v9 snapshots. Never delete or overwrite an existing DB on open/migration failure.
  - Never log backup contents or row values on errors.
- **Verification:** Always run `flutter analyze` after every code edit (and run relevant `flutter test` suites—or the full suite for cross-cutting changes—before finishing a task). Keep the repo free of generated build artifacts when committing.

## 3. Auto-Sync Handoff Protocol

**MANDATORY for EVERY AI agent (Codex, Antigravity, or any other coding assistant):**

1. **Read first:** At the start of every session, read this `AGENTS.md` file (and `ZENIT_IMPLEMENTATION_PLAN.md` when working on planned update scope) **before** planning or editing code.
2. **Update after every change:** After completing any feature, bug fix, migration, refactor, or major file change, **automatically update Section 4 ("Current Progress & Next Steps")** of this file before ending your turn. Record:
   - What was completed and verified (with `flutter analyze` / `flutter test` results)
   - Any modified/untracked files or uncommitted work left in the working tree
   - Any known issues, failures, warnings, or device-only checks still pending
   - The exact immediate next task so the next agent can resume immediately without re-discovery.
3. **Truthfulness:** Only mark items complete in `AGENTS.md` or `ZENIT_IMPLEMENTATION_PLAN.md` once actually verified by static analysis, tests, or inspection.

## 4. Current Progress & Next Steps

- **Branch / Baseline:** `Test/Dev` (synced with `origin/Test/Dev`) at commit `2298c4f` (`Complete Phases 1-3 foundations, everyday screens, and schema v10 data layer`).
- **Source of truth plan:** [ZENIT_IMPLEMENTATION_PLAN.md](ZENIT_IMPLEMENTATION_PLAN.md) (approved scope through Point 14).
- **Completed (Phases 1–3 on `Test/Dev`):**
  - **Phase 1 — Foundations:**
    - Audited persistence (SQLCipher schema 9), history gaps (no task completion timestamp, no habit schedule change log, no journal draft/reflection identity), backups (JSON 1.0–1.2), navigation, and entitlement gates.
    - Added `DatabaseHelper.schemaVersion = 9` constant and synthetic fixture `test/fixtures/build6_v9.sql` with `test/build6_upgrade_test.dart`.
    - Added shared widgets: `lib/shared/widgets/editor_sheet.dart`, `lib/shared/widgets/item_actions.dart`, `lib/shared/widgets/preference_row.dart`, and `test/phase_one_widgets_test.dart`.
    - Updated `lib/features/settings/views/settings_view.dart` to use `SectionHeading` and `PreferenceRow`.
  - **Phase 2 — Everyday Screens (Points 01–04, 06–10):**
    - Removed Daily Review shortcut from `lib/features/more/views/more_view.dart`.
    - Made Daily Summary the sole all-day entry point to Daily Review with visible "View daily review" action and button semantics (`lib/features/dashboard/views/dashboard_view.dart`); removed standalone Evening Review banner.
    - Replaced permanent Edit/Delete controls on task & habit cards with long-press `ItemActionSurface` / `showItemActions`, deletion confirmation, and accessible custom semantics actions (`lib/features/habit_tracker/views/habit_tracker_view.dart`, `lib/features/todo/views/todo_view.dart`).
    - Removed Efficiency metric from Habits header (retained Completed today).
    - Migrated all four editors (`add_habit_dialog.dart`, `edit_habit_sheet.dart`, `task_detail_dialog.dart`) to `EditorSheet` with keyboard-safe footers, scrollable body, and stacked deadline/reminder controls for narrow viewports.
    - Updated `test/dashboard_view_test.dart` and added `test/everyday_screens_test.dart`.
    - Per `ZENIT_IMPLEMENTATION_PLAN.md`, previous Codex session reported 29/29 tests passing and 0 analyzer issues (mock notification initialization warning remains in test env).
  - **Phase 3 — Data and privacy (completed in current Antigravity session):**
    - Bumped `DatabaseHelper.schemaVersion` `9` → `10` with additive, idempotent migrations guarded by `_addColumnIfMissing` (checks `columns.isEmpty || columns.any(...)` so partial legacy schemas such as v5 journal-only tests also upgrade safely) without fabricating historical values:
      - `tasks.completed_at TEXT` (recorded/cleared in `TaskNotifier.toggleTask` and `TaskNotifier.updateTask` only on active↔completed transitions; stays `NULL` for legacy completed tasks).
      - `habit_schedule_history` table + index (initial schedule written on `insertHabit`, new row appended on `updateHabit` only when `recurrence`, `reminder_weekday`, or `reminder_day_of_month` changes; cleared on `deleteHabit` and `resetUserData`; empty for pre-v10 habits).
      - `journal_entries` columns `reflection_date TEXT`, `reflection_snapshot TEXT`, `updated_at TEXT` plus unique partial index `idx_journal_entries_reflection_date` (`WHERE reflection_date IS NOT NULL`) so Daily Review and Journal share at most one explicitly marked reflection per local day while preserving ordinary entries with matching titles (never inferred from title/date).
      - `journal_drafts` table (SQLCipher-encrypted at rest, cleared on linked entry deletion and `resetUserData`).
      - Added `DatabaseHelper.getJournalEntryById`, `getDailyReflection`, `saveDailyReflection`, `getHabitScheduleHistory`, draft CRUD, `@visibleForTesting setDatabaseForTest`, and fixed month-end boundary bug in `getJournalEntriesForMonth` (`timestamp >= start AND timestamp < nextMonthStart` instead of `<= '$endStr 23:59:59'`).
      - Added `localDateKey`, `parseLocalDateKey` (strict ASCII digit parsing, no deprecated `RegExp`), `startOfLocalDay`, and `endOfLocalDayExclusive` in `lib/shared/utils/date_utils.dart`.
      - Added `dailyReflectionProvider` and `JournalNotifier.saveDailyReflection` (clears reflection draft and preserves original entry ID/timestamp); `JournalNotifier.updateEntry` stamps `updatedAt`.
      - Extended `UserSettings` / `SettingsNotifier` with `AppThemeMode` (`system`/`light`/`dark`, default `dark` to match shipped 1.3.0+6), `reducedMotion`, `hapticsEnabled`, `journalLockEnabled`, `JournalAutoLock` (`immediate`/`oneMinute`/`fiveMinutes`/`fifteenMinutes`), `journalHidePreviews`, and device-local `getLastExportedAt`/`setLastExportedAt`. `applyBackupMap` uses current settings as fallback so legacy backups omitting privacy/appearance keys never disable an active journal lock; `currency` remains accepted/preserved.
      - Updated `DataExportService` to export JSON `1.3` (including `habitScheduleHistory`, `journalDrafts`, `completed_at`, reflection fields) while still accepting `1.0`–`1.3`, rejecting duplicate/invalid `reflection_date` or malformed dates before DB access, and sanitizing dangling `habit_id` / `entry_id` links. Updated CSV export to include `completed_at`, `reflection_date`, `updated_at` and use `getAllJournalEntries()`.
    - Extended `test/build6_upgrade_test.dart`, `test/journal_migration_test.dart`, `test/data_restore_test.dart`, and added `test/phase_three_data_test.dart`.
    - **Verified with `D:\flutter-3.38.9-zenit\bin\flutter.bat`:** `analyze --no-pub` → `No issues found!`; `test --no-pub` (with `NO_PROXY=127.0.0.1,localhost`) → **39/39 tests passed**.
  - **Phase 4 — Journal and Daily Review (Points 12 & 05) (completed on `Test/Dev`):**
    - Added `local_auth: ^3.0.2` (`pubspec.yaml`, `pubspec.lock`), updated `android/app/src/main/kotlin/com/zenit/app/MainActivity.kt` to `FlutterFragmentActivity`, added `USE_BIOMETRIC` in `android/app/src/main/AndroidManifest.xml`, and added `NSFaceIDUsageDescription` in `ios/Runner/Info.plist`.
    - Built `lib/features/calendar_journal/services/journal_lock_service.dart` (`LocalAuthJournalClient` using `local_auth` 3.x `biometricOnly: false` / `persistAcrossBackgrounding: true` / `LocalAuthException`, `JournalLockNotifier` with immediate & timed auto-lock grace periods, testable auth client & clock providers). Wired `onAppBackgrounded`/`onAppResumed` in `lib/main.dart` (`paused`/`hidden` and `resumed` — never `inactive` so biometric prompts don't self-lock).
    - Built `lib/features/calendar_journal/services/journal_prompts.dart` (separate offline `basic` and `advanced` collections) and `lib/features/calendar_journal/services/journal_insights_service.dart` (word counts without deprecated `RegExp`, streaks, top moods, 84-day heatmap, 8-week trend buckets, neutral mood & productivity summary gated on >=3 overlapping days, monthly reflection reports).
    - Built `lib/features/dashboard/services/daily_review_service.dart` (morning/afternoon/evening emphasis, strict `completedAt` task counts separating legacy untimestamped completions, `habit_schedule_history` without guessing pre-v10 past schedules, equivalent elapsed focus comparisons for partial days, earned highlights, overdue/due-today task filtering, graceful insufficient-history messaging).
    - Updated `journal_provider.dart` (`allJournalEntriesProvider`, `allJournalDraftsProvider`, draft CRUD, `dateOverride` & `draftKeyToClear`), `habit_provider.dart` (`habitScheduleHistoryProvider`), `focus_history_provider.dart` (`allFocusSessionsProvider`), `provider_helpers.dart` (`invalidateAllProviders`).
    - Built `journal_lock_gate.dart` (lock screen + `showJournalPrivacySheet` requiring verification before enabling/disabling lock), `journal_editor_view.dart` (full-screen keyboard-aware editor, optional title/mood/custom emoji, word count, debounced encrypted `journal_drafts` auto-save & recovery banner, `PopScope` discard/save-draft confirmation, non-destructive Basic/Advanced prompts sheet), `journal_entry_reader_view.dart` (reading view, reflection/snapshot chips, edit/confirmed delete), `journal_insights_sheet.dart` (Free stats + Pro heatmap/trends/activity summary/monthly report).
    - Rebuilt `lib/features/calendar_journal/views/calendar_journal_view.dart` (lock gate blocking titles/bodies/dots/search/drafts/insights, compact week strip + expandable month grid, jump to today, offline search + mood/date-range filters, unsaved drafts banner, date-grouped timeline with `PageStorageKey`, `ItemActionSurface`, `journalHidePreviews` masking, `New entry` allowed for any selected day).
    - Upgraded `lib/features/dashboard/widgets/daily_review_dialog.dart` (all 5 sections, period selector `Yesterday`/`7 days`/`30 days`, reschedule actions to tomorrow or picked date, Quick reflection sharing the single `daily_reflection` record and hidden when journal is locked).
    - Guarded JSON backup export in `lib/features/settings/views/settings_view.dart` so locked journal entries cannot export without authenticating first.
    - Added `test/phase_four_journal_review_test.dart` (11 unit & widget tests covering date boundaries, legacy completed tasks, habit schedule history, quiet-day suppression, prompts, insights, canceled/unavailable auth, immediate & timed auto-lock, repeated reflection saves / Journal edits / deletion / midnight rollover, locked Journal & Daily Review masking, hidden previews, narrow keyboard layout, and draft recovery).
    - **Verified with `D:\flutter-3.38.9-zenit\bin\flutter.bat`:** `pub get --offline` → `Got dependencies!`; `analyze --no-pub` → `No issues found!`; `dart format` clean on `test/phase_four_journal_review_test.dart`; `dart-mcp-server` `analyze_files` → `No errors`; `test --no-pub` (with `NO_PROXY=127.0.0.1,localhost`) → **50/50 tests passed**.
- **Working Tree State:**
  - Phase 4 changes (including `macos/` and `windows/` generated plugin registrants for `local_auth`) are committed on `Test/Dev` and pushed to `origin/Test/Dev`.
  - Root also contains gitignored local Java crash logs (`hs_err_pid*.log`, `replay_pid*.log`); do not commit those.
- **Known Issues / Pending Checks:**
  - Existing mock `NotificationService` `LateInitializationError` warning appears in test logs (non-fatal; handled by `try/catch` in `NotificationService.initialize`).
  - `flutter` on global PATH is 3.35.6 (Dart 3.9.2); always use `D:\flutter-3.38.9-zenit\bin\flutter.bat` here.
  - Physical device checks pending: `local_auth` biometric/PIN prompt on Android (`FlutterFragmentActivity`), keyboard heights, TalkBack, encrypted Build 6 on-device upgrade, notifications, Play billing.
  - Context7 MCP is not yet installed/configured; install via Marketplace card before package doc lookups.
- **Immediate Next Steps (Implementation Order):**
  1. **Phase 5 — Focus and More (Points 11 & 13) (START HERE):**
     - Redesign Focus screen (`lib/features/zen_mode/views/zen_mode_view.dart`): thin circular progress ring, tabular digits, compact task selector, focus/break durations, single Start focus button, Silent Focus synced with notification settings, minimal daily summary, state-appropriate running/paused/break controls, Pro badge on Ambient View.
     - Add dedicated Focus history view grouped by date (linked task, duration, status, daily/weekly totals) reusing `allFocusSessionsProvider`.
     - Add shared Focus settings sheet/route opened from Focus header and More.
     - Merge Settings into More (`lib/features/more/views/more_view.dart`, preserve `/settings` deep link redirecting or rendering cleanly): Membership card placeholder (finalized in Phase 6), Appearance (wire `UserSettings.themeMode` in `lib/main.dart`, reduced motion, haptics with preview), Notifications (permission status + device settings link, journal reminder toggle/time, time format, Silent Focus), Backup (last exported timestamp via `getLastExportedAt`/`setLastExportedAt`, file preview & validation before restore, confirm replacement, offer backup first, separate Delete all data), Widgets (previews, Pro status, pinning/setup instructions, refresh), Privacy (reuse `showJournalPrivacySheet` settings & explanations), About (dynamic version/build, release notes, feedback without personal records, rating, privacy/terms, licenses), and remove obsolete currency UI while preserving legacy backup parsing.
  2. **Phase 6 — Monetization and verification (Point 14):** Centralize entitlements (15 active tasks, 5 active habits, free basic reminders), Play `zenit_pro_monthly` membership card & verified ownership states, audit every gate, run full automated suite + release checklist.

