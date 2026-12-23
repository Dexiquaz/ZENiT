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
- **Monetization Model:** Single paid plan `zenit_pro_monthly` (legacy `zenit_pro_yearly` and `zenit_pro_lifetime` references removed in Phase 6). Free limits: `zenitFreeHabitLimit = 5`, `zenitFreeActiveTaskLimit = 15`. Basic task & habit reminders are free for everyone. Ownership state (`ProOwnershipStatus` / `ProEntitlementSnapshot`) is exposed via `proEntitlementStatusProvider` alongside backward-compatible `proAccessProvider`.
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
  │   │   └── app_theme.dart                     # premiumLight & premiumDark (themeMode & reducedMotion wired in main.dart)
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
- **Tests (`test/`):** `build6_upgrade_test.dart`, `dashboard_view_test.dart`, `database_recovery_test.dart`, `data_restore_test.dart`, `everyday_screens_test.dart`, `journal_migration_test.dart`, `offline_theme_test.dart`, `phase_five_focus_more_test.dart`, `phase_four_journal_review_test.dart`, `phase_one_widgets_test.dart`, `phase_six_monetization_test.dart`, `phase_three_data_test.dart`, `pro_access_test.dart`, `pro_catalog_test.dart`, `widget_bridge_service_test.dart`, `widget_test.dart`, and fixture `test/fixtures/build6_v9.sql`.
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

1. **Read first:** At the start of every session, read this `AGENTS.md` file and, when available, the local-only `ZENIT_IMPLEMENTATION_PLAN.md` for planned update scope before planning or editing code. Keep the plan out of Git.
2. **Update after every change:** After completing any feature, bug fix, migration, refactor, or major file change, **automatically update Section 4 ("Current Progress & Next Steps")** of this file before ending your turn. Record:
   - What was completed and verified (with `flutter analyze` / `flutter test` results)
   - Any modified/untracked files or uncommitted work left in the working tree
   - Any known issues, failures, warnings, or device-only checks still pending
   - The exact immediate next task so the next agent can resume immediately without re-discovery.
3. **Truthfulness:** Only mark items complete in `AGENTS.md` or the local-only `ZENIT_IMPLEMENTATION_PLAN.md` once actually verified by static analysis, tests, or inspection.

## 4. Current Progress & Next Steps

