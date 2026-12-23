import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/settings_provider.dart';

/// Triggers lightweight haptics without blocking UI actions when enabled.
class ZenitHaptics {
  static void selection(WidgetRef ref) {
    final enabled = ref.read(settingsProvider).value?.hapticsEnabled ?? true;
    if (!enabled) return;
    unawaited(HapticFeedback.selectionClick());
  }

  static void lightImpact(WidgetRef ref) {
    final enabled = ref.read(settingsProvider).value?.hapticsEnabled ?? true;
    if (!enabled) return;
    unawaited(HapticFeedback.lightImpact());
  }
}
