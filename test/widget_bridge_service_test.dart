import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zenit/core/services/widget_bridge_service.dart';
import 'package:zenit/features/zen_mode/providers/zen_mode_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('home_widget');
  final storedValues = <String, Object?>{};

  setUp(() {
    storedValues.clear();
    WidgetBridgeService.supportsWidgetsOverride = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'saveWidgetData') {
            final args = Map<Object?, Object?>.from(call.arguments as Map);
            final key = args['id']! as String;
            final value = args['data'];
            // Make the old locked snapshot finish late if writes are allowed
            // to overlap. The Pro snapshot must still be the final state.
            if (key == 'focus_widget_body' && value != '') {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            storedValues[key] = value;
            return true;
          }
          if (call.method == 'updateWidget') return true;
          return null;
        });
  });

  tearDown(() {
    WidgetBridgeService.supportsWidgetsOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'a pending locked widget sync cannot overwrite a later Pro sync',
    () async {
      await Future.wait([
        WidgetBridgeService.syncFromState(
          canUseWidgets: false,
          focusState: ZenTimerState.initial(),
          tasks: const [],
        ),
        WidgetBridgeService.syncFromState(
          canUseWidgets: true,
          focusState: ZenTimerState.initial(),
          tasks: const [],
        ),
      ]);

      expect(storedValues['focus_widget_body'], '');
      expect(storedValues['focus_widget_route'], '/focus');
      expect(storedValues['tasks_widget_body'], '');
      expect(storedValues['tasks_widget_route'], '/tasks');
    },
  );
}
