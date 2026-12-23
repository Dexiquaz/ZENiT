import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../../shared/utils/legal_copy.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../../../shared/widgets/preference_row.dart';
import '../../calendar_journal/widgets/journal_lock_gate.dart';
import '../../zen_mode/widgets/focus_settings_sheet.dart';
import '../widgets/more_sheets.dart';

class MoreView extends ConsumerStatefulWidget {
  const MoreView({super.key});

  @override
  ConsumerState<MoreView> createState() => _MoreViewState();
}

class _MoreViewState extends ConsumerState<MoreView> {
  String _appVersion = '';
  DateTime? _lastExportedAt;

  @override
  void initState() {
    super.initState();
    _loadMetadata();
  }

  Future<void> _loadMetadata() async {
    final info = await PackageInfo.fromPlatform();
    final lastExport = await ref
        .read(settingsProvider.notifier)
        .getLastExportedAt();
    if (!mounted) return;
    setState(() {
      _appVersion = 'v${info.version}+${info.buildNumber}';
      _lastExportedAt = lastExport;
    });
  }

  String _themeLabel(AppThemeMode mode) => switch (mode) {
    AppThemeMode.system => 'System',
    AppThemeMode.light => 'Light',
    AppThemeMode.dark => 'Dark',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final proSnapshot = ref.watch(proEntitlementStatusProvider);
    final canUseWidgets = ref
        .read(proAccessProvider.notifier)
        .widgetsDecision()
        .allowed;
    final settings = ref.watch(settingsProvider).value ?? UserSettings();

    final backupSubtitle = _lastExportedAt == null
        ? 'Not exported yet'
        : 'Last backup ${DateFormat('MMM d, y').format(_lastExportedAt!)}';

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          _MembershipCard(
            snapshot: proSnapshot,
            onTap: () => context.push(
              proSnapshot.isSubscriber ||
                      proSnapshot.status == ProOwnershipStatus.pending
                  ? '/pro'
                  : '/upgrade',
            ),
          ),

          const SizedBox(height: 24),
          const SectionHeading('Preferences'),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                PreferenceRow(
                  title: 'Appearance',
                  subtitle: _themeLabel(settings.themeMode),
                  icon: Icons.palette_outlined,
                  onTap: () => showAppearanceSheet(context),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: 'Notifications',
                  subtitle: settings.journalPromptEnabled
                      ? 'Daily prompt & Silent Focus'
                      : 'Silent Focus & permissions',
                  icon: Icons.notifications_outlined,
                  onTap: () => showNotificationsSheet(context),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: 'Focus timer',
                  subtitle:
                      '${settings.focusDurationMinutes}m focus · ${settings.breakDurationMinutes}m break',
                  icon: Icons.timer_outlined,
                  onTap: () => showFocusSettingsSheet(context),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: 'Widgets',
                  subtitle: canUseWidgets
                      ? 'Previews, setup & refresh'
                      : 'Previews & setup · Pro',
                  icon: Icons.widgets_outlined,
                  onTap: () => showWidgetsSheet(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const SectionHeading('Data & privacy'),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                PreferenceRow(
                  title: 'Privacy & journal lock',
                  subtitle: settings.journalLockEnabled
                      ? 'Lock enabled'
                      : 'Local-only encrypted storage',
                  icon: Icons.shield_outlined,
                  onTap: () => showJournalPrivacySheet(context, ref),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: 'Backup & restore',
                  subtitle: backupSubtitle,
                  icon: Icons.backup_outlined,
                  onTap: () async {
                    await showBackupSheet(context);
                    await _loadMetadata();
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const SectionHeading('About'),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                PreferenceRow(
                  title: 'Release notes',
                  subtitle: 'What’s new in ZENiT',
                  icon: Icons.new_releases_outlined,
                  onTap: () => showInfoDialog(
                    context,
                    title: 'Release notes',
                    body:
                        '• Refreshed Today, Tasks, Habits, and editors\n'
                        '• Private Journal with drafts, search, insights, and lock\n'
                        '• Daily Review with shared reflections and honest progress history\n'
                        '• Redesigned Focus timer, dedicated history, and unified More hub',
                  ),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: 'Feedback',
                  subtitle: 'No personal records are ever included',
                  icon: Icons.mail_outline,
                  onTap: () => showInfoDialog(
                    context,
                    title: 'Send feedback',
                    body:
                        'Questions or ideas are welcome through the Google Play listing feedback channel. ZENiT never attaches your tasks, habits, focus sessions, or journal entries.',
                  ),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: zenitPrivacyAndTermsTitle,
                  subtitle: 'Offline-first data practices',
                  icon: Icons.description_outlined,
                  onTap: () => showInfoDialog(
                    context,
                    title: zenitPrivacyAndTermsTitle,
                    body: zenitPrivacyAndTermsBody,
                  ),
                ),
                const Divider(height: 1),
                PreferenceRow(
                  title: 'Open source licenses',
                  subtitle: 'Fonts and packages',
                  icon: Icons.gavel_outlined,
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'ZENiT',
                    applicationVersion: _appVersion,
                  ),
                ),
              ],
            ),
          ),

          if (kDebugMode) ...[
            const SizedBox(height: 24),
            const SectionHeading('Developer options'),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    title: const Text('Developer mode'),
                    subtitle: const Text(
                      'Enable in-app testing tools and Pro simulator',
                    ),
                    value: ref.watch(devModeProvider).value ?? false,
                    onChanged: (value) =>
                        ref.read(devModeProvider.notifier).setDevMode(value),
                  ),
                  if (ref.watch(devModeProvider).value ?? false) ...[
                    const Divider(height: 1),
                    SwitchListTile.adaptive(
                      title: const Text('ZENiT Pro (Simulated)'),
                      subtitle: Text(
                        proSnapshot.hasProAccess
                            ? 'Pro features active'
                            : 'Free limits active',
                      ),
                      value: proSnapshot.hasProAccess,
                      onChanged: (value) async {
                        await ref
                            .read(proAccessProvider.notifier)
                            .setProForTesting(value);
                        if (context.mounted) {
                          showSuccessSnackBar(
                            context,
                            value
                                ? 'ZENiT Pro is active for testing.'
                                : 'Switched to Free Tier.',
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: 'Reset onboarding flow',
                      subtitle: 'Re-trigger the first-run welcome flow',
                      icon: Icons.restart_alt_outlined,
                      onTap: () async {
                        await ref
                            .read(settingsProvider.notifier)
                            .setHasCompletedOnboarding(false);
                        if (context.mounted) context.go('/onboarding');
                      },
                    ),
                    const Divider(height: 1),
                    PreferenceRow(
                      title: 'Send test notification',
                      subtitle: 'Verify notification channel sound & alert',
                      icon: Icons.notification_important_outlined,
                      onTap: () async {
                        await NotificationService.instance
                            .showTestNotification();
                        if (context.mounted) {
                          showSuccessSnackBar(
                            context,
                            'Test notification sent!',
                          );
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 32),
          Center(
            child: Text(
              _appVersion.isEmpty
                  ? 'ZENiT · Private by default'
                  : 'ZENiT $_appVersion · Private by default',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard({required this.snapshot, required this.onTap});

  final ProEntitlementSnapshot snapshot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, subtitle, icon) = switch (snapshot.status) {
      ProOwnershipStatus.active => (
        'ZENiT Pro',
        'Monthly plan · Manage subscription',
        Icons.verified_outlined,
      ),
      ProOwnershipStatus.devSimulated => (
        'ZENiT Pro',
        'Monthly plan · Simulated · Manage subscription',
        Icons.developer_mode_outlined,
      ),
      ProOwnershipStatus.pending => (
        'Payment pending',
        'Confirm status in Google Play',
        Icons.schedule_outlined,
      ),
      ProOwnershipStatus.expired => (
        'Subscription expired',
        'All records saved · Explore Pro',
        Icons.workspace_premium_outlined,
      ),
      ProOwnershipStatus.offline =>
        snapshot.hasProAccess
            ? (
                'ZENiT Pro',
                'Monthly plan · Offline (last verified active)',
                Icons.cloud_off_outlined,
              )
            : (
                'Explore Pro',
                'Offline · Tap to check membership',
                Icons.cloud_off_outlined,
              ),
      ProOwnershipStatus.unknown => (
        'Explore Pro',
        'Membership not verified · Tap to check',
        Icons.workspace_premium_outlined,
      ),
      ProOwnershipStatus.free => (
        'Explore Pro',
        'Unlimited tasks, habits & Pro insights',
        Icons.workspace_premium_outlined,
      ),
    };

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: theme.colorScheme.primary),
        ),
        title: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
