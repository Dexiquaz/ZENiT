import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zenit/features/dashboard/views/dashboard_view.dart';
import 'package:zenit/core/theme/app_theme.dart';

void main() {
  testWidgets('Dashboard fits a narrow screen with enlarged text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const DashboardView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'DashboardView renders without unbounded height errors on initial loading and settling',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            home: const DashboardView(),
          ),
        ),
      );

      // Initial frame (loading skeleton state)
      expect(tester.takeException(), isNull);
      expect(find.byType(DashboardView), findsOneWidget);

      // Settle async operations
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DashboardView handles timer ticks without layout or null check exceptions',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            home: const DashboardView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Simulate several seconds of timer ticks
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('DashboardView displays priorities and habits headers', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          home: const DashboardView(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('YOUR PRIORITIES'), findsOneWidget);
    expect(find.text('TODAY\'S HABITS'), findsOneWidget);
    expect(find.text('NEXT FOCUS SPRINT'), findsOneWidget);
    expect(find.text('EVENING REVIEW'), findsOneWidget);
  });
}
