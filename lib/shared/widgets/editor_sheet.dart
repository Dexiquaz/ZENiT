import 'package:flutter/material.dart';

/// Use inside a scroll-controlled modal with useSafeArea enabled.
class EditorSheet extends StatelessWidget {
  const EditorSheet({
    super.key,
    required this.children,
    required this.submitLabel,
    required this.onSubmit,
  });
  final List<Widget> children;
  final String submitLabel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final actions = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: onSubmit,
              child: Text(submitLabel, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
    final fields = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // In landscape with a tall IME, allow even the footer to scroll.
                final compact =
                    constraints.maxHeight <
                    100 + MediaQuery.textScalerOf(context).scale(56);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.only(top: 24, bottom: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [fields, if (compact) actions],
                        ),
                      ),
                    ),
                    if (!compact) actions,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
