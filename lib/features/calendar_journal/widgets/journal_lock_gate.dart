import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../services/journal_lock_service.dart';

class JournalLockGate extends ConsumerWidget {
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback? onUnlocked;

  const JournalLockGate({
    super.key,
    this.title = 'Journal is locked',
    this.subtitle =
        'Authenticate with biometrics or your device PIN/passcode to view entries, drafts, search, reflections, and insights.',
    this.buttonLabel = 'Unlock journal',
    this.onUnlocked,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lockState = ref.watch(journalLockProvider);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 30,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (lockState.lastError != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    lockState.lastError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: lockState.isAuthenticating
                      ? null
                      : () async {
                          final outcome = await ref
                              .read(journalLockProvider.notifier)
                              .authenticate();
                          if (outcome.isAuthenticated) {
                            onUnlocked?.call();
                          }
                        },
                  icon: lockState.isAuthenticating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.fingerprint_rounded),
                  label: Text(
                    lockState.isAuthenticating ? 'Checking...' : buttonLabel,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'This lock protects access inside ZENiT on this device. JSON backups are unencrypted, so keep exported files private.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showJournalPrivacySheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _JournalPrivacySheet(),
  );
}

class _JournalPrivacySheet extends ConsumerWidget {
  const _JournalPrivacySheet();

  String _autoLockLabel(JournalAutoLock mode) => switch (mode) {
    JournalAutoLock.immediate => 'Immediately',
    JournalAutoLock.oneMinute => 'After 1 minute',
    JournalAutoLock.fiveMinutes => 'After 5 minutes',
    JournalAutoLock.fifteenMinutes => 'After 15 minutes',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settingsAsync = ref.watch(settingsProvider);
    final lockState = ref.watch(journalLockProvider);

    return settingsAsync.when(
      data: (settings) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Journal privacy',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lock journal'),
                subtitle: const Text(
                  'Require biometrics or device PIN/passcode to open journal content',
                ),
                value: settings.journalLockEnabled,
                onChanged: (enable) async {
                  final lockNotifier = ref.read(journalLockProvider.notifier);
                  final settingsNotifier = ref.read(settingsProvider.notifier);
                  if (enable) {
                    final outcome = await lockNotifier.authenticate(
                      reason: 'Verify identity to enable Journal lock',
                    );
                    if (!context.mounted) return;
                    if (!outcome.isAuthenticated) {
                      showWarningSnackBar(
                        context,
                        outcome.message ?? 'Could not enable Journal lock.',
                      );
                      return;
                    }
                    await settingsNotifier.setJournalLockEnabled(true);
                    lockNotifier.lockNow();
                    if (context.mounted) {
                      showSuccessSnackBar(context, 'Journal lock enabled.');
                    }
                  } else {
                    if (!lockState.isUnlocked) {
                      final outcome = await lockNotifier.authenticate(
                        reason: 'Verify identity to turn off Journal lock',
                      );
                      if (!context.mounted) return;
                      if (!outcome.isAuthenticated) {
                        showWarningSnackBar(
                          context,
                          outcome.message ?? 'Journal lock remains enabled.',
                        );
                        return;
                      }
                    }
                    await settingsNotifier.setJournalLockEnabled(false);
                    if (context.mounted) {
                      showSuccessSnackBar(context, 'Journal lock turned off.');
                    }
                  }
                },
              ),
              const Divider(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Auto-lock after leaving'),
                subtitle: Text(_autoLockLabel(settings.journalAutoLock)),
                enabled: settings.journalLockEnabled,
                trailing: const Icon(Icons.chevron_right),
                onTap: settings.journalLockEnabled
                    ? () => _pickAutoLock(
                        context,
                        ref,
                        settings.journalAutoLock,
                      )
                    : null,
              ),
              const Divider(height: 20),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hide entry previews'),
                subtitle: const Text(
                  'Hide body snippets in the journal timeline until opened',
                ),
                value: settings.journalHidePreviews,
                onChanged: (value) {
                  ref
                      .read(settingsProvider.notifier)
                      .setJournalHidePreviews(value);
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Journal entries and drafts are encrypted locally in your database. App lock adds an extra screen-level barrier, but exported JSON backups are unencrypted.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      loading: () => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Could not load privacy settings.'),
      ),
    );
  }

  Future<void> _pickAutoLock(
    BuildContext context,
    WidgetRef ref,
    JournalAutoLock current,
  ) async {
    final selected = await showModalBottomSheet<JournalAutoLock>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in JournalAutoLock.values)
              ListTile(
                title: Text(_autoLockLabel(mode)),
                trailing: mode == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(sheet, mode),
              ),
          ],
        ),
      ),
    );
    if (selected != null) {
      await ref.read(settingsProvider.notifier).setJournalAutoLock(selected);
    }
  }
}

