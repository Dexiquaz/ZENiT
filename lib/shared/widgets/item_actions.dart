import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

enum ItemAction { edit, delete }

/// Keep the checkbox and other controls as separate accessibility targets.
class ItemActionSurface extends StatelessWidget {
  const ItemActionSurface({
    super.key,
    required this.title,
    required this.itemName,
    required this.onEdit,
    required this.onDelete,
    required this.child,
    this.onTap,
  });
  final String title, itemName;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;
  final VoidCallback? onTap;
  final Widget child;

  Future<void> _confirm(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Delete $itemName?'),
        scrollable: true,
        content: Text('Delete “$title”? This cannot be undone.'),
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
    if (confirmed == true && context.mounted) await onDelete();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      customSemanticsActions: {
        CustomSemanticsAction(label: 'Edit $itemName'): onEdit,
        CustomSemanticsAction(label: 'Delete $itemName'): () =>
            _confirm(context),
      },
      child: InkWell(
        onTap: onTap,
        onLongPress: () async {
          final action = await showItemActions(
            context,
            title: title,
            itemName: itemName,
          );
          if (!context.mounted) return;
          if (action == ItemAction.edit) onEdit();
          if (action == ItemAction.delete) await _confirm(context);
        },
        child: child,
      ),
    );
  }
}

/// The caller confirms deletion before changing any data.
Future<ItemAction?> showItemActions(
  BuildContext context, {
  required String title,
  required String itemName,
}) {
  final theme = Theme.of(context);
  return showModalBottomSheet<ItemAction>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text('Edit $itemName'),
              onTap: () => Navigator.pop(sheet, ItemAction.edit),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              iconColor: theme.colorScheme.error,
              textColor: theme.colorScheme.error,
              title: Text('Delete $itemName'),
              onTap: () => Navigator.pop(sheet, ItemAction.delete),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    ),
  );
}
