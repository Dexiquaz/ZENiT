import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../../features/todo/models/task_model.dart';
import '../../features/zen_mode/models/focus_session.dart';
import '../../features/zen_mode/providers/zen_mode_provider.dart';

class WidgetBridgeService {
  // Each sync writes several independent widget fields. Keep a single writer so
  // an older locked snapshot cannot finish after a newer Pro snapshot.
  static Future<void> _pendingSync = Future<void>.value();

  @visibleForTesting
  static bool? supportsWidgetsOverride;

  static const _appGroupId = 'group.com.zenit.app';

  static const _focusWidgetQualifiedName =
      'com.zenit.app.widgets.ZenitFocusWidgetProvider';
  static const _tasksWidgetQualifiedName =
      'com.zenit.app.widgets.ZenitTasksWidgetProvider';

  static const _focusTitleKey = 'focus_widget_title';
  static const _focusTimeKey = 'focus_widget_time';
  static const _focusTaskKey = 'focus_widget_task';
  static const _focusStatusKey = 'focus_widget_status';
  static const _focusBodyKey = 'focus_widget_body';
  static const _focusRouteKey = 'focus_widget_route';

  static const _tasksTitleKey = 'tasks_widget_title';
  static const _tasksCountKey = 'tasks_widget_count';
  static const _tasksItem1Key = 'tasks_widget_item_1';
  static const _tasksItem2Key = 'tasks_widget_item_2';
  static const _tasksItem3Key = 'tasks_widget_item_3';
  static const _tasksBodyKey = 'tasks_widget_body';
  static const _tasksRouteKey = 'tasks_widget_route';

  static const _upgradeRoute = '/upgrade';
  static const _focusRoute = '/focus';
  static const _tasksRoute = '/tasks';

  static Future<void> initialize() async {
    if (!_supportsWidgets) {
      return;
    }

    if (Platform.isIOS) {
      try {
        await HomeWidget.setAppGroupId(_appGroupId);
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    }
  }

  static bool get _supportsWidgets =>
      supportsWidgetsOverride ?? (Platform.isAndroid || Platform.isIOS);

  static Future<void> syncFromState({
    required bool canUseWidgets,
    required ZenTimerState focusState,
    required List<Task> tasks,
  }) {
    if (!_supportsWidgets) {
      return Future<void>.value();
    }

    return _enqueueSync(() async {
      try {
        if (!canUseWidgets) {
          await _writeLockedPayload();
        } else {
          await _writeUnlockedPayload(focusState: focusState, tasks: tasks);
        }
        await _refreshWidgets();
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    });
  }

  static Future<void> syncLockedState({required bool canUseWidgets}) {
    if (canUseWidgets) {
      return Future<void>.value();
    }

    if (!_supportsWidgets) {
      return Future<void>.value();
    }

    return _enqueueSync(() async {
      try {
        await _writeLockedPayload();
        await _refreshWidgets();
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
    });
  }

  static Future<void> _enqueueSync(Future<void> Function() sync) {
    final next = _pendingSync.then<void>(
      (_) => sync(),
      onError: (Object _, StackTrace __) => sync(),
    );
    _pendingSync = next;
    return next;
  }

  static Future<void> _writeLockedPayload() async {
    await HomeWidget.saveWidgetData<String>(_focusTitleKey, 'ZENiT FOCUS');
    await HomeWidget.saveWidgetData<String>(_focusStatusKey, 'LOCKED');
    await HomeWidget.saveWidgetData<String>(
      _focusBodyKey,
      'See your focus timer at a glance.',
    );
    await HomeWidget.saveWidgetData<String>(_focusRouteKey, _upgradeRoute);

    await HomeWidget.saveWidgetData<String>(_tasksTitleKey, 'TODAY');
    await HomeWidget.saveWidgetData<String>(_tasksCountKey, 'LOCKED');
    await HomeWidget.saveWidgetData<String>(
      _tasksBodyKey,
      'See your pending tasks at a glance.',
    );
    await HomeWidget.saveWidgetData<String>(_tasksRouteKey, _upgradeRoute);
  }

  static Future<void> _writeUnlockedPayload({
    required ZenTimerState focusState,
    required List<Task> tasks,
  }) async {
    // Focus Widget Data
    final isRunning = focusState.isRunning;
    final isBreak = focusState.phase == FocusSessionPhase.breakTime;
    final status = isRunning
        ? (isBreak ? 'BREAK' : 'RUNNING')
        : (focusState.isIdle ? 'READY' : 'PAUSED');

    final taskLabel =
        focusState.linkedTaskTitle != null &&
            focusState.linkedTaskTitle!.isNotEmpty
        ? focusState.linkedTaskTitle!
        : (isRunning ? 'Focus session active' : 'Tap to start focus sprint');

    await HomeWidget.saveWidgetData<String>(_focusTitleKey, 'ZENiT FOCUS');
    await HomeWidget.saveWidgetData<String>(
      _focusTimeKey,
      focusState.timeLabel,
    );
    await HomeWidget.saveWidgetData<String>(_focusTaskKey, taskLabel);
    await HomeWidget.saveWidgetData<String>(_focusStatusKey, status);
    await HomeWidget.saveWidgetData<String>(_focusBodyKey, '');
    await HomeWidget.saveWidgetData<String>(_focusRouteKey, _focusRoute);

    // Tasks Widget Data
    final pendingTasks = tasks.where((task) => !task.completed).toList();
    final topTasks = pendingTasks.take(3).toList();

    await HomeWidget.saveWidgetData<String>(_tasksTitleKey, 'TODAY');
    await HomeWidget.saveWidgetData<String>(
      _tasksCountKey,
      '${pendingTasks.length} LEFT',
    );
    await HomeWidget.saveWidgetData<String>(
      _tasksItem1Key,
      topTasks.isNotEmpty ? topTasks[0].title : '',
    );
    await HomeWidget.saveWidgetData<String>(
      _tasksItem2Key,
      topTasks.length > 1 ? topTasks[1].title : '',
    );
    await HomeWidget.saveWidgetData<String>(
      _tasksItem3Key,
      topTasks.length > 2 ? topTasks[2].title : '',
    );
    await HomeWidget.saveWidgetData<String>(_tasksBodyKey, '');
    await HomeWidget.saveWidgetData<String>(_tasksRouteKey, _tasksRoute);
  }

  static Future<void> _refreshWidgets() async {
    await HomeWidget.updateWidget(
      qualifiedAndroidName: _focusWidgetQualifiedName,
    );
    await HomeWidget.updateWidget(
      qualifiedAndroidName: _tasksWidgetQualifiedName,
    );
  }
}
