import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/database_helper.dart';
import '../models/focus_session.dart';
import 'zen_mode_provider.dart';

final allFocusSessionsProvider = FutureProvider<List<FocusSession>>((
  ref,
) async {
  ref.watch(
    zenTimerProvider.select(
      (state) => (
        state.activeSessionId,
        state.completedFocusSessions,
        state.isRunning,
        state.phase,
      ),
    ),
  );
  return DatabaseHelper().getFocusSessions();
});

final recentFocusSessionsProvider = FutureProvider<List<FocusSession>>((
  ref,
) async {
  final sessions = await ref.watch(allFocusSessionsProvider.future);
  return sessions.take(7).toList(growable: false);
});
