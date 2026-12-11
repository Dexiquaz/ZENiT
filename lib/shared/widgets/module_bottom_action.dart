import 'package:flutter/material.dart';

class ModuleBottomAction extends StatelessWidget {
  const ModuleBottomAction({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(24, 12, 24, 16),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 50)),
              icon: Icon(icon),
              label: Text(label, textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
  }
}
