import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/providers/pro_access_provider.dart';
import '../../../shared/utils/date_utils.dart';
import '../../../shared/utils/ui_helpers.dart';
import '../models/journal_entry.dart';
import '../providers/journal_provider.dart';
import '../services/journal_insights_service.dart';
import '../services/journal_prompts.dart';

const journalMoodPresets = [
  '😊', '😄', '🥰', '✨', '🌟',
  '🧘', '😌', '🌙', '☮️',
  '😴', '🥱', '🛌',
  '💪', '🎯', '🔥', '⚡', '🚀',
  '👥', '💬', '🎉', '❤️',
  '🎨', '✍️', '💡', '📝',
  '🌱', '🌻', '🌈', '🍃',
  '☕', '📚', '🎵', '🎮',
];

class JournalEditorView extends ConsumerStatefulWidget {
  final DateTime targetDate;
  final JournalEntry? existingEntry;
  final String? reflectionDate;
  final Map<String, dynamic>? reflectionSnapshot;

  const JournalEditorView({
    super.key,
    required this.targetDate,
    this.existingEntry,
    this.reflectionDate,
    this.reflectionSnapshot,
  });

  static Future<bool> open(
    BuildContext context, {
    required DateTime targetDate,
    JournalEntry? existingEntry,
    String? reflectionDate,
    Map<String, dynamic>? reflectionSnapshot,
  }) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => JournalEditorView(
          targetDate: targetDate,
          existingEntry: existingEntry,
          reflectionDate: reflectionDate,
          reflectionSnapshot: reflectionSnapshot,
        ),
      ),
    );
    return saved == true;
  }

  @override
  ConsumerState<JournalEditorView> createState() => _JournalEditorViewState();
}

