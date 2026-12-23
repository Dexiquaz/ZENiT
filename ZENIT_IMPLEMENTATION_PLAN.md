# ZENiT | Next update implementation plan

**Scope approved through Point 14 · Baseline 1.3.0+6 · Phases 1–6 implemented; device & Play release checks pending**

This is the working checklist for the next update. Check boxes indicate verified work, not approval. The [later backlog](#later-backlog) is separate and does not block this release.

## Product decisions

- Preserve the existing palette, typography, rounded surfaces and light/dark themes. Use spacing and subtle dividers to group related content. Avoid nested cards, redundant labels and decorative clutter.
- Keep core functionality offline-first. Calculate insights locally from recorded activity. Never invent historical results or treat missing data as zero.
- Keep the app ad-free. Offer one paid plan, **ZENiT Pro at ₹99/month in India**, using the existing Google Play product `zenit_pro_monthly`. Display the localized price and renewal terms returned by Play. No new plan or country changes in this update.
- Preserve user data through upgrades, failed migrations, imports, subscription changes and app restarts. Keep old backups readable.

## 14. Free and Pro allocation

Use this table for UI, underlying feature checks, widgets and subscription copy. Pro includes everything in Free.

| Area | Free | Pro additions in this update |
| --- | --- | --- |
| Tasks | 15 active tasks, unlimited completed history, due dates, priorities, basic reminders, editing, rescheduling and Focus linking | Unlimited active tasks |
| Habits | 5 active habits, basic reminders, streaks, history and individual calendars | Unlimited active habits |
| Daily Review | All five sections, daily highlights, yesterday comparison, task actions and journal reflections | 7-day and 30-day comparisons, historical trends and personalized pattern insights |
| Focus | Unlimited sessions, custom durations, standard presets, task linking, Silent Focus, full history and daily statistics | Ambient View |
| Journal | Unlimited entries, drafts, mood selection, timeline, search, filters, basic prompts, basic statistics, reflection integration and privacy lock | Mood trends, heatmap, mood and productivity comparisons, advanced prompts and monthly reflection reports |
| Widgets | Previews and setup instructions | Functional Focus and Tasks widgets |
| Preferences and data | System/light/dark themes, haptics, reduced motion, reminders, privacy controls, JSON export, validation and restore | No additional restrictions |

### Subscription behavior

- [x] Centralize access rules. Raise the active task limit from 10 to 15. Keep 5 active habits. Enable basic task and habit reminders for everyone. Enforce limits on new creation without blocking existing records, edits, completion, backup or restoration.
- [x] Use a compact membership card in More. Free users see Explore Pro. Subscribers see status, plan and Manage subscription. Provide Play subscription management, Restore purchases, Refresh status and cancellation guidance. Show dates only when verified.
- [x] Explain shipped benefits, price, billing period and automatic renewal before purchase. Include terms and privacy links. Use contextual upgrade prompts at limits and premium actions. Avoid repeated prompts, launch interruptions or promotions for subscribers.
- [x] Distinguish unknown ownership from confirmed expiry. Recheck ownership on launch, resume, purchase and manual refresh. Handle offline and pending states without falsely reporting a purchase or revocation. Keep debug overrides out of release builds.
- [x] Cancellation retains access through the paid period. Confirmed expiry or revocation locks premium views and widgets. Retain every record, privacy lock and preference, even above free limits. Restore access on valid resubscription. Never erase data to enforce a limit.

## 01–04. Today and Daily Review navigation

- [x] **01** Remove Daily Review from More and remove obsolete explanatory text.
- [x] **02** Keep Daily Review available all day, including before the first recorded activity.
- [x] **03** Make the entire Daily Summary tappable. Include a visible “View daily review” action, directional indicator, touch feedback and one clear screen reader action.
- [x] **04** Remove the standalone Evening Review banner and its spacing. Daily Summary is the sole entry point to Daily Review.

## 05. Daily Review

Keep the themed bottom sheet scrollable and comfortable with the keyboard open. Adjust emphasis by time of day without hiding actions. Suppress empty insight sections. Keep reflection available even on a quiet day.

| Section | Behavior |
| --- | --- |
| Personalized insight | Show one useful observation grounded in recorded activity. Use a simple daily observation for Free and historical patterns for Pro. |
| Your progress | Compare tasks, scheduled habits and focus against yesterday or the selected Pro period. Label the period and distinguish partial days. Use equivalent elapsed periods when timestamps support them. |
| Highlights | Show earned milestones such as habit streaks or completed overdue work. Avoid repeating the summary totals. |
| Unfinished business | Show only overdue and due-today tasks. Allow completion, moving to tomorrow, choosing a date or leaving unchanged. Never automatically reschedule. |
| Quick reflection | Offer an optional mood, note and explicit Save to journal action. Reopen and edit the same daily reflection from either screen. |

- [x] Audit task completion timestamps, due dates, habit schedules, focus sessions and local day boundaries. Count work completed on the selected day separately from tasks due that day. Do not count the entire task list as today's activity.
- [x] If history is insufficient, omit the comparison or explain when it becomes available. Keep comparisons neutral and avoid unsupported claims.

## 06–10. Habits, Tasks and forms

- [x] **06** Remove permanent Edit/Delete controls from habit cards. Long press opens a themed sheet with habit name, Edit, Delete and Cancel. Preserve existing tap and completion behavior.
- [x] **07** Remove Efficiency and its calculation. Retain Completed today and rebalance the header.
- [x] **08** Reuse the action sheet for tasks. Keep due dates, priorities and completion controls readable. Respect haptic preferences, confirm deletion and expose accessible alternatives to long press for both lists.
- [x] **09** Keep Cancel and Create/Save above the keyboard in both habit forms.
- [x] **10** Apply the same layout to both task forms. Keep date, time and priority controls reachable. Use a scrollable form body, safe-area-aware footer, visible focused field and tap-outside dismissal. Respect reduced motion.

## 11. Focus

- [ ] Center a thin circular progress ring and stable-width timer digits. Keep primary controls reachable without scrolling on typical phones. Allow scrolling when space or text scaling requires it.
- [ ] Idle shows a compact task selector, focus/break durations, one Start focus button, Silent Focus and a minimal daily summary. Starting uses the linked task when selected.
- [ ] Running, paused and break states show only relevant controls. Preserve pause, resume, skip, confirmed ending and task completion. Give Ambient View a clear Pro indicator.
- [ ] Open shared Focus settings from the header and More. Offer standard presets and custom focus/break durations. Keep Silent Focus synchronized with notification settings.
- [ ] Move history to a dedicated view grouped by date with linked task, duration, status and daily/weekly totals. Preserve timers through backgrounding, screen lock and restart. Keep notifications and widgets synchronized.

## 12. Journal

| Section | Deliverable |
| --- | --- |
| 12.1 Home | Compact week strip, expandable month, entry markers, jump to today, date-grouped timeline, quick entry and multiple entries per day. |
| 12.2 Writing | Full-screen keyboard-aware editor, optional title and mood, custom emoji, word count, local draft recovery, explicit save and discard confirmation. |
| 12.3 Reading | Tap to read the full entry, edit from reading mode, long press for edit/delete, confirm deletion and preserve timeline position. |
| 12.4 Discovery | Offline title and body search with mood and date-range filters. |
| 12.5 Daily Review | One explicitly saved reflection per local day with optional productivity snapshot. Update by stable identity across both screens. Preserve unrelated entries and original dates. |
| 12.6 Prompts | Optional offline inspiration prompts that never interrupt writing or replace text. Separate basic and advanced collections. |
| 12.7 Insights | Free entry counts, days journaled and streaks. Pro history views, mood trends, heatmap, productivity comparisons and monthly reports. Avoid medical interpretations. |
| 12.8 Privacy | Optional biometric lock with device credential fallback, auto-lock and hidden previews. Protect drafts, search, insights, reflections and export paths. Explain the limits of the lock and unencrypted JSON. |

- [x] Use one shared reflection record. Test repeated saves, concurrent edits, deletion, import and midnight rollover. Never infer a reflection from an old entry's title or date alone.
- [x] Test canceled authentication, unavailable biometrics, backgrounding and re-entry. Ensure locked journal content cannot appear through Daily Review or other previews.

## 13. More and Settings

Merge Settings into **More**. Replace the redundant settings hub with grouped rows and direct access to each category. Preserve existing deep links where needed.

| Section | Deliverable |
| --- | --- |
| 13.1 More | Membership card, Preferences, Data & privacy, About and a quiet version footer. |
| 13.2 Interaction design | Place muted headings outside groups. Use plain secondary text for explanations, chevrons for navigation, value + chevron for pickers, switches for toggles, external arrows for links and distinct buttons for actions. Explain disabled states and confirm destructive actions. |
| 13.3 Appearance | System, light and dark options with preview, reduced motion and haptic preferences. |
| 13.4 Notifications | Permission status and explicit device settings action when blocked. Journal reminder toggle, reminder time, time format and shared Silent Focus preference. |
| 13.5 Backup | Show last successful export. Validate and preview file date and record counts when available. Warn about replacement, offer a backup first, confirm import and preserve current data on failure. Separate Delete all data. |
| 13.6 Widgets | Show previews, Pro availability, supported launcher pinning, fallback setup instructions and refresh feedback. |
| 13.7 Membership | Apply Point 14 membership states, accessible restore and subscription management. |
| 13.8 Privacy | Share Journal lock, auto-lock and preview settings. Explain local storage, backup privacy and authentication limits. |
| 13.9 About | Dynamic version/build, release notes, feedback, store rating, privacy policy, terms and licenses. Verify destinations. Never include personal records in feedback. |
| 13.10 Cleanup | Remove the obsolete currency symbol preference, unused finance logic and stale copy. Accept legacy backup fields. Keep developer controls debug-only. |

## Implementation order

1. **Foundations.** See the [Phase 1 checklist](#phase-1-checklist).
2. **Everyday screens.** Implement Points 01–04 and 06–10. Update dashboard and accessibility tests alongside the changes.
3. **Data and privacy.** Add safe migrations for any missing history, draft and reflection fields. Test upgrade and backup compatibility before connecting Journal and Daily Review.
4. **Journal and Daily Review.** Implement Points 12 and 05 together around shared reflections, authentication and local insights.
5. **Focus and More.** Implement Points 11 and 13 using shared settings, membership rules and widget state.
6. **Monetization and verification.** Complete Point 14 purchase flows, audit every gate against the matrix, then run the release checklist.

## Phase 1 checklist

- [x] Baseline on Test/Dev at 424ffae. All 22 Flutter tests passed before edits.
- [x] Audit persistence. SQLCipher schema 9 stores tasks, projects, habits, focus sessions and journal entries. Keep the existing key and fail-safe open path. Settings use secure storage separately.
- [x] Audit history. Tasks have a completion flag but no completion time. Habit history records dates and recurrence without a schedule change log. Focus has session timestamps. Journal has no draft or reflection identity. Add missing fields in Phase 3 without guessing old dates.
- [x] Audit backups. JSON 1.2 includes focus history. The importer accepts 1.0 and 1.1 with legacy journal dates. Database replacement is transactional but applying settings is separate. Preserve legacy currency compatibility and test partial failures before redesigning import.
- [x] Audit navigation. Preserve shell branches `/`, `/tasks`, `/focus`, `/habits`, `/calendar` and existing `/more`, `/settings`, `/pro`, `/upgrade` entry points. Retain onboarding redirects and widget links.
- [x] Audit access. Current gates cap creation at 5 habits and 10 active tasks and restrict reminders, Ambient View and widgets. Apply Point 14 changes in the later entitlement work.
- [x] Reopen the synthetic Build 6 schema 9 fixture and verify all five tables and foreign keys alongside existing v5 migration and JSON 1.0–1.2 tests. The fixture uses desktop SQLite. Encrypted phone upgrade testing remains pending.
- [x] Apply shared headings and preference rows in Settings. Verify action sheet edit, delete and cancel results. Wire long press and deletion confirmation in Phase 2.
- [x] Use the shared editor in Add/Edit Habit and Task forms. Widget tests cover light/dark themes, enlarged text, a narrow viewport, simulated keyboard and short landscape fallback. Verify actual device keyboards separately.
- [x] Full Flutter suite passed with 26 tests. The existing mock notification initialization warning still appears. Device notifications remain a release check.

## Phase 2 verification

- [x] Today and More tests verify review access from the summary, its button semantics and the removal of duplicate shortcuts.
- [x] Test actual task and habit cards with sample data. Verify checkbox actions, task tap-to-edit, long press, accessible Edit/Delete actions, deletion cancellation and confirmed deletion.
- [x] Test all four editors at 340 × 720 logical pixels with 130% text and a simulated 340-pixel keyboard. Fix reminder overflow and allow deadline controls to stack.
- [x] All 29 Flutter tests passed. Static analysis found no issues. The notification initialization warning from Phase 1 remains in the test environment.
- [ ] Verify keyboards and TalkBack on a physical phone. Current cards use standard Material feedback. Connect the app-specific haptic preference when implementing 13.3.
- [x] Verify saved reflections open as Journal entries when implementing 12.5 in Phase 4.

## Release checklist

- [x] Run static analysis and the full automated suite. Add regression tests for all-day review access, date filtering, free limits, shared reflections, draft recovery, privacy and entitlement changes.
- [ ] Upgrade a populated Build 6 installation without uninstalling. Test older database migrations, failed opens, malformed backups and legacy JSON. Verify journals, streaks, tasks, settings and focus history survive. Test destructive restore scenarios on disposable data.
- [ ] Check light/dark themes, large text, narrow screens, keyboard heights, screen reader actions and reduced motion on emulator and phone. Verify all four forms on the phone that exposed the keyboard issue.
- [ ] Test offline use, midnight rollover, background timers, notification denial and app restarts. Resize both widgets to minimum and maximum sizes with long titles, empty lists and active sessions.
- [ ] On a Play-enabled phone using a license tester, verify canceled and approved purchases, restore on a clean profile, renewal, cancellation, expiry, refund with revocation and resubscription. Confirm widgets and above-limit records behave correctly.
- [ ] Build a signed AAB with an unused version code. Verify signature, package, version, billing metadata and absence of debug unlocks. Exclude generated build files from commits.
- [ ] Review Play pre-launch results, pricing, policies, privacy disclosures and listing screenshots against shipped functionality before production rollout.

## Later backlog

Keep these items outside the next update and out of its subscription claims.

| Area | Subsequent work |
| --- | --- |
| Insights | Dedicated cross-app Insights dashboard, longer-range comparisons, weekly reports, personal records and detailed habit/task analytics. In-screen Daily Review and Journal insights stay in the next update. |
| Planning | Multiple reminders, recurring tasks, advanced scheduling and bulk task management. |
| Focus | User-saved custom presets, automatic cycles, configurable long breaks and advanced focus analytics including productive hours. |
| Personalization | Premium themes, additional accent colors and AMOLED black. |
| Data | Scheduled local backups and PDF/CSV exports. |
| Widgets | Habit and Daily Summary widgets and widget customization. |
| Billing | Consider an annual option after monthly billing is verified. No annual price approved. Lifetime purchases are outside scope. |
