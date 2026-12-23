import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/data_export_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/widget_bridge_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/database_helper.dart';
import '../../../core/utils/provider_helpers.dart';
import '../../../shared/utils/haptics_helper.dart';
import '../../../shared/utils/time_picker_helper.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../../calendar_journal/services/journal_lock_service.dart';
import '../../todo/models/task_model.dart';
import '../../todo/providers/todo_provider.dart';
import '../../zen_mode/providers/zen_mode_provider.dart';

const _settingsChannel = MethodChannel('zenit/settings');

Future<void> showAppearanceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _AppearanceSheet(),
  );
}

class _AppearanceSheet extends ConsumerWidget {
  const _AppearanceSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value ?? UserSettings();
    final notifier = ref.read(settingsProvider.notifier);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Appearance', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ThemePreviewCard(
                    label: 'System',
                    selected: settings.themeMode == AppThemeMode.system,
                    topColor: Colors.grey.shade200,
                    bottomColor: AppColors.background,
                    accent: AppColors.primary,
                    onTap: () async {
                      ZenitHaptics.selection(ref);
                      await notifier.setThemeMode(AppThemeMode.system);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ThemePreviewCard(
                    label: 'Light',
                    selected: settings.themeMode == AppThemeMode.light,
                    topColor: Colors.white,
                    bottomColor: Colors.grey.shade100,
                    accent: AppColors.primaryLight,
                    onTap: () async {
                      ZenitHaptics.selection(ref);
                      await notifier.setThemeMode(AppThemeMode.light);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ThemePreviewCard(
                    label: 'Dark',
                    selected: settings.themeMode == AppThemeMode.dark,
                    topColor: AppColors.surface,
                    bottomColor: AppColors.background,
                    accent: AppColors.primary,
                    onTap: () async {
                      ZenitHaptics.selection(ref);
                      await notifier.setThemeMode(AppThemeMode.dark);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reduced motion'),
              subtitle: const Text(
                'Minimize transitions and ambient drift animations',
              ),
              value: settings.reducedMotion,
              onChanged: (value) async {
                ZenitHaptics.selection(ref);
                await notifier.setReducedMotion(value);
              },
            ),
            const Divider(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Haptics'),
              subtitle: const Text('Subtle tactile feedback on key actions'),
              value: settings.hapticsEnabled,
              onChanged: (value) async {
                await notifier.setHapticsEnabled(value);
                if (value) {
                  await HapticFeedback.lightImpact();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemePreviewCard extends StatelessWidget {
  final String label;
  final bool selected;
  final Color topColor;
  final Color bottomColor;
  final Color accent;
  final VoidCallback onTap;

  const _ThemePreviewCard({
    required this.label,
    required this.selected,
    required this.topColor,
    required this.bottomColor,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label theme',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Column(
                  children: [
                    Container(height: 22, color: topColor),
                    Container(
                      height: 22,
                      color: bottomColor,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Container(
                        width: 24,
                        height: 6,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showNotificationsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _NotificationsSheet(),
  );
}

class _NotificationsSheet extends ConsumerStatefulWidget {
  const _NotificationsSheet();

  @override
  ConsumerState<_NotificationsSheet> createState() =>
      _NotificationsSheetState();
}

class _NotificationsSheetState extends ConsumerState<_NotificationsSheet> {
  NotificationPermissionStatus _status = NotificationPermissionStatus.unknown;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final status = await NotificationService.instance.getPermissionStatus();
    if (!mounted) return;
    setState(() {
      _status = status;
      _loading = false;
    });
  }

  Future<void> _openDeviceSettings() async {
    if (!Platform.isAndroid) {
      showWarningSnackBar(
        context,
        'Open ZENiT notifications in your device system settings.',
      );
      return;
    }
    try {
      await _settingsChannel.invokeMethod<bool>('openNotificationSettings');
    } on MissingPluginException {
      if (mounted) {
        showWarningSnackBar(
          context,
          'Open ZENiT notifications in your device system settings.',
        );
      }
    } on PlatformException {
      if (mounted) {
        showWarningSnackBar(
          context,
          'Could not open system notification settings.',
        );
      }
    }
  }

  String _permissionLabel(NotificationPermissionStatus status) =>
      switch (status) {
        NotificationPermissionStatus.granted => 'Allowed',
        NotificationPermissionStatus.denied => 'Blocked',
        NotificationPermissionStatus.unsupported =>
          'Not supported on this platform',
        NotificationPermissionStatus.unknown => 'Tap to check or request',
      };

  String _timeFormatLabel(ReminderTimeFormat format) => switch (format) {
    ReminderTimeFormat.system => 'System default',
    ReminderTimeFormat.h12 => '12-hour',
    ReminderTimeFormat.h24 => '24-hour',
  };

  bool _use24Hour(BuildContext context, ReminderTimeFormat format) =>
      switch (format) {
        ReminderTimeFormat.system => MediaQuery.of(context).alwaysUse24HourFormat,
        ReminderTimeFormat.h12 => false,
        ReminderTimeFormat.h24 => true,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value ?? UserSettings();
    final notifier = ref.read(settingsProvider.notifier);
    final formattedTime = MaterialLocalizations.of(context).formatTimeOfDay(
      settings.journalReminderTime,
      alwaysUse24HourFormat: _use24Hour(context, settings.reminderTimeFormat),
    );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Notifications', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Notification permission'),
              subtitle: Text(_loading ? 'Checking...' : _permissionLabel(_status)),
              trailing: TextButton(
                onPressed: _status == NotificationPermissionStatus.denied
                    ? _openDeviceSettings
                    : () async {
                        if (_status == NotificationPermissionStatus.unknown) {
                          final next = await NotificationService.instance
                              .requestPermissions();
                          if (mounted) setState(() => _status = next);
                        } else {
                          await _refresh();
                        }
                      },
                child: Text(
                  _status == NotificationPermissionStatus.denied
                      ? 'Device settings'
                      : (_status == NotificationPermissionStatus.unknown
                            ? 'Allow'
                            : 'Refresh'),
                ),
              ),
            ),
            const Divider(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Daily journal reminder'),
              subtitle: const Text('Receive an evening prompt to reflect'),
              value: settings.journalPromptEnabled,
              onChanged: (value) async {
                ZenitHaptics.selection(ref);
                await notifier.setJournalPromptEnabled(value);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: settings.journalPromptEnabled,
              leading: const Icon(Icons.schedule_outlined),
              title: const Text('Journal reminder time'),
              subtitle: Text(
                settings.journalPromptEnabled
                    ? formattedTime
                    : 'Enable daily journal reminder to change time',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: settings.journalPromptEnabled
                  ? () async {
                      final picked = await showZenitTimePicker(
                        context: context,
                        initialTime: settings.journalReminderTime,
                      );
                      if (picked != null) {
                        await notifier.setJournalReminderTime(picked);
                      }
                    }
                  : null,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.access_time_outlined),
              title: const Text('Time format'),
              subtitle: Text(_timeFormatLabel(settings.reminderTimeFormat)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _pickTimeFormat(
                context,
                notifier,
                settings.reminderTimeFormat,
              ),
            ),
            const Divider(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Silent Focus'),
              subtitle: const Text(
                'Suppress ZENiT reminders while a focus session is active',
              ),
              value: settings.silentFocusNotifications,
              onChanged: (value) async {
                ZenitHaptics.selection(ref);
                await notifier.setSilentFocusNotifications(value);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTimeFormat(
    BuildContext context,
    SettingsNotifier notifier,
    ReminderTimeFormat current,
  ) async {
    final selected = await showModalBottomSheet<ReminderTimeFormat>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final format in ReminderTimeFormat.values)
              ListTile(
                title: Text(_timeFormatLabel(format)),
                trailing: format == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(sheet, format),
              ),
          ],
        ),
      ),
    );
    if (selected != null) {
      await notifier.setReminderTimeFormat(selected);
    }
  }
}

Future<void> showWidgetsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _WidgetsSheet(),
  );
}

class _WidgetsSheet extends ConsumerWidget {
  const _WidgetsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    ref.watch(proAccessProvider);
    final isPro = ref.read(proAccessProvider.notifier).widgetsDecision().allowed;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Home screen widgets',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
                Chip(
                  label: Text(isPro ? 'Active' : 'Pro'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _WidgetPreviewCard(
                    title: 'ZENiT Focus',
                    primary: '25:00',
                    secondary: isPro ? 'Ready to start' : 'Preview',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _WidgetPreviewCard(
                    title: 'Today',
                    primary: '3 left',
                    secondary: isPro ? 'Top priorities' : 'Preview',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Setup instructions',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Long-press your home screen → Widgets → select ZENiT Focus or ZENiT Tasks.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (!isPro)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/upgrade');
                },
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Unlock live widgets with Pro'),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final focusState = ref.read(zenTimerProvider);
                final tasks =
                    ref.read(allTaskListProvider).value ?? const <Task>[];
                final allowed = ref
                    .read(proAccessProvider.notifier)
                    .widgetsDecision()
                    .allowed;
                await WidgetBridgeService.syncFromState(
                  canUseWidgets: allowed,
                  focusState: focusState,
                  tasks: tasks,
                );
                if (context.mounted) {
                  showSuccessSnackBar(context, 'Widget content refreshed.');
                }
              },
              icon: const Icon(Icons.sync_outlined),
              label: const Text('Refresh widget content'),
            ),
          ],
        ),
      ),
    );
  }
}

class _WidgetPreviewCard extends StatelessWidget {
  final String title;
  final String primary;
  final String secondary;

  const _WidgetPreviewCard({
    required this.title,
    required this.primary,
    required this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              primary,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              secondary,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showBackupSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _BackupSheet(),
  );
}

class _BackupSheet extends ConsumerStatefulWidget {
  const _BackupSheet();

  @override
  ConsumerState<_BackupSheet> createState() => _BackupSheetState();
}

class _BackupSheetState extends ConsumerState<_BackupSheet> {
  DateTime? _lastExportedAt;

  @override
  void initState() {
    super.initState();
    _loadLastExport();
  }

  Future<void> _loadLastExport() async {
    final dt = await ref.read(settingsProvider.notifier).getLastExportedAt();
    if (mounted) setState(() => _lastExportedAt = dt);
  }

  Future<bool> _exportBackup(BuildContext context) async {
    final lockNotifier = ref.read(journalLockProvider.notifier);
    if (lockNotifier.isContentLocked) {
      final outcome = await lockNotifier.authenticate(
        reason: 'Unlock your journal to include entries in backup',
      );
      if (!context.mounted) return false;
      if (!outcome.isAuthenticated) {
        showWarningSnackBar(
          context,
          outcome.message ?? 'Export canceled while journal is locked.',
        );
        return false;
      }
    }
    try {
      final bytes = await withLoadingDialog(
        context,
        () async => DataExportService().createJsonBackup(
          settings: await ref.read(settingsProvider.notifier).exportBackupMap(),
        ),
      );
      if (bytes == null || !context.mounted) return false;
      final now = DateTime.now();
      final timestamp = now.toIso8601String().replaceAll(':', '-');
      final filePath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save ZENiT backup',
        fileName: 'zenit_export_$timestamp.json',
        bytes: bytes,
      );
      if (filePath != null) {
        await ref.read(settingsProvider.notifier).setLastExportedAt(now);
        if (mounted) setState(() => _lastExportedAt = now);
        if (context.mounted) {
          showSuccessSnackBar(context, 'Backup saved to JSON.');
        }
        return true;
      }
      return false;
    } catch (e) {
      if (context.mounted) {
        showErrorSnackBar(context, 'Export error: $e');
      }
      return false;
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      allowMultiple: false,
    );
    final filePath = picked?.files.singleOrNull?.path;
    if (!context.mounted || filePath == null || filePath.isEmpty) return;

    final service = DataExportService();
    final preview = await withLoadingDialog(
      context,
      () => service.inspectJsonBackup(filePath),
    );
    if (!context.mounted || preview == null) return;
    if (!preview.isValid) {
      showErrorSnackBar(
        context,
        preview.errorMessage ?? 'Invalid backup file.',
      );
      return;
    }

    final exportDateLabel = preview.exportedAt != null
        ? DateFormat('MMM d, y · HH:mm').format(preview.exportedAt!)
        : 'Unknown date';

    final decision = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This replaces all data currently on this device. Existing data stays intact if restore fails.',
                style: Theme.of(dialog).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text('Format version: ${preview.version ?? 'Unknown'}'),
              Text('Exported: $exportDateLabel'),
              const SizedBox(height: 8),
              Text(
                '${preview.tasksCount} tasks · ${preview.habitsCount} habits\n'
                '${preview.focusSessionsCount} focus sessions · ${preview.journalEntriesCount} journal entries\n'
                '${preview.projectsCount} categories · ${preview.journalDraftsCount} drafts',
                style: Theme.of(dialog).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, 'cancel'),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialog, 'backup_first'),
            child: const Text('Back up first'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, 'restore'),
            child: const Text('Replace & restore'),
          ),
        ],
      ),
    );
    if (!context.mounted || decision == null || decision == 'cancel') return;

    if (decision == 'backup_first') {
      final exported = await _exportBackup(context);
      if (!exported || !context.mounted) return;
    }

    final result = await withLoadingDialog(
      context,
      () => service.importFromJsonDetailed(filePath),
    );
    if (!context.mounted || result == null) return;
    if (result.success) {
      if (result.settings != null) {
        await ref
            .read(settingsProvider.notifier)
            .applyBackupMap(result.settings!);
      }
      invalidateAllProviders(ref);
      if (context.mounted) {
        showSuccessSnackBar(context, result.message);
      }
    } else {
      showErrorSnackBar(context, result.message);
    }
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete all data?'),
        content: const Text(
          'This permanently erases all local tasks, habits, focus sessions, journal entries, and drafts.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (approved != true || !context.mounted) return;
    await DatabaseHelper().deleteAllData();
    await NotificationService.instance.cancelAll();
    await ref.read(settingsProvider.notifier).resetToDefaults();
    invalidateAllProviders(ref);
    if (context.mounted) {
      Navigator.pop(context);
      showSuccessSnackBar(context, 'All local data deleted.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lastExportLabel = _lastExportedAt == null
        ? 'No backup exported from this device yet.'
        : 'Last backup: ${DateFormat('MMM d, y · HH:mm').format(_lastExportedAt!)}';

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Backup & restore', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 6),
            Text(
              lastExportLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _exportBackup(context),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export data (JSON)'),
            ),
            const SizedBox(height: 6),
            Text(
              'Exports are unencrypted JSON files. Store backups somewhere private.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _restoreBackup(context),
              icon: const Icon(Icons.upload_outlined),
              label: const Text('Restore from backup'),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              onPressed: () => _confirmDeleteAll(context),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Delete all data'),
            ),
          ],
        ),
      ),
    );
  }
}

void showInfoDialog(
  BuildContext context, {
  required String title,
  required String body,
}) {
  showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(body)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