class _JournalEditorViewState extends ConsumerState<JournalEditorView> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  String? _selectedMood;
  bool _showMoods = false;
  bool _saving = false;
  bool _hasChanges = false;
  bool _draftSavedIndicator = false;
  JournalDraft? _recoverableDraft;
  Timer? _draftTimer;

  late final String _initialTitle;
  late final String _initialContent;
  late final String? _initialMood;

  String get _draftKey {
    if (widget.reflectionDate != null) {
      return JournalDraft.reflectionKey(widget.reflectionDate!);
    }
    if (widget.existingEntry?.id != null) {
      return JournalDraft.editEntryKey(widget.existingEntry!.id!);
    }
    return JournalDraft.newEntryKey(localDateKey(widget.targetDate));
  }

  bool get _isReflection =>
      widget.reflectionDate != null ||
      (widget.existingEntry?.isDailyReflection ?? false);

  @override
  void initState() {
    super.initState();
    _initialTitle = widget.existingEntry?.title ??
        (widget.reflectionDate != null ? 'Daily reflection' : '');
    _initialContent = widget.existingEntry?.content ?? '';
    _initialMood = widget.existingEntry?.mood;

    _titleController = TextEditingController(text: _initialTitle);
    _contentController = TextEditingController(text: _initialContent);
    _selectedMood = _initialMood;

    _titleController.addListener(_onChanged);
    _contentController.addListener(_onChanged);
    unawaited(_checkRecoverableDraft());
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _checkRecoverableDraft() async {
    final draft = await ref.read(journalProvider.notifier).loadDraft(_draftKey);
    if (!mounted || draft == null || draft.isEmpty) return;
    final differs =
        draft.title != _initialTitle ||
        draft.content != _initialContent ||
        draft.mood != _initialMood;
    if (!differs) return;
    setState(() => _recoverableDraft = draft);
  }

  void _onChanged() {
    final dirty =
        _titleController.text != _initialTitle ||
        _contentController.text != _initialContent ||
        _selectedMood != _initialMood;
    if (dirty != _hasChanges || _draftSavedIndicator) {
      setState(() {
        _hasChanges = dirty;
        _draftSavedIndicator = false;
      });
    } else {
      setState(() {});
    }
    _scheduleDraftSave();
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 450), () {
      unawaited(_persistDraftNow());
    });
  }

  Future<void> _persistDraftNow() async {
    final title = _titleController.text;
    final content = _contentController.text;
    final draft = JournalDraft(
      draftKey: _draftKey,
      entryId: widget.existingEntry?.id,
      targetDate: widget.reflectionDate ?? localDateKey(widget.targetDate),
      title: title,
      content: content,
      mood: _selectedMood,
      updatedAt: DateTime.now(),
    );
    await ref.read(journalProvider.notifier).saveDraft(draft);
    if (!mounted) return;
    if (!draft.isEmpty) {
      setState(() => _draftSavedIndicator = true);
    }
  }

  void _applyDraft(JournalDraft draft) {
    _titleController.text = draft.title;
    _contentController.text = draft.content;
    setState(() {
      _selectedMood = draft.mood;
      _recoverableDraft = null;
      _hasChanges = true;
    });
  }

  Future<void> _discardDraftBanner() async {
    await ref.read(journalProvider.notifier).deleteDraft(_draftKey);
    if (mounted) {
      setState(() => _recoverableDraft = null);
    }
  }

  bool get _canSave {
    return !_saving &&
        (_titleController.text.trim().isNotEmpty ||
            _contentController.text.trim().isNotEmpty);
  }

  Future<void> _save() async {
    if (!_canSave) return;
    _draftTimer?.cancel();
    setState(() => _saving = true);
    try {
      final notifier = ref.read(journalProvider.notifier);
      final title = _titleController.text.trim();
      final content = _contentController.text.trim();
      final reflectionDate =
          widget.reflectionDate ?? widget.existingEntry?.reflectionDate;

      if (widget.reflectionDate != null) {
        await notifier.saveDailyReflection(
          reflectionDate: widget.reflectionDate!,
          title: title.isEmpty ? 'Daily reflection' : title,
          content: content,
          mood: _selectedMood,
          reflectionSnapshot: widget.reflectionSnapshot,
        );
      } else if (widget.existingEntry != null) {
        await notifier.updateEntry(
          widget.existingEntry!.copyWith(
            title: reflectionDate != null && title.isEmpty
                ? 'Daily reflection'
                : title,
            content: content,
            mood: _selectedMood,
          ),
          draftKeyToClear: _draftKey,
        );
      } else {
        await notifier.addEntry(
          title,
          content,
          mood: _selectedMood,
          dateOverride: widget.targetDate,
          draftKeyToClear: _draftKey,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnackBar(context, 'Could not save entry. Please try again.');
      }
    }
  }

  Future<void> _confirmClose() async {
    if (!_hasChanges) {
      Navigator.pop(context, false);
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Leave editor?'),
        content: const Text(
          'You have unsaved changes. Save as a local draft to finish later, or discard them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, 'stay'),
            child: const Text('Keep writing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, 'discard'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, 'draft'),
            child: const Text('Save draft'),
          ),
        ],
      ),
    );
    if (!mounted || action == null || action == 'stay') return;
    _draftTimer?.cancel();
    if (action == 'draft') {
      await _persistDraftNow();
    } else if (action == 'discard') {
      await ref.read(journalProvider.notifier).deleteDraft(_draftKey);
    }
    if (mounted) {
      Navigator.pop(context, false);
    }
  }

  Future<void> _pickCustomEmoji() async {
    final controller = TextEditingController();
    final emoji = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Custom emoji'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Enter an emoji',
            border: OutlineInputBorder(),
          ),
          maxLength: 8,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              Navigator.pop(dialog, value.isEmpty ? null : value);
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (emoji != null && mounted) {
      setState(() => _selectedMood = emoji);
      _onChanged();
    }
  }

  Future<void> _openPromptsSheet() async {
    final isPro = ref
        .read(proAccessProvider.notifier)
        .advancedPromptsDecision()
        .allowed;
    final selected = await showModalBottomSheet<JournalPrompt>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) {
        final theme = Theme.of(sheet);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Writing prompts',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tap any prompt to append it to your note without replacing existing text.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Basic prompts',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              for (final prompt in JournalPrompts.basic)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(prompt.text, style: theme.textTheme.bodyMedium),
                  subtitle: Text(
                    prompt.category,
                    style: theme.textTheme.labelSmall,
                  ),
                  trailing: const Icon(Icons.add_circle_outline, size: 20),
                  onTap: () => Navigator.pop(sheet, prompt),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Advanced prompts',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  if (!isPro) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.workspace_premium_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              if (!isPro)
                Card(
                  elevation: 0,
                  color: theme.colorScheme.surfaceContainerLow,
                  child: ListTile(
                    title: const Text('Unlock deeper reflection prompts'),
                    subtitle: const Text(
                      'Patterns, priorities, friction, and weekly systems with ZENiT Pro.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(sheet);
                      context.push('/upgrade');
                    },
                  ),
                )
              else
                for (final prompt in JournalPrompts.advanced)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text(prompt.text, style: theme.textTheme.bodyMedium),
                    subtitle: Text(
                      prompt.category,
                      style: theme.textTheme.labelSmall,
                    ),
                    trailing: const Icon(Icons.add_circle_outline, size: 20),
                    onTap: () => Navigator.pop(sheet, prompt),
                  ),
            ],
          ),
        );
      },
    );
    if (selected == null || !mounted) return;
    final current = _contentController.text;
    final prefix = current.trim().isEmpty
        ? ''
        : (current.endsWith('\n\n')
              ? ''
              : (current.endsWith('\n') ? '\n' : '\n\n'));
    final updated = '$current$prefix${selected.text}\n';
    _contentController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final words = JournalInsightsService.countWords(_contentController.text);
    final dateLabel = DateFormat('EEEE, MMM d').format(
      widget.existingEntry?.timestamp ?? widget.targetDate,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_confirmClose());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close editor',
            icon: const Icon(Icons.close),
            onPressed: _confirmClose,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isReflection
                    ? 'Daily reflection'
                    : (widget.existingEntry == null
                          ? 'New entry'
                          : 'Edit entry'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                dateLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _canSave ? _save : null,
                child: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_recoverableDraft != null)
                Material(
                  color: theme.colorScheme.secondaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.restore_outlined, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Saved draft found from earlier.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          onPressed: _discardDraftBanner,
                          child: const Text('Discard'),
                        ),
                        FilledButton.tonal(
                          onPressed: () => _applyDraft(_recoverableDraft!),
                          child: const Text('Resume'),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_showMoods) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilterChip(
                              label: const Text('None'),
                              selected: _selectedMood == null,
                              showCheckmark: false,
                              onSelected: (_) {
                                setState(() => _selectedMood = null);
                                _onChanged();
                              },
                            ),
                            for (final mood in journalMoodPresets)
                              FilterChip(
                                label: Text(
                                  mood,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 16,
                                  ),
                                ),
                                selected: _selectedMood == mood,
                                showCheckmark: false,
                                onSelected: (selected) {
                                  setState(
                                    () => _selectedMood = selected ? mood : null,
                                  );
                                  _onChanged();
                                },
                              ),
                            ActionChip(
                              label: const Text('Custom'),
                              onPressed: _pickCustomEmoji,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextField(
                        controller: _titleController,
                        textCapitalization: TextCapitalization.sentences,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Title (optional)',
                          filled: false,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                      const Divider(height: 16),
                      TextField(
                        controller: _contentController,
                        autofocus: widget.existingEntry == null,
                        minLines: 10,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                        decoration: InputDecoration(
                          hintText: _isReflection
                              ? 'What went well today, and what is on your mind?'
                              : 'Write freely...',
                          filled: false,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.4,
                      ),
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _showMoods = !_showMoods),
                      icon: Text(
                        _selectedMood ?? '🙂',
                        style: const TextStyle(fontSize: 18),
                      ),
                      label: Text(_selectedMood == null ? 'Mood' : 'Change'),
                    ),
                    TextButton.icon(
                      onPressed: _openPromptsSheet,
                      icon: const Icon(Icons.lightbulb_outline, size: 18),
                      label: const Text('Prompts'),
                    ),
                    const Spacer(),
                    Text(
                      _draftSavedIndicator
                          ? 'Draft saved · $words w'
                          : '$words ${words == 1 ? 'word' : 'words'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

