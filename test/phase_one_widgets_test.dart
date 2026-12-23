import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zenit/core/theme/app_theme.dart';
import 'package:zenit/shared/widgets/editor_sheet.dart';
import 'package:zenit/shared/widgets/item_actions.dart';
import 'package:zenit/shared/widgets/preference_row.dart';

void main() {
  for (final dark in [true, false]) {
    testWidgets(
      'editor keeps actions above keyboard and scrolls fields, dark=$dark',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(340, 640);
        addTearDown(tester.view.reset);
        var saved = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.premiumDark : AppTheme.premiumLight,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.4)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => EditorSheet(
                      submitLabel: 'Save changes',
                      onSubmit: () {
                        saved = true;
                      },
                      children: const [
                        TextField(),
                        SizedBox(height: 500),
                        Text('Last field'),
                      ],
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(TextField));
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.pumpAndSettle();
        for (final type in [FilledButton, OutlinedButton]) {
          expect(
            tester.getBottomLeft(find.byType(type)).dy,
            lessThanOrEqualTo(320),
          );
          expect(find.byType(type).hitTestable(), findsOneWidget);
        }
        await tester.ensureVisible(find.text('Last field'));
        await tester.pumpAndSettle();
        expect(find.text('Last field').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Save changes'));
        expect(saved, isTrue);
        // Simulate a landscape keyboard leaving only 120 logical pixels.
        tester.view.physicalSize = const Size(640, 440);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(OutlinedButton));
        await tester.pumpAndSettle();
        expect(find.byType(OutlinedButton).hitTestable(), findsOneWidget);
        expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(EditorSheet), findsNothing);
      },
    );
  }
  testWidgets(
    'only actionable preferences navigate and sheet returns the selected intent',
    (tester) async {
      ItemAction? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  const SectionHeading('Preferences'),
                  const PreferenceRow(
                    title: 'Storage',
                    subtitle: 'Local only',
                    icon: Icons.info_outline,
                  ),
                  PreferenceRow(
                    title: 'Actions',
                    subtitle: 'Manage',
                    icon: Icons.edit,
                    onTap: () async {
                      result = await showItemActions(
                        context,
                        title: 'Read',
                        itemName: 'habit',
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
      for (final choice in ['Edit habit', 'Delete habit', 'Cancel']) {
        await tester.tap(find.text('Actions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();
        expect(
          result,
          {
            'Edit habit': ItemAction.edit,
            'Delete habit': ItemAction.delete,
          }[choice],
        );
      }
    },
  );
}
