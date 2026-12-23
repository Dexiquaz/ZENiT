import 'package:flutter/material.dart';
import '../../more/views/more_view.dart';

/// Legacy wrapper kept so deep links and older imports land on the unified More hub.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    return const MoreView();
  }
}