- **Branch / Baseline:** `Test/Dev`; Phase 6 implementation baseline is commit `922c22b` (`Complete Phase 6 monetization`).
- **Local source of truth:** `ZENIT_IMPLEMENTATION_PLAN.md` remains the source of truth for approved scope and the release checklist, but is intentionally kept local and excluded from Git.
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
    - Previous session reported 29/29 tests passing and 0 analyzer issues (mock notification initialization warning remains in test env).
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
  - **Phase 5 — Focus and More (Points 11 & 13) (completed on `Test/Dev`):**
    - Added `BackupPreview` and `DataExportService.inspectJsonBackup` (`lib/core/services/data_export_service.dart`) reusing `_parseBackup` so backup preview & restore validate identically.
    - Added non-blocking `ZenitHaptics` helper (`lib/shared/utils/haptics_helper.dart`) gated by `UserSettings.hapticsEnabled` (`unawaited` so platform calls never stall UI state updates).
    - Added `ZenTimerNotifier.reconcileIfRunning()` (`lib/features/zen_mode/providers/zen_mode_provider.dart`) and wired it in `lib/main.dart` on `AppLifecycleState.resumed`.
    - Wired `UserSettings.themeMode` and `UserSettings.reducedMotion` (`MediaQuery.disableAnimations`) in `lib/main.dart`; updated `zen_ambient_view.dart` to zero out drift/control animations when `reducedMotion` is on; pointed `/settings` route cleanly to `MoreView`.
    - Added native Android `zenit/settings` MethodChannel (`openNotificationSettings`) in `android/app/src/main/kotlin/com/zenit/app/MainActivity.kt` for opening system notification settings when permission is denied.
    - Built `lib/features/zen_mode/widgets/focus_settings_sheet.dart` (presets `15/3`, `25/5`, `45/10`, `50/10`, custom focus/break sliders locked while running, shared Silent Focus toggle) and `lib/features/zen_mode/views/focus_history_view.dart` (daily/weekly totals, date-grouped sessions with task snapshot, duration, cycles, status).
    - Redesigned `lib/features/zen_mode/views/zen_mode_view.dart` (thin circular progress ring with tabular digits, History & Settings header actions, compact task selector, duration/Silent Focus chips, single `Start focus` button when idle, minimal daily summary, state-appropriate Pause/Resume/Skip/confirmed End/Complete task controls, and clear Pro badge on Ambient View).
    - Merged Settings into `lib/features/more/views/more_view.dart` using modular sheets in `lib/features/more/widgets/more_sheets.dart` (Appearance with System/Light/Dark previews + reduced motion + haptics, Notifications with permission status + device settings link + journal reminder + time format + shared Silent Focus, Widgets with previews/Pro status/setup/refresh, Privacy reusing `showJournalPrivacySheet`, Backup with last exported timestamp + preview/validation + Back up first + confirmed restore + separated Delete all data, About with dynamic version/release notes/feedback without personal records/privacy & terms/licenses, debug-only Developer options; removed obsolete currency UI while preserving legacy backup parsing). Turned `settings_view.dart` into a thin wrapper forwarding to `MoreView`.
    - Updated `test/everyday_screens_test.dart` for the unified More hub and added `test/phase_five_focus_more_test.dart` (6 unit & widget tests).
    - **Verified with `D:\flutter-3.38.9-zenit\bin\flutter.bat`:** `analyze --no-pub` → `No issues found!`; `dart-mcp-server` `analyze_files` → `No errors`; `test --no-pub` (with `NO_PROXY=127.0.0.1,localhost`) → **56/56 tests passed**.
  - **Phase 6 — Monetization and verification (Point 14) (completed on `Test/Dev`):**
    - Removed legacy `zenit_pro_yearly`, `zenit_pro_lifetime`, `proProductDetailsProvider`, `getProProductDetails()`, and `buyProLifetime()` from `lib/core/providers/pro_access_provider.dart`; restricted `selectZenitProProducts` and store queries strictly to standard infinite-recurring `P1M` `zenit_pro_monthly`. Confirmed zero legacy plan references remain in `lib/`.
    - Raised `zenitFreeActiveTaskLimit` from `10` → `15` (kept `zenitFreeHabitLimit = 5`); confirmed creation limits apply only on new task/habit creation and never block edits, completion, deletion, backup, or restore.
    - Made `reminderDecision()` return `allowed: true` for everyone and removed Pro lock UI/redirects from `add_habit_dialog.dart`, `edit_habit_sheet.dart`, and `task_detail_dialog.dart`.
    - Added centralized gate methods (`widgetsDecision()`, `ambientViewDecision()`, `advancedPromptsDecision()`, `journalInsightsDecision()`, `reviewPeriodComparisonDecision()`) and routed `journal_editor_view.dart`, `journal_insights_sheet.dart`, `daily_review_dialog.dart`, `more_sheets.dart`, and `main.dart` through them.
    - Added `ProOwnershipStatus` (`unknown`, `free`, `active`, `pending`, `expired`, `offline`, `devSimulated`), `ProEntitlementSnapshot`, `ProStoreBackend` (`proStoreBackendProvider` for deterministic testing), `proEntitlementStatusProvider`, and `refreshStatus()` while keeping `proAccessProvider` (`AsyncNotifierProvider<ProAccessNotifier, bool>`) backward-compatible. Persists only non-entitlement `entitlement_had_play_pro_history` to distinguish confirmed expiry from first-time free status without ever granting access. Offline/store errors keep last verified status without falsely reporting purchase or revocation; debug overrides remain strictly `kDebugMode`-only.
    - Added native Android `openSubscriptionManagement` handler to `zenit/settings` MethodChannel in `android/app/src/main/kotlin/com/zenit/app/MainActivity.kt` (launches Google Play subscriptions URI with `ActivityNotFoundException` fallback).
    - Extracted shared legal copy to `lib/shared/utils/legal_copy.dart` and reused it across `MoreView` and `ProView`.
    - Updated `lib/features/more/views/more_view.dart` with compact stateful `_MembershipCard` (`Explore Pro`, `ZENiT Pro` + `Manage subscription`, `Payment pending`, `Subscription expired`, `Offline`, `unknown`).
    - Rebuilt `lib/features/pro/views/pro_view.dart` for single-plan `zenit_pro_monthly`: accurate Point 14 benefits (removed reminders from Pro list), localized Play price, billing/auto-renewal/cancellation disclosures, clickable Privacy policy & Terms dialogs, verified-only date note (no fabricated renewal dates), `Manage subscription`, `Restore purchases`, `Refresh status`, suppressed promotional pitches for subscribers, and updated debug-only simulator copy (`5` active habits, `15` active tasks).
    - Updated `test/pro_catalog_test.dart` (single-plan filtering) and `test/pro_access_test.dart` (15/5 limits, free reminders, centralized gates, full ownership state transitions), and added `test/phase_six_monetization_test.dart` (free reminder toggles, `MoreView` membership states, `ProView` single-plan disclosures on 340×720 / 1.3x text, subscriber view, expired/pending/offline states).
    - **Verified with `D:\flutter-3.38.9-zenit\bin\flutter.bat`:** `dart format` applied; `analyze --no-pub` → `No issues found!`; `dart-mcp-server` `analyze_files` → `No errors`; `test --no-pub` (with `NO_PROXY=127.0.0.1,localhost`) → **63/63 tests passed**.
