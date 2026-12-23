# AGENTS.md — ZENiT

## 1. Tech Stack & Architecture

- **App:** ZENiT (`zenit`, `version: 1.3.0+6`) — privacy-first, offline-first personal life dashboard.
- **SDK Constraints (`pubspec.yaml`):** Dart `^3.10.0`, Flutter `>=3.38.0` (`uses-material-design: true`).
  - **Local SDK note:** `flutter` on Windows `PATH` resolves to `D:\flutter\bin` (Flutter 3.35.6 / Dart 3.9.2), which fails this repo's Dart 3.10 requirement. Run analysis/tests with `D:\flutter-3.38.9-zenit\bin\flutter.bat` (Flutter 3.38.9 / Dart 3.10.8). If `flutter test` hits loopback WebSocket HTTP 403 due to `http_proxy`/`https_proxy`, set `NO_PROXY=127.0.0.1,localhost` and `no_proxy=127.0.0.1,localhost` for the test command.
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
  - Monetization & Platform: `in_app_purchase: ^3.3.0`, `in_app_purchase_android: ^0.5.0`, `home_widget: ^0.8.0`, `package_info_plus: ^9.0.0`, `wakelock_plus: ^1.4.0`, `back_button_interceptor: ^8.0.4`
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
  │   ├── calendar_journal/ (models, providers, views)
  │   ├── dashboard/        (views, widgets/daily_review_dialog.dart)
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
- **Tests (`test/`):** `build6_upgrade_test.dart`, `dashboard_view_test.dart`, `database_recovery_test.dart`, `data_restore_test.dart`, `everyday_screens_test.dart`, `journal_migration_test.dart`, `offline_theme_test.dart`, `phase_one_widgets_test.dart`, `phase_three_data_test.dart`, `pro_access_test.dart`, `pro_catalog_test.dart`, `widget_bridge_service_test.dart`, `widget_test.dart`, and fixture `test/fixtures/build6_v9.sql`.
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

- **Branch / Baseline:** `Test/Dev` (synced with `origin/Test/Dev`) at commit `424ffae` (`Bump ZENiT to 1.3.0+6`), following `18be100` (merge `Test/Dev`) and `1754b49` (`Polish planner screens and adapt Android widgets to longer task titles`).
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
- **Working Tree State:**
  - Phase 1–3 changes (including `AGENTS.md` and `ZENIT_IMPLEMENTATION_PLAN.md`) are committed on `Test/Dev` and pushed to `origin/Test/Dev`.
  - Root also contains gitignored local Java crash logs (`hs_err_pid*.log`, `replay_pid*.log`); do not commit those.
- **Known Issues / Pending Checks:**
  - Existing mock `NotificationService` `LateInitializationError` warning appears in test logs (non-fatal; handled by `try/catch` in `NotificationService.initialize`).
  - `flutter` on global PATH is 3.35.6 (Dart 3.9.2); always use `D:\flutter-3.38.9-zenit\bin\flutter.bat` here.
  - Physical device checks pending: keyboard heights, TalkBack, encrypted Build 6 on-device upgrade, notifications, Play billing.
  - Context7 MCP is not yet installed/configured; install via Marketplace card before package doc lookups.
- **Immediate Next Steps (Implementation Order):**
  1. **Phase 4 — Journal and Daily Review (Points 12 & 05) (START HERE):**
     - Check `local_auth` docs/version via Context7 before adding biometric + device credential lock support for Journal privacy lock (12.8).
     - Build Journal home (compact week strip, expandable month, entry markers, jump to today, date-grouped timeline, multiple entries/day), full-screen keyboard-aware editor with optional title/mood/custom emoji, word count, `journal_drafts` recovery, discard confirmation, read mode, long-press `ItemActionSurface`, offline search + mood/date filters, basic vs advanced prompts, Free vs Pro local insights (never medical claims), and shared daily reflections.
     - Upgrade `DailyReviewDialog` (Point 05) with all 5 sections (Personalized insight, Your progress comparing tasks completed via `completed_at`, scheduled habits via `habit_schedule_history`, and focus via elapsed periods, Highlights, Unfinished business overdue/due-today task actions, Quick reflection saving via `JournalNotifier.saveDailyReflection`). Suppress empty/insufficient-history sections without inventing values.
     - Ensure locked journal content cannot leak via Daily Review, drafts, search, insights, or export paths.
     - Add widget/unit tests covering repeated reflection saves, edits from both screens, deletion, midnight rollover, draft recovery, canceled/unavailable auth, backgrounding, and date-boundary progress counts.
  2. **Phase 5 — Focus and More (Points 11 & 13):** Focus redesign, dedicated Focus history view, shared Focus settings, merge Settings into More, Appearance (wire `UserSettings.themeMode` in `main.dart`, reduced motion, haptics), Notifications, Backup preview/validation + last exported timestamp, Widgets, Privacy, About, remove obsolete currency UI.
  3. **Phase 6 — Monetization and verification (Point 14):** Centralize entitlements (15 active tasks, 5 active habits, free basic reminders), Play `zenit_pro_monthly` membership card & verified ownership states, audit every gate, run full automated suite + release checklist.

