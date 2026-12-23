import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/database_helper.dart';
import '../models/journal_entry.dart';
import '../providers/journal_provider.dart';
import 'journal_editor_view.dart';

class JournalEntryReaderView extends ConsumerStatefulWidget {
  final JournalEntry initialEntry;

  const JournalEntryReaderView({super.key, required this.initialEntry});

  static Future<void> open(BuildContext context, JournalEntry entry) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => JournalEntryReaderView(initialEntry: entry),
      ),
    );
  }

  @override
  ConsumerState<JournalEntryReaderView> createState() =>
      _JournalEntryReaderViewState();
}

class _JournalEntryReaderViewState
    extends ConsumerState<JournalEntryReaderView> {
  late JournalEntry _entry;

  @override
  void initState() {
    super.initState();
    _entry = widget.initialEntry;
  }

  Future<void> _edit() async {
    final saved = await JournalEditorView.open(
      context,
      targetDate: _entry.timestamp,
      existingEntry: _entry,
    );
    if (!saved || _entry.id == null || !mounted) return;
    final refreshed = await DatabaseHelper().getJournalEntryById(_entry.id!);
    if (refreshed != null && mounted) {
      setState(() => _entry = refreshed);
    }
  }

  Future<void> _delete() async {
    final id = _entry.id;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete journal entry?'),
        content: const Text('This entry will be permanently removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(journalProvider.notifier).deleteEntry(id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateStr = DateFormat('EEEE, MMM d, y').format(_entry.timestamp);
    final timeStr = DateFormat('HH:mm').format(_entry.timestamp);
    final snapshot = _entry.reflectionSnapshot;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Edit entry',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: 'Delete entry',
            icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            onPressed: _delete,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (_entry.mood != null && _entry.mood!.isNotEmpty) ...[
                    Text(
                      _entry.mood!,
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dateStr,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          _entry.updatedAt != null
                              ? '$timeStr · Edited ${DateFormat('MMM d, HH:mm').format(_entry.updatedAt!)}'
                              : timeStr,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_entry.isDailyReflection) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: const Icon(Icons.nightlight_outlined, size: 16),
                      label: Text('Daily reflection · ${_entry.reflectionDate}'),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (snapshot != null && snapshot['focusMinutes'] != null)
                      Chip(
                        label: Text('${snapshot['focusMinutes']}m focus'),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (snapshot != null && snapshot['tasksCompleted'] != null)
                      Chip(
                        label: Text(
                          '${snapshot['tasksCompleted']} tasks done',
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (snapshot != null &&
                        snapshot['habitsCompleted'] != null &&
                        snapshot['habitsScheduled'] != null)
                      Chip(
                        label: Text(
                          '${snapshot['habitsCompleted']}/${snapshot['habitsScheduled']} habits',
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              if (_entry.title.trim().isNotEmpty) ...[
                const SizedBox(height: 20),
                Semantics(
                  header: true,
                  child: Text(
                    _entry.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (_entry.content.trim().isNotEmpty)
                SelectableText(
                  _entry.content,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.65),
                )
              else
                Text(
                  'No body text.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