- **Working Tree State:**
  - Phase 6 implementation was committed as `922c22b` (`Complete Phase 6 monetization`) and pushed to `origin/Test/Dev`.
  - The private planning/QA files listed in the root `.gitignore` are removed from Git tracking; local copies remain ignored. SQLite sidecars and unencrypted `zenit_export_*.json` backups are also ignored. No application source files are modified.
  - A debug APK was built at `build/app/outputs/flutter-apk/app-debug.apk` and installed on the local `Pixel_5` Android 13 emulator.
  - Root also contains gitignored local Java crash logs (`hs_err_pid*.log`, `replay_pid*.log`); do not commit those.
- **Known Issues / Pending Checks:**
  - Existing mock `NotificationService` `LateInitializationError` warning appears in test logs (non-fatal; handled by `try/catch` in `NotificationService.initialize`).
  - `flutter` on global PATH is 3.35.6 (Dart 3.9.2); always use `D:\flutter-3.38.9-zenit\bin\flutter.bat` here.
  - Current-session verification: `flutter analyze --no-pub` -> `No issues found!`; full `flutter test --no-pub` -> **63/63 tests passed**. Emulator smoke-test verified the current APK at the Dashboard, unified More hub, offline membership card, and Appearance sheet; the old installed build was replaced and re-launched before verification.
  - A signed release App Bundle was successfully built at `build/app/outputs/bundle/release/app-release.aab` (54.2 MB) with the release signing configuration. It still has the current `1.3.0+6` version metadata, so it does not satisfy the release checklist's requirement for an unused version code.
  - Physical device & Play release checks still pending: Build 6 on-device upgrade, `local_auth` biometric/PIN prompt, Android `openNotificationSettings` & `openSubscriptionManagement` intents, keyboard heights/TalkBack/reduced motion, offline/midnight/Doze timers/widget resizing, Play license-tester purchase/cancel/expiry/refund/resubscribe flows, signed AAB build & Play pre-launch review.
  - No physical device is currently available; the local mobile-device service failed to start during the resume attempt. Physical-device and Play license-tester checks remain pending.
  - Dependency audit (`flutter pub outdated`): 51 dependencies are locked to older versions, 21 direct/transitive constraints have newer resolvable versions, and `flutter_secure_storage_macos` plus `js` are discontinued transitives. Stage compatibility-sensitive upgrades separately; `sqlite3_flutter_libs` reports its latest compatible line as EOL.
  - Project-refactor review is awaiting user selection; no refactor code has been changed.
  - Context7 MCP is not yet installed/configured; install via Marketplace card before package doc lookups.
- **Immediate Next Steps:**
  1. Consult the local `ZENIT_IMPLEMENTATION_PLAN.md` before planned-scope changes; keep it untracked and excluded from Git.
  2. On a Play-enabled physical Android phone with a configured license-tester account, complete the outstanding release checks, then increment the app build number to an unused Play version code and rebuild/verify the signed AAB.

